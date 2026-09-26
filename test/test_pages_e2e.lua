-- End-to-end RefreshAccount runs against the saved real pages in test/pages/:
-- the real order list (year-2025, page 1) plus a second page listing the
-- orders we have detail pages for. Orders without a saved detail page get an
-- error page (no #orderDetails). Covers booking, mix netting, failure backoff,
-- no refetch on the next login, refund growth on rescan, blacklist and the
-- rescan policy for orders that have become old.
-- Run: test/run.sh test/test_pages_e2e.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-orders.lua")

local function readfile(p)
  local f = assert(io.open("test/pages/" .. p, "rb")); local s = f:read("*all"); f:close(); return s
end

local fails = 0
local function check(cond, msg)
  print((cond and "  ok  " or "  FAIL ") .. msg)
  if not cond then fails = fails + 1 end
end

-- fake clock (the plugin only uses os.time/os.date)
local clock = os.time()
env.os = setmetatable({time = function(t) if t then return os.time(t) end return clock end}, {__index = os})

local listHtml = readfile("list.html")
-- expected per page: {items total, difference, refund} (normal account:
-- expenses negative). Order codes are read from the pages, not written here.
local pages = {
  ["details-single.html"] = {-169.98, 0, 0},
  ["details-multi.html"] = {-33.97, 1.82, 0},
  ["details-multi-with-refund.html"] = {-52.50, 0, 6.73},
  ["details-digital.html"] = {-9.95, 0, 0},
  ["details-giftcard.html"] = {-15.00, 0, 0},
  ["details-quantity-other-than-1.html"] = {-23.18, 2.32, 0},
}
local details, codeOf, expect = {}, {}, {}  -- code -> file, file -> code, code -> expected
for file, e in pairs(pages) do
  local code = assert(mm.pageOrderCode(readfile(file)), "no order code in " .. file)
  details[code], codeOf[file], expect[code] = file, code, e
end
local detailOverride = {}
local listCodes = {}
for c in listHtml:gmatch('amzn1%.yourorders%.order%-card%.([D%d][%d-]+)') do listCodes[c] = true end

-- synthetic list page with the real filter select
local options = {}
for v in listHtml:gmatch('<option data%-ref="[^"]*" value="([^"]*)"') do options[#options + 1] = v end
local function listPage(codes)
  local out = {'<html><head><meta charset="utf-8"></head><body>',
    '<form class="js-time-filter-form" action="/your-orders/orders"><select name="timeFilter" id="time-filter">'}
  for _, v in ipairs(options) do out[#out + 1] = '<option value="' .. v .. '">' .. v .. '</option>' end
  out[#out + 1] = '</select></form>'
  for _, c in ipairs(codes) do
    out[#out + 1] = '<div class="order-card js-order-card" data-csa-c-slot-id="amzn1.yourorders.order-card.' .. c .. '"></div>'
  end
  out[#out + 1] = '</body></html>'
  return table.concat(out)
end
local page2codes = {}
for c in pairs(details) do page2codes[#page2codes + 1] = c end
table.sort(page2codes)

local state = {}
local requests, detailRequests
local NS = getmetatable(mm.HTML("<html/>")).__index
NS.select = function(self, v) state.pending = v end
NS.submit = function() return "GET", "submit" end
NS.click = function() return "GET", "next" end
env.connectShop = function(method, url)
  requests[#requests + 1] = url
  if url == "submit" then
    state.filter = state.pending
    if state.filter == "year-2025" then return mm.HTML(listHtml) end
    return mm.HTML(listPage({}))
  elseif url == "next" then
    assert(state.filter == "year-2025", "next only on year-2025")
    return mm.HTML(listPage(page2codes))
  end
  error("unexpected request " .. tostring(url))
end
env.connectShopWithCheck = function(method, url)
  local code = url:match("orderID=(.*)$")
  detailRequests[#detailRequests + 1] = code
  local file = details[code]
  if not file then return mm.HTML("<html><body><h1>Fehler</h1></body></html>") end
  return mm.HTML(detailOverride[code] or readfile(file))
end

local function setPage(p)
  for i = 1, math.huge do
    local name = debug.getupvalue(env.RefreshAccount, i)
    if name == nil then error("html upvalue not found") end
    if name == "html" then debug.setupvalue(env.RefreshAccount, i, p); return end
  end
end

local LS = {getOrders = {normal = true, mix = true, monthly = true}, loginCounter = 0}
env.LocalStorage = LS
local function run(accountNumber, newLogin, attributes, since)
  requests, detailRequests = {}, {}
  if newLogin then
    LS.loginCounter = LS.loginCounter + 1
    setPage(mm.HTML(listHtml))
  end
  return env.RefreshAccount({accountNumber = accountNumber, owner = "me", attributes = attributes}, since or 0)
end
local function byOrder(r)
  local t = {}
  for _, tr in ipairs(r.transactions) do
    t[tr.name] = t[tr.name] or {}
    table.insert(t[tr.name], tr)
  end
  return t
end
local function sum(list, pattern)
  local s = 0
  for _, tr in ipairs(list or {}) do
    if pattern == nil or (tr.purpose or ""):find(pattern, 1, true) then s = s + tr.amount end
  end
  return math.floor(s * 100 + 0.5) / 100
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

------------------------------------------------------------------ run 1
print("== first run, normal account ==")
local r = run("normal", true)
local expectedCodes = {}
for c in pairs(listCodes) do expectedCodes[c] = true end
for c in pairs(details) do expectedCodes[c] = true end
check(count(LS.OrderCache) == count(expectedCodes), "all orders of list + page 2 cached: " .. count(LS.OrderCache))
check(#detailRequests == count(expectedCodes), "one detail request per order: " .. #detailRequests)
local nexts = 0
for _, u in ipairs(requests) do if u == "next" then nexts = nexts + 1 end end
check(nexts == 1, "year-2025 paged once: " .. nexts)
local o = byOrder(r)
local balance = 0
for code, e in pairs(expect) do
  local items = sum(o[code]) - sum(o[code], "Difference") - sum(o[code], "Refund")
  check(items == e[1], code .. " items " .. items)
  check(sum(o[code], "Difference") == e[2], code .. " difference " .. sum(o[code], "Difference"))
  check(sum(o[code], "Refund") == e[3], code .. " refund " .. sum(o[code], "Refund"))
  balance = balance + e[1] + e[2] + e[3]
  check(LS.OrderCache[code].detailsDate > clock + 89 * 86400 and LS.OrderCache[code].detailsDate < clock + 181 * 86400,
    code .. " (recent) rescanned in 90-180 days")
end
check(math.abs(r.balance - balance) < 0.005, string.format("balance %.2f = %.2f", r.balance, balance))
local refundCode = codeOf["details-multi-with-refund.html"]
local qty = o[codeOf["details-quantity-other-than-1.html"]][1]
check(#o[codeOf["details-quantity-other-than-1.html"]] == 2 and qty.amount == -23.18, "qty 2 item booked once as 2 x 11,59")
-- hash of the shipping address, so it isn't spelled out here
check(qty.endToEndReference and mm.hash(qty.endToEndReference) == "9108a524", "address as endToEndReference")
for _, tr in ipairs(o[refundCode]) do
  if tr.purpose:find("Refund") then
    check(tr.bookingDate == LS.OrderCache[refundCode].bookingDate, "first refund on order date")
  end
end
local failed = 0
for c in pairs(listCodes) do
  if not details[c] then
    failed = failed + 1
    check(LS.OrderCache[c].detailsFailures == 1 and LS.OrderCache[c].detailsDate == clock + 86400,
      c .. " without detail page retries in 1 day")
    check(o[c] == nil, c .. " without details books nothing")
  end
end

------------------------------------------------------------------ mix, same login
print("== mix account, same login (no scan) ==")
r = run("mix", false)
check(#requests == 0 and #detailRequests == 0, "no requests without new login")
check(math.abs(sum(r.transactions)) < 0.005, "mix nets to zero: " .. sum(r.transactions))
check(r.balance == 0, "mix balance 0")

print("== monthly account, same login ==")
r = run("monthly", false)
check(math.abs(sum(r.transactions)) < 0.005, "monthly nets to zero: " .. sum(r.transactions))

------------------------------------------------------------------ run 2
print("== second login, same day ==")
r = run("normal", true)
check(#detailRequests == 0, "nothing refetched: " .. #detailRequests)
nexts = 0
for _, u in ipairs(requests) do if u == "next" then nexts = nexts + 1 end end
check(nexts == 0, "complete year-2025 listing stops on page 1 without new orders")

print("== login two days later ==")
clock = clock + 2 * 86400
r = run("normal", true)
check(#detailRequests == failed, "only the " .. failed .. " failed orders are retried: " .. #detailRequests)
for c in pairs(listCodes) do
  if not details[c] then
    check(LS.OrderCache[c].detailsFailures == 2 and LS.OrderCache[c].detailsDate == clock + 2 * 86400,
      c .. " second failure retries in 2 days")
  end
end

------------------------------------------------------------------ refund grows
print("== rescan refund order, refund grew to 10,00 ==")
local page = readfile(details[refundCode])
-- the refund row (and its copy in a popover) say "6,73 €"; the item price "6,73€"
detailOverride[refundCode] = page:gsub("6,73([^\226])", "10,00%1")
clock = clock + 86400
r = run("normal", true, {rescanOrder = refundCode})
local fetched = false
for _, c in ipairs(detailRequests) do if c == refundCode then fetched = true end end
check(fetched, "rescanOrder refetched")
o = byOrder(r)
local refunds = {}
for _, tr in ipairs(o[refundCode]) do
  if tr.purpose:find("Refund") then refunds[#refunds + 1] = tr end
end
table.sort(refunds, function(x, y) return x.bookingDate < y.bookingDate end)
check(#refunds == 2, "two refund transactions: " .. #refunds)
check(refunds[1] and refunds[1].amount == 6.73 and os.date("%Y-%m-%d", refunds[1].bookingDate) == "2026-05-25",
  "original refund unchanged")
check(refunds[2] and math.abs(refunds[2].amount - 3.27) < 0.005 and refunds[2].bookingDate == clock,
  "difference 3,27 booked on detection day")
check(#o[refundCode] == 4 + 2, "items not duplicated: " .. #o[refundCode])

print("== rescan again, same refund ==")
r = run("normal", true, {rescanOrder = refundCode})
o = byOrder(r)
check(sum(o[refundCode], "Refund") == 10.00, "still 10,00 refunded in total: " .. sum(o[refundCode], "Refund"))

------------------------------------------------------------------ blacklist
print("== blacklist refund order ==")
r = run("normal", false, {rescanOrder = "", blackListOrders = refundCode})
o = byOrder(r)
check(o[refundCode] == nil, "no transactions for blacklisted order")
local bal = 0
for code, e in pairs(expect) do if code ~= refundCode then bal = bal + e[1] + e[2] + e[3] end end
check(math.abs(r.balance - bal) < 0.005, string.format("balance without blacklisted order %.2f = %.2f", r.balance, bal))
run("normal", false, {blackListOrders = ""})

------------------------------------------------------------------ old orders
print("== two years later: due orders rescanned once, then never ==")
clock = clock + 2 * 365 * 86400
r = run("normal", true, {})
check(#detailRequests == count(expectedCodes), "all due orders fetched: " .. #detailRequests)
for code in pairs(details) do
  check(LS.OrderCache[code].detailsDate == 253402300799, code .. " now old: never rescanned")
end
r = run("normal", true, {})
check(#detailRequests == 0, "next login fetches nothing (failed orders back off 4 days): " .. #detailRequests)
o = byOrder(r)
check(sum(o[refundCode], "Refund") == 10.00, "refunds unchanged after rescans: " .. sum(o[refundCode], "Refund"))

print(string.rep("-", 50))
if fails > 0 then print(fails .. " FAILED"); os.exit(1) end
print("TEST_PAGES_E2E OK")
