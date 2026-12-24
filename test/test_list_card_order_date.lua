-- List cards expose "Bestellung aufgegeben"; seed bookingDate before details.
-- Run: test/run.sh test/test_list_card_order_date.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

local html = mm.HTML([[
<html><body>
<div class="order-card js-order-card"
     data-csa-c-slot-id="amzn1.yourorders.order-card.302-6344665-1160369">
  <div class="a-column a-span3">
    <div class="a-row a-size-mini">
      <span class="a-color-secondary a-text-caps">Bestellung aufgegeben</span>
    </div>
    <div class="a-row">
      <span class="a-size-base a-color-secondary aok-break-word">30. November 2026</span>
    </div>
  </div>
</div>
</body></html>
]])

local orders = env.getOrdersFromSummary(html)
local order = orders["302-6344665-1160369"]
assert(order ~= nil, "order card must be enumerated")
local expected = os.time({ year = 2026, month = 11, day = 30 })
assert(order.bookingDate == expected,
  "list card date must seed bookingDate, got "..tostring(order.bookingDate))

print("test_list_card_order_date OK")
