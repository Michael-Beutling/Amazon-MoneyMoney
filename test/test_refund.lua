-- Refunds on rescan: the details page shows the CUMULATIVE refund ("Summe der
-- Erstattung"). A rescan must book only the change, never the full amount again.
-- Run: test/run.sh test/test_refund.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-orders.lua")

local page = [[<html><head><meta charset="utf-8"></head><body><div id="orderDetails">
<span data-component="orderDate">20. Dezember 2025</span>
<div data-component="purchasedItemsRightGrid"><div data-component="itemTitle">Thing</div>
<div data-component="unitPrice"><span class="a-offscreen">20,00€</span></div></div>
<div class="od-line-item-row"><span class="od-line-item-row-label">Gesamtsumme</span>
<span class="od-line-item-row-content a-text-bold">20,00&#160;€</span></div>
%s
</div></body></html>]]
local function refundRow(amount)
  return '<div class="od-line-item-row"><span class="od-line-item-row-label">Summe der Erstattung</span>'
    .. '<span class="od-line-item-row-content">' .. amount .. '&#160;€</span></div>'
end

local order = {orderCode="302-1234567-1234567", orderPositions={}, orderSum=0, orderTotal=0, bookingDate=os.time(), detailsDate=0}
local function scan(rows)
  env.connectShopWithCheck = function() return mm.HTML(page:format(rows)) end
  env.getOrderDetails(order)
end
local function refunds()
  local sum, n = 0, 0
  for _, amounts in pairs(order.refundTransactions or {}) do
    for amount in pairs(amounts) do sum = sum + amount; n = n + 1 end
  end
  return sum, n
end

scan("")
assert(refunds() == 0, "no refund row -> no refund")

scan(refundRow("4,00"))
local sum, n = refunds()
assert(sum == 400 and n == 1, "first refund booked once: sum=" .. sum .. " n=" .. n)
assert(order.refundTransactions[order.bookingDate] ~= nil, "first refund booked on the order date")

scan(refundRow("4,00"))
sum, n = refunds()
assert(sum == 400 and n == 1, "unchanged refund not booked again: sum=" .. sum .. " n=" .. n)

scan(refundRow("10,00"))
sum, n = refunds()
assert(sum == 1000 and n == 2, "increased refund books only the difference: sum=" .. sum .. " n=" .. n)

-- entries from older plugin versions (real refund dates) count as already booked
order.refundTransactions = {[1700000000] = {[1000] = {since = 1}}}
scan(refundRow("10,00"))
sum, n = refunds()
assert(sum == 1000 and n == 1, "legacy refund entry respected: sum=" .. sum .. " n=" .. n)

print("TEST_REFUND OK")
