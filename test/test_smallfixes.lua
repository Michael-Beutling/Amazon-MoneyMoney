-- Small robustness fixes: detail-fetch back-off, logout, legacy address
-- fallback scoping, blackListOrders not leaking as a global, blacklisted
-- returns, RegressionTest.
-- Run: test/run.sh test/test_smallfixes.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-orders.lua")
local DAY = 24 * 60 * 60
assert(env.io == nil, "default shim load behaves like the signed build (no io)")

-- failed detail fetches back off 1, 2, 4 ... days (max 30), success resets
do
  local bad = true
  local good = [[<html><head><meta charset="utf-8"></head><body><div id="orderDetails">
<span data-component="orderDate">20. Dezember 2025</span></div></body></html>]]
  env.connectShopWithCheck = function()
    return mm.HTML(bad and "<html><body>Fehler</body></html>" or good)
  end
  local order = {orderCode="302-1234567-1234567", orderPositions={}, orderSum=0, orderTotal=0, bookingDate=os.time(), detailsDate=0}
  for i, days in ipairs({1, 2, 4, 8, 16, 30, 30}) do
    local now = os.time()
    env.getOrderDetails(order)
    assert(order.detailsFailures == i, "failure count " .. i)
    assert(math.abs(order.detailsDate - (now + days * DAY)) <= 2, "failure " .. i .. " retries in " .. days .. " days")
  end
  bad = false
  env.getOrderDetails(order)
  assert(order.detailsFailures == nil, "success resets the failure count")
  assert(order.detailsDate > os.time() + 89 * DAY, "success schedules a normal rescan")
end

-- logout: clicks the link once, skips the request when there is no link
do
  -- the plugin's current page is a file-local upvalue of EndSession
  local function setPage(content)
    for i = 1, math.huge do
      local name = debug.getupvalue(env.EndSession, i)
      if name == nil then error("html upvalue not found") end
      if name == "html" then debug.setupvalue(env.EndSession, i, mm.HTML(content)); return end
    end
  end
  local NS = getmetatable(mm.HTML("<html/>")).__index
  local clicks = 0
  NS.click = function() clicks = clicks + 1; return "GET", "/sign-out" end
  local requests = {}
  env.connectShop = function(method, url) requests[#requests + 1] = url; return mm.HTML("<html/>") end
  setPage('<html><body><a id="nav-item-signout" href="/gp/flex/sign-out.html">Abmelden</a></body></html>')
  env.EndSession()
  assert(clicks == 1 and #requests == 1 and requests[1] == "/sign-out", "logout link clicked once")
  setPage("<html><body>no link</body></html>")
  env.EndSession()
  assert(#requests == 1, "no logout request without a logout link")
end

-- legacy address fallback reads only the given details node, not the whole page
do
  local page = mm.HTML([[<html><body>
<div class="od-shipping-address-container"><div class="a-row">Other Person</div></div>
<div id="orderDetails"><div class="od-shipping-address-container"><div class="a-row">Max Muster</div>
<div class="displayAddressDiv">Street 1</div></div></div></body></html>]])
  local order = {}
  env.getOrderaddress(page:xpath('//div[@id="orderDetails"]'), order)
  assert(order.endToEndReference == "Max Muster Street 1", "address: " .. tostring(order.endToEndReference))
end

-- blackListOrders stays local to RefreshAccount
do
  env.LocalStorage = {getOrders={normal=true}, loginCounter=1, lastLoginCounter=1, OrderCache={}}
  env.RefreshAccount({accountNumber="normal", owner="me"}, 0)
  assert(rawget(env, "blackListOrders") == nil, "blackListOrders must not be a global")
end

-- blacklisted orders book nothing, including returns cached by old versions
do
  local d = os.time{year=2025, month=12, day=20, hour=12}
  env.LocalStorage = {getOrders={normal=true}, loginCounter=1, lastLoginCounter=1, OrderCache={
    ["302-0000001-0000001"] = {orderCode="302-0000001-0000001", bookingDate=d, orderTotal=999, orderSum=999,
      detailsDate=1e10, orderPositions={{purpose="Thing", amount=999, qty=1}},
      refundTransactions={[d]={[999]={}}}, returns={[d]={[999]={["Thing"]={}}}}},
  }}
  local r = env.RefreshAccount({accountNumber="normal", owner="me",
    attributes={blackListOrders="302-0000001-0000001"}}, 0)
  for _, t in ipairs(r.transactions) do
    assert(t.name ~= "302-0000001-0000001", "blacklisted order booked: " .. tostring(t.purpose))
  end
  assert(r.balance == 0, "blacklisted order not in balance")
end

-- RegressionTest (debug builds) closes its files: with `transFile.close()`
-- the call targets stdout instead, so the result file stays open and unflushed. It is
-- file-local, so run it through RefreshAccount with debug on; the account
-- number is the file prefix of the master/result JSON files. Needs an unsigned
-- build (RegressionTest only runs when io exists).
do
  local env = mm.loadPlugin("amazon-orders.lua", {unsigned=true})
  local prefix = os.tmpname()
  local f = assert(io.open(prefix .. "_transactions_master.json", "wb")); f:write("{}"); f:close()
  env.LocalStorage = {getOrders={[prefix]=true}, loginCounter=1, lastLoginCounter=1, OrderCache={}}
  collectgarbage("stop") -- a GC finalizer would close (and flush) a leaked handle
  local ok, err = pcall(env.RefreshAccount, {accountNumber=prefix, owner="me", attributes={debug="true"}}, 0)
  local r = io.open(prefix .. "_transactions.json", "rb")
  local written = r and r:read("*all"); if r then r:close() end
  collectgarbage("restart")
  os.remove(prefix .. "_transactions_master.json"); os.remove(prefix .. "_transactions.json"); os.remove(prefix)
  os.remove("amazon-debug.log")
  assert(ok, "RegressionTest.run failed: " .. tostring(err))
  assert(written == "{}", "regression result file closed and flushed, got " .. tostring(written))
end

print("TEST_SMALLFIXES OK")
