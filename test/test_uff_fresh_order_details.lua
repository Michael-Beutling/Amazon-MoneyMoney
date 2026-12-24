-- Amazon Fresh /uff/ order-details (#29): parse #uff-order-details and do not
-- leave incomplete harvest stuck on unrecognized Fresh HTML.
-- Run: ./test/run.sh test/test_uff_fresh_order_details.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local env = mm.loadPlugin("amazon-bestellungen.lua")
env.secUsername = "test@example.com"

local function check(condition, message)
  assert(condition, message)
end

local f = assert(io.open("test/fixtures/amazon_order_details_uff_fresh.html", "rb"))
local body = f:read("*all")
f:close()

local page = mm.HTML(body)
check(env.htmlLooksLikeUffOrderDetails(page), "Fresh/UFF markers must be detected")
check(env.getUffOrderDetailsRoot(page) ~= nil, "UFF root must be found")

local retailRoot = page:xpath('//div[contains(@id,"orderDetails")]')
check(retailRoot:text() == "", "UFF page must not match retail #orderDetails root")

env.connectShopWithCheck = function()
  return mm.HTML(body)
end

local now = os.time()
local order = {
  orderCode = "303-1111111-2222222",
  bookingDate = env.invalidDate,
  detailsDate = 0,
  detailsUrl = "/your-orders/order-details?orderID=303-1111111-2222222",
  orderPositions = {},
  orderSum = 0,
  orderTotal = 0,
}

check(env.getOrderDetails(order) == true, "UFF Fresh details must parse")
check(order.detailsParsed == true, "UFF Fresh details must count as parsed")
check(type(order.bookingDate) == "number" and order.bookingDate ~= env.invalidDate,
  "UFF Fresh order date must be set")
check(type(order.orderPositions) == "table" and #order.orderPositions == 2,
  "UFF Fresh must yield two positions")
check(order.orderPositions[1].purpose == "Bio Äpfel, 1 kg", "first UFF title")
check(order.orderPositions[1].amount == 699, "first UFF unit price cents")
check(order.orderPositions[1].qty == 2, "first UFF qty")
check(order.orderPositions[2].purpose == "Haferdrink, 1 l", "second UFF title")
check(order.orderPositions[2].amount == 449, "second UFF unit price cents")
check(order.orderTotal == 1847, "UFF Gesamtsumme cents")
check(type(order.detailsDate) == "number" and order.detailsDate > now,
  "parsed UFF order must schedule next detailsDate")
check(env.orderNeedsDetailsForAccount(order, now, "test@example.com") == false,
  "parsed UFF order must not stay due this refresh")

-- Unrecognized Fresh/UFF shell (markers, no root): back off so Erstimport unblocks.
local shell = [[
<html lang="de-de"><body>
  <a href="/uff/your-account/order-details/ref=ppx_hzod_rd_dt_b_fresh_uff_rd?orderID=303-9999999-0000000">Fresh</a>
  <div>Amazon Fresh Bestellung – Layout nicht erkannt</div>
</body></html>
]]
env.connectShopWithCheck = function()
  return mm.HTML(shell)
end
local stuck = {
  orderCode = "303-9999999-0000000",
  bookingDate = now - 86400,
  detailsDate = 0,
  detailsUrl = "/your-orders/order-details?orderID=303-9999999-0000000",
}
check(env.getOrderDetails(stuck) == false, "unrecognized UFF shell stays unresolved")
check(stuck.detailsParsed ~= true, "unrecognized UFF shell must not count as parsed")
check(type(stuck.detailsDate) == "number" and stuck.detailsDate > now,
  "unrecognized UFF shell must schedule backoff instead of detailsDate=0")

-- Non-UFF junk with body text must stay immediately due (no broad backoff).
env.connectShopWithCheck = function()
  return mm.HTML("<html><body><div>Kontoübersicht ohne Bestelldetails</div></body></html>")
end
local other = {
  orderCode = "303-8888888-0000000",
  bookingDate = now - 86400,
  detailsDate = 0,
  detailsUrl = "/your-orders/order-details?orderID=303-8888888-0000000",
}
check(env.getOrderDetails(other) == false, "non-UFF unknown page stays unresolved")
check(other.detailsDate == 0, "non-UFF unknown page must not schedule UFF backoff")

-- Marker shell without root retries UFF itemmod URL, then parses fixture.
local urls = {}
env.connectShopWithCheck = function(_, url)
  urls[#urls + 1] = url
  if type(url) == "string" and url:find("/uff/", 1, true) then
    return mm.HTML(body)
  end
  return mm.HTML(shell)
end
local retried = {
  orderCode = "303-1111111-2222222",
  bookingDate = env.invalidDate,
  detailsDate = 0,
  detailsUrl = "/your-orders/order-details?orderID=303-1111111-2222222",
  orderPositions = {},
  orderSum = 0,
  orderTotal = 0,
}
check(env.getOrderDetails(retried) == true, "UFF itemmod retry must parse")
check(#urls == 2, "UFF marker shell must request itemmod URL once")
check(type(urls[2]) == "string" and urls[2]:find("/uff/", 1, true)
    and urls[2]:find("page=itemmod", 1, true),
  "second request must be UFF itemmod URL")
check(retried.detailsParsed == true, "itemmod retry must mark detailsParsed")

-- Rescan without Gesamtsumme must keep a previously known orderTotal.
local noTotalBody = body:gsub(
  '<div class="od%-line%-item%-row">.-</div>%s*',
  '',
  1)
check(noTotalBody:find("Gesamtsumme", 1, true) == nil,
  "rescan fixture must omit Gesamtsumme row")
env.connectShopWithCheck = function()
  return mm.HTML(noTotalBody)
end
local keepTotal = {
  orderCode = "303-1111111-2222222",
  bookingDate = env.invalidDate,
  detailsDate = 0,
  detailsUrl = "/your-orders/order-details?orderID=303-1111111-2222222",
  orderPositions = {},
  orderSum = 0,
  orderTotal = 2346,
}
check(env.getOrderDetails(keepTotal) == true, "UFF rescan without total must still parse")
check(keepTotal.orderTotal == 2346,
  "known orderTotal must not be replaced by position sum on rescan")
check(keepTotal.orderSum == 1847, "position sum still reflects UFF items")

print("test_uff_fresh_order_details OK")
