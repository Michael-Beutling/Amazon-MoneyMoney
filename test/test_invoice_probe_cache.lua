-- Run: test/run.sh test/test_invoice_probe_cache.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {
  OrderCache = {},
  invoiceDocuments = {},
})
env.applyAccountAttribute("invoiceAccounts", "all", true)
env.applyAccountAttribute("invoiceFiltersMonths", "0", true)
env.applyAccountAttribute("limitOrders", "2", true)

local calls = {}
env.connectShopRaw = function(method, url)
  table.insert(calls, tostring(url))
  local u = tostring(url)
  if u:find("order-details", 1, true) then
    return [[<html><body><div id="orderDetails">
      <div data-component="orderDate">30. November 2026</div>
      <div data-component="purchasedItemsRightGrid">
        <div data-component="itemTitle">Probe Artikel</div>
        <div data-component="unitPrice"><span class="a-offscreen">1,00 €</span></div>
      </div>
    </div></body></html>]], "utf-8"
  end
  if u:find("invoice/popover", 1, true) then
    return [[<ul><li><a href="/gp/css/summary/print.html?orderID=1">Druckbare Bestellübersicht</a></li></ul>]], "utf-8"
  end
  return "<html></html>", "utf-8"
end

local now = os.time({year=2026, month=12, day=15, hour=12})
local old = now - 120 * 86400
for i = 1, 5 do
  local code = string.format("302-1000000-000000%d", i)
  env.LocalStorage.OrderCache[code] = {
    orderCode = code,
    bookingDate = old,
    subAccountKind = "personal",
    orderPositions = {{ purpose = "X", amount = 1, qty = 1 }},
  }
end

local function countDetailCalls()
  local n = 0
  for _, u in ipairs(calls) do
    if u:find("order-details", 1, true) then
      n = n + 1
    end
  end
  return n
end

env.discoverInvoicesFromOrderCache(now, { onlyMissing = true, onlyKind = "personal" })
assert(countDetailCalls() == 2, "probeLimit=2 expected, got "..tostring(countDetailCalls()))

local probedFirst = {}
for code, order in pairs(env.LocalStorage.OrderCache) do
  if order.invoiceProbedAt ~= nil then
    probedFirst[code] = true
    assert(order.invoiceProbeExhausted == true, "old empty probe must exhaust")
  end
end
assert((function()
  local n = 0
  for _ in pairs(probedFirst) do n = n + 1 end
  return n
end)() == 2)

-- Next call advances to other orders (still limited), never re-hits exhausted ones.
env.discoverInvoicesFromOrderCache(now, { onlyMissing = true, onlyKind = "personal" })
assert(countDetailCalls() == 4, "second batch probes two more, got "..tostring(countDetailCalls()))
env.discoverInvoicesFromOrderCache(now, { onlyMissing = true, onlyKind = "personal" })
assert(countDetailCalls() == 5, "third batch probes the last order")

-- All exhausted: even with aged invoiceProbedAt, no further network.
for _, order in pairs(env.LocalStorage.OrderCache) do
  assert(order.invoiceProbeExhausted == true)
  order.invoiceProbedAt = now - 30 * 86400
end
local callsBefore = #calls
env.discoverInvoicesFromOrderCache(now, { onlyMissing = true, onlyKind = "personal" })
assert(#calls == callsBefore, "exhausted probes must stay skipped")

-- mergeOrdersFromPage must not hit the network for invoice popovers.
local listHtml = assert(io.open("test/fixtures/amazon_invoice_list_card.html", "rb")):read("*all")
local mergeCallsBefore = #calls
env.mergeOrdersFromPage(mm.HTML(listHtml), env.LocalStorage.OrderCache, nil, "personal")
local mergeInvoiceCalls = 0
for i = mergeCallsBefore + 1, #calls do
  if calls[i]:find("invoice/popover", 1, true) then
    mergeInvoiceCalls = mergeInvoiceCalls + 1
  end
end
assert(mergeInvoiceCalls == 0, "RefreshAccount list merge must not discover invoices")

print("test_invoice_probe_cache: OK")
