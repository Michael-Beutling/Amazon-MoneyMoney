-- Order-list scanning across runs against a fake server:
-- * the order list the login ended on is reused (no homepage reload)
-- * a filter listed to the end before stops at the first page without new orders
-- * incomplete filters, cache resets and orders found earlier in the same run
--   (e.g. by last30 before months-3) never stop the listing early
-- Run: test/run.sh test/test_pagination.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-orders.lua")

local server = {}   -- filter value -> list of pages, each a list of order-number suffixes
local filters = {}  -- option values in select order
local state = {filter = nil, page = 1}
local requests = {}

local function code(n) return string.format("302-%07d-0000000", n) end
local function page()
  local out = {'<html><head><meta charset="utf-8"></head><body>',
    '<form class="js-time-filter-form" action="/your-orders/orders"><select name="timeFilter" id="time-filter">'}
  for _, f in ipairs(filters) do out[#out + 1] = '<option value="' .. f .. '">' .. f .. '</option>' end
  out[#out + 1] = '</select></form>'
  local pages = server[state.filter] or {}
  for _, n in ipairs(pages[state.page] or {}) do
    out[#out + 1] = '<div class="order-card js-order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.' .. code(n) .. '"></div>'
  end
  if state.page < #pages then
    out[#out + 1] = '<ul class="a-pagination"><li class="a-last"><a href="/next">Weiter</a></li></ul>'
  end
  out[#out + 1] = '</body></html>'
  return mm.HTML(table.concat(out))
end

local NS = getmetatable(mm.HTML("<html/>")).__index
NS.select = function(self, value) state.pending = value end
NS.submit = function() return "GET", "submit" end
NS.click = function() return "GET", "next" end
env.connectShop = function(method, url)
  if url == "submit" then state.filter, state.page = state.pending, 1
  elseif url == "next" then state.page = state.page + 1
  end
  requests[#requests + 1] = url == "submit" and (state.filter .. "#1")
    or url == "next" and (state.filter .. "#" .. state.page) or tostring(url)
  return page()
end
env.connectShopWithCheck = function() return mm.HTML("<html><body></body></html>") end

-- set the plugin's file-local current page (upvalue `html` of RefreshAccount)
local function setPage(p)
  for i = 1, math.huge do
    local name = debug.getupvalue(env.RefreshAccount, i)
    if name == nil then error("html upvalue not found") end
    if name == "html" then debug.setupvalue(env.RefreshAccount, i, p); return end
  end
end

local LS = {getOrders = {normal = true}, loginCounter = 0}
env.LocalStorage = LS
local function run()
  requests = {}
  LS.loginCounter = LS.loginCounter + 1
  state.filter, state.page = filters[1], 1
  setPage(page())   -- the login ended on the order list
  env.RefreshAccount({accountNumber = "normal", owner = "me"}, 0)
  return table.concat(requests, " ")
end
local function known(n) return LS.OrderCache[code(n)] ~= nil end

filters = {"last30"}

-- 1st run: everything is new, all pages listed; the order list is not reloaded
server.last30 = {{1, 2}, {3, 4}, {5}}
local r = run()
assert(r == "last30#1 last30#2 last30#3", "first run lists all pages: " .. r)
assert(known(5), "all orders known")

-- 2nd run: one new order on top, everything below was listed before
server.last30 = {{6, 1}, {2, 3}, {4, 5}}
r = run()
assert(r == "last30#1 last30#2", "stops after the first page without new orders: " .. r)
assert(known(6), "new order added")

-- nothing new at all: only the first page
r = run()
assert(r == "last30#1", "no new orders -> one page: " .. r)

-- listing aborted earlier (flag missing): must list to the end
LS.orderFilterComplete = {}
server.last30 = {{6, 1}, {2, 3}, {4, 5}, {7}}
r = run()
assert(r == "last30#1 last30#2 last30#3 last30#4", "incomplete filter lists all pages: " .. r)
assert(known(7), "order on the last page found")

-- no refresh for two months, both filters listed completely before: last30 adds
-- the newest orders, which then fill months-3's first page. Those don't count as
-- "already known", so months-3 goes on to the 31-90 day old orders (22, 23).
filters = {"last30", "months-3"}
LS.orderFilterComplete["months-3"] = true
server.last30 = {{20, 21}, {6, 1}}
server["months-3"] = {{20, 21}, {22, 23}, {1, 2}, {3, 4}}
r = run()
assert(r == "last30#1 last30#2 months-3#1 months-3#2 months-3#3", "same-run orders don't stop the listing: " .. r)
assert(known(22) and known(23), "31-90 day old orders found")

-- after a cache reset everything is new again, even with stale flags
LS.OrderCache, LS.orderFilterCache = {}, {}   -- orderFilterComplete deliberately kept
server.last30 = {{20, 21}}
r = run()
assert(r == "last30#1 months-3#1 months-3#2 months-3#3 months-3#4", "reset cache lists everything: " .. r)
assert(known(4), "oldest order found again")

-- a page that is not an order list is reloaded via homepage + orders link
requests = {}
LS.loginCounter = LS.loginCounter + 1
setPage(mm.HTML('<html><body><a id="nav-orders" href="/your-orders/orders">Bestellungen</a></body></html>'))
env.RefreshAccount({accountNumber = "normal", owner = "me"}, 0)
-- (the stub reports the orders-link click as a "next" request)
assert(requests[1] == "https://www.amazon.de" and #requests > 2, "reloads homepage + order list: " .. table.concat(requests, " "))

print("TEST_PAGINATION OK")
