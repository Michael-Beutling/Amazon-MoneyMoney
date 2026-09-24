-- Account attributes (MoneyMoney account settings, always strings) override
-- config values of every type and string constants.
-- Run: test/run.sh test/test_attributes.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-orders.lua")

local list = [[<html><head><meta charset="utf-8"></head><body>
<form class="js-time-filter-form" action="/your-orders/orders"><select name="timeFilter"><option value="last30">30</option></select></form>
<div class="order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.302-0000001-0000001"></div>
<div class="order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.302-0000002-0000002"></div>
<div class="order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.302-0000003-0000003"></div>
</body></html>]]
local NS = getmetatable(mm.HTML("<html/>")).__index
NS.select = function() end
NS.submit = function() return "GET", "submit" end
NS.click = function() return "GET", "click" end
env.connectShop = function() return mm.HTML(list) end
local details = {}
env.connectShopWithCheck = function(method, url) details[#details + 1] = url; return mm.HTML("<html><body></body></html>") end

local LS = {getOrders = {normal = true}, loginCounter = 1, lastLoginCounter = 0}
env.LocalStorage = LS
local r = env.RefreshAccount({accountNumber = "normal", owner = "me", attributes = {
  limitOrders = "2",                        -- number config
  orderDetailsUrl = "/custom?id=",          -- string constant
  noRefresh = "false",                      -- boolean config
}}, 0)
assert(#details == 2, "limitOrders=2 -> 2 of 3 orders fetched, got " .. #details)
for _, url in ipairs(details) do assert(url:find("^/custom%?id=302%-"), "orderDetailsUrl override used: " .. url) end
local more = false
for _, t in ipairs(r.transactions) do more = more or t.name == "There are still more orders left..." end
assert(more, "limit reached -> 'more orders left' hint")
assert(LS.patcher.limitOrders == "2", "attributes remembered for the next login")

-- a non-numeric value leaves the number config alone; the failed fetches of the
-- first run back off, so only the remaining order is fetched
env.applyAttribute("limitOrders", "lots")
LS.loginCounter = LS.loginCounter + 1
details = {}
env.RefreshAccount({accountNumber = "normal", owner = "me"}, 0)
assert(#details == 1, "remaining order fetched: " .. #details)

-- string config: blacklisted orders are never fetched
env = mm.loadPlugin("amazon-orders.lua")
env.connectShop = function() return mm.HTML(list) end
details = {}
env.connectShopWithCheck = function(method, url) details[#details + 1] = url; return mm.HTML("<html><body></body></html>") end
env.LocalStorage = {getOrders = {normal = true}, loginCounter = 1, lastLoginCounter = 0}
env.RefreshAccount({accountNumber = "normal", owner = "me", attributes = {blackListOrders = "302-0000003-0000003"}}, 0)
assert(#details == 2, "2 of 3 fetched: " .. #details)
for _, url in ipairs(details) do assert(not url:find("302%-0000003"), "blacklisted order fetched: " .. url) end

print("TEST_ATTRIBUTES OK")
