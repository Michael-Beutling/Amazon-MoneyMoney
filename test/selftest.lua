-- Sanity check for the shim and the new (2024+) layout parsing, using synthetic
-- pages that mirror the structure of the real ones (no personal data needed):
-- * order list: order cards whose body is client-side encrypted, the order code
--   only in data-csa-c-slot-id
-- * order details: orderDate, items with unit price + quantity badge, totals
--   with a coupon and a non-breaking space, shipping address as <li> lines
-- Run: test/run.sh test/selftest.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local env = mm.loadPlugin("amazon-orders.lua")

------------------------------------------------------------------ order list
local listPage = [[
<html><head><meta charset="utf-8"></head><body>
<div class="your-orders-content-container">
  <div class="order-card js-order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.302-1234567-1234567">
    <div class="order-card__header">Bestellung aufgegeben</div>
    <div class="csd-encrypted-sensitive">AAECAwQFBgcICQoLDA0ODw==</div>
  </div>
  <div class="order-card js-order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.D01-7654321-7654321">
    <div class="csd-encrypted-sensitive">EBESExQVFhcYGRobHB0eHw==</div>
  </div>
</div>
<ul class="a-pagination"><li class="a-last"><a href="/your-orders/orders?startIndex=10">Weiter</a></li></ul>
</body></html>]]

local orders = env.getOrdersFromSummary(mm.HTML(listPage))
local count = 0
for code, order in pairs(orders) do
  count = count + 1
  print(string.format("order=%s detailsUrl=%s", code, order.detailsUrl))
  assert(code == "302-1234567-1234567" or code == "D01-7654321-7654321", "unexpected order code: " .. tostring(code))
  assert(order.detailsUrl == "/your-orders/order-details?orderID=" .. code, "unexpected detailsUrl: " .. tostring(order.detailsUrl))
  assert(order.detailsDate == 0, "list entry must force a detail fetch")
end
-- the inner order-card__header also matches the "order-card" XPath but carries no
-- order code; it must not produce a bogus order
assert(count == 2, "expected exactly 2 orders, got " .. count)

------------------------------------------------------------------ order details
local detailsPage = [[
<html><head><meta charset="utf-8"><title>Bestelldetails</title></head><body>
<div id="orderDetails">
  <span data-component="orderDate">12. Juni 2026</span>
  <span data-component="orderId">302-1234567-1234567</span>

  <div data-component="shippingAddress"><ul>
    <li>Max Muster</li><li>Musterstraße 1</li><li>12345 Musterstadt</li><li>Deutschland</li>
  </ul></div>

  <div class="a-fixed-left-grid"><div class="a-fixed-left-grid-inner">
    <div class="a-fixed-left-grid-col a-col-left"><img src="item1.jpg"></div>
    <div class="a-fixed-left-grid-col a-col-right"><div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle"><a href="/dp/B000000001">USB-C Ladegerät</a></div>
      <div data-component="unitPrice"><span class="a-price"><span class="a-offscreen">16,99€</span><span aria-hidden="true">16,99€</span></span></div>
      <div data-component="quantity"></div>
      <div data-component="orderedMerchant">Verkauf durch: Amazon</div>
    </div></div>
  </div></div>

  <div class="a-fixed-left-grid"><div class="a-fixed-left-grid-inner">
    <div class="a-fixed-left-grid-col a-col-left">
      <div class="od-item-view-qty"><span>2</span></div><img src="item2.jpg">
    </div>
    <div class="a-fixed-left-grid-col a-col-right"><div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle"><a href="/dp/B000000002">Kabel, 2 m</a></div>
      <div data-component="unitPrice"><span class="a-price"><span class="a-offscreen">8,49€</span><span aria-hidden="true">8,49€</span></span></div>
      <div data-component="quantity"></div>
    </div></div>
  </div></div>

  <div class="od-line-item-row"><span class="od-line-item-row-label">Zwischensumme:</span><span class="od-line-item-row-content">33,97&#160;€</span></div>
  <div class="od-line-item-row"><span class="od-line-item-row-label">Coupon:</span><span class="od-line-item-row-content">-1,82&#160;€</span></div>
  <div class="od-line-item-row"><span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span><span class="od-line-item-row-content a-text-bold">32,15&#160;€</span></div>
</div>
</body></html>]]

env.connectShopWithCheck = function() return mm.HTML(detailsPage) end
local order = orders["302-1234567-1234567"]
env.getOrderDetails(order)

print(string.format("order=%s date=%s total=%s sum=%s positions=%d",
  order.orderCode, os.date("%Y-%m-%d", order.bookingDate), order.orderTotal, order.orderSum, #order.orderPositions))
for i, p in ipairs(order.orderPositions) do
  print(string.format("  [%d] qty=%d amount=%d %s", i, p.qty, p.amount, p.purpose))
end
print("  addr: " .. tostring(order.endToEndReference))

assert(os.date("%Y-%m-%d", order.bookingDate) == "2026-06-12", "order date")
assert(#order.orderPositions == 2, "expected 2 items, got " .. #order.orderPositions)
local p1, p2 = order.orderPositions[1], order.orderPositions[2]
assert(p1.purpose == "USB-C Ladegerät" and p1.amount == 1699 and p1.qty == 1, "item 1")
assert(p2.purpose == "Kabel, 2 m" and p2.amount == 849 and p2.qty == 2, "item 2: unit price, quantity badge")
assert(order.orderSum == 3397, "items sum = 16,99 + 2 x 8,49, got " .. order.orderSum)
assert(order.orderTotal == 3215, "grand total (Gesamtsumme, after coupon), got " .. order.orderTotal)
assert(order.refundTransactions == nil, "no refund row -> no refund")
assert(order.endToEndReference == "Max Muster Musterstraße 1 12345 Musterstadt Deutschland",
  "address: " .. tostring(order.endToEndReference))
assert(order.detailsDate > os.time(), "next rescan scheduled")

print("SELFTEST OK")
