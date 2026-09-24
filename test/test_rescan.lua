-- getNextRescanDate: old orders are fetched once, recent ones rescanned in 90-180 days.
-- Run: test/run.sh test/test_rescan.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-orders.lua")
local page = [[<html><head><meta charset="utf-8"></head><body><div id="orderDetails">
<span data-component="orderDate">%s</span>
<div data-component="purchasedItemsRightGrid"><div data-component="itemTitle">Thing</div>
<div data-component="unitPrice"><span class="a-offscreen">10,00€</span></div></div>
<div class="od-line-item-row"><span class="od-line-item-row-label">Gesamtsumme</span>
<span class="od-line-item-row-content a-text-bold">10,00&#160;€</span></div>
</div></body></html>]]
local function run(dateText)
  env.connectShopWithCheck = function() return mm.HTML(page:format(dateText)) end
  local o = {orderCode="302-1234567-1234567", orderPositions={}, orderSum=0, orderTotal=0, bookingDate=os.time(), detailsDate=0}
  env.getOrderDetails(o); return o
end
local now = os.time()
local old = run("20. Dezember 2020")
assert(old.orderTotal == 1000 and #old.orderPositions == 1, "old order parsed")
assert(old.detailsDate > now + 100*365*86400, "old order never rescanned: "..old.detailsDate)
local recent = run(os.date("%d. ", now) .. ({"Januar","Februar","März","April","Mai","Juni","Juli","August","September","Oktober","November","Dezember"})[tonumber(os.date("%m", now))] .. os.date(" %Y", now))
assert(recent.bookingDate > now - 2*86400, "recent date parsed")
assert(recent.detailsDate >= now + 89*86400 and recent.detailsDate <= now + 181*86400, "recent order rescan in 90-180d")
-- list enumeration still works
local list = mm.HTML([[<html><body><div class="order-card js-order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.302-1234567-1234567"></div></body></html>]])
local n = 0; for code,o in pairs(env.getOrdersFromSummary(list)) do n = n + 1; assert(o.detailsDate == 0) end
assert(n == 1)
print("TEST_RESCAN OK")
