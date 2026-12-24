-- Issue #3: Detail pages without a parseable orderDate schedule a future backoff.
-- List cards normally seed bookingDate; only then is retry unlocked immediately.
-- Run: test/run.sh test/test_missing_order_date_backoff.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local env = mm.loadPlugin("amazon-bestellungen.lua")
env.secUsername = "test@example.com"

local INVALID = env.invalidDate or 1e99
local now = os.time()

local function page(inner)
  return mm.HTML('<html><body><div id="orderDetails" class="a-section">' .. inner .. '</div></body></html>')
end

local variants = {
  missing_component = '<div data-component="orderId">303-9800000-3000000</div><div data-component="purchasedItems">Artikel</div>',
  empty_component   = '<div data-component="orderDate"></div><div data-component="orderId">303-9800000-3000000</div>',
}

for name, inner in pairs(variants) do
  env.connectShopWithCheck = function() return page(inner) end
  local order = {
    orderCode = "303-9800000-3000000",
    detailsDate = 0,
    bookingDate = INVALID,
    detailsUrl = "/your-orders/order-details?orderID=303-9800000-3000000",
  }
  assert(env.getOrderDetails(order) == false,
    name .. ": missing order date must still count as an incomplete details fetch")
  assert(order.detailsParsed ~= true,
    name .. ": missing order date must not be marked as successfully parsed")
  assert(order.bookingDate == INVALID,
    name .. ": missing order date must keep invalidDate as bookingDate")
  assert(type(order.detailsDate) == "number" and order.detailsDate > now,
    name .. ": missing order date must schedule detailsDate into the future, got " .. tostring(order.detailsDate))
  assert(env.orderNeedsDetailsForAccount(order, now + 3600, "test@example.com") == false,
    name .. ": order without date must not be due again on the next refresh")
end

env.LocalStorage = {
  OrderCache = { ["303-9800000-3000000"] = { orderTotal = 1 } },
  refreshSince = now - (3 * 24 * 60 * 60),
}
local futureDetails = now + (7 * 24 * 60 * 60)
assert(env.isIncrementalMoneyMoneyRefresh(env.LocalStorage.refreshSince, now) == true,
  "fixture must be an incremental MoneyMoney refresh")

-- Failed details, still no list bookingDate: keep #3 backoff.
local deferred = {
  orderCode = "303-9800000-3000000",
  bookingDate = INVALID,
  detailsDate = futureDetails,
  orderPositions = {},
}
assert(env.scheduleKnownOrderDetailsRefresh(deferred) == false,
  "incomplete stub without list bookingDate must keep missing-date backoff")
assert(deferred.detailsDate == futureDetails,
  "future detailsDate must be preserved until a list bookingDate arrives")

-- Same stub after list card seeds bookingDate: retry immediately.
local fromList = {
  orderCode = "303-9800000-3000000",
  bookingDate = os.time({ year = 2026, month = 11, day = 30 }),
  detailsDate = futureDetails,
  orderPositions = {},
}
assert(env.scheduleKnownOrderDetailsRefresh(fromList) == true,
  "list bookingDate must unlock details retry for incomplete stubs")
assert(fromList.detailsDate == 1,
  "detailsDate must reset once the list provides a bookingDate")

local dated = {
  orderCode = "303-9800000-3000001",
  bookingDate = now - (2 * 24 * 60 * 60),
  detailsDate = futureDetails,
  orderPositions = { { purpose = "Item", amount = 1000, qty = 1 } },
}
assert(env.scheduleKnownOrderDetailsRefresh(dated) == true,
  "dated order must still re-queue details for refund/return pickup")
assert(dated.detailsDate == 1,
  "dated order detailsDate must reset to due")

print("missing order date backoff OK")
