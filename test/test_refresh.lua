-- End-to-end RefreshAccount run with the network stubbed: enumerates two
-- orders, fetches their details, books items/difference/contra/refund and
-- checks that settled (old) orders are never rescanned.
-- Run: test/run.sh test/test_refresh.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-orders.lua")
local head = '<html><head><meta charset="utf-8"></head><body>'
local listPage = head .. [[<a id="nav-orders" href="/your-orders/orders">x</a>
<form class="js-time-filter-form" action="/your-orders/orders"><select name="timeFilter" id="time-filter">
<option value="last30">30</option><option value="year-2020">2020</option></select></form>
<div class="order-card js-order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.302-1111111-1111111"></div>
<div class="order-card js-order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.302-2222222-2222222"></div>
</body></html>]]
local detail = head .. [[<div id="orderDetails"><span data-component="orderDate">20. März 2020</span>
<div data-component="purchasedItemsRightGrid"><div data-component="itemTitle">Thing</div>
<div data-component="unitPrice"><span class="a-offscreen">10,00€</span></div></div>
<div class="od-line-item-row"><span class="od-line-item-row-label">Gesamtsumme</span><span class="od-line-item-row-content a-text-bold">9,00&#160;€</span></div>
<div class="od-line-item-row"><span class="od-line-item-row-label">Summe der Erstattung</span><span class="od-line-item-row-content">4,00 €</span></div>
</div></body></html>]]
local urls = {}
local NS = getmetatable(mm.HTML(listPage)).__index
NS.click = function(self) return "GET", "click" end
NS.submit = function(self) return "GET", "submit" end
NS.select = function(self, v) end
env.connectShop = function(method, url) urls[#urls+1] = tostring(url); return mm.HTML(listPage) end
env.connectShopWithCheck = function(method, url) urls[#urls+1] = tostring(url); return mm.HTML(detail) end
local LS = {getOrders={mix=true}, loginCounter=2, lastLoginCounter=1}
env.LocalStorage = LS
env.html = mm.HTML(listPage)
local r = env.RefreshAccount({accountNumber="mix", owner="me"}, 0)
local sum = 0
for _, t in ipairs(r.transactions) do sum = sum + t.amount end
for _, o in pairs(LS.OrderCache) do assert(o.detailsDate == 253402300799) end
assert(#r.transactions == 2 * 5, "2 orders x (item, difference, contra, refund, refund contra): " .. #r.transactions)
assert(sum == 0, "mix account nets to zero")
for _, u in ipairs(urls) do assert(not u:find("/gp/message"), "message center must not be requested") end
print("TEST_REFRESH OK")
