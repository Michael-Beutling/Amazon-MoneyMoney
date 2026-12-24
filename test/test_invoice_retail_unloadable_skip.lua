-- Retail unloadable orders: details HTTP 200, /invoice/popover → HTTP 403
-- (MoneyMoney aborts). Must not request popover.
-- Run: test/run.sh test/test_invoice_retail_unloadable_skip.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {
  cacheVersion = 23,
  invoiceDocuments = {},
  cookies = "session-id=x; at-acbde=y",
  discoveredSubAccounts = {
    { kind = "personal", accountNumber = "A3PERSONALID01", label = "Personal" },
  },
})
env.secUsername = "user@example.com"

assert(env.retailOrderDetailsUrl("303-3264388-0339515")
  == "/gp/your-account/order-details?orderID=303-3264388-0339515")
assert(env.invoiceOrderDetailsUrl("303-3264388-0339515")
  == env.retailOrderDetailsUrl("303-3264388-0339515"))

env.LocalStorage.OrderCache = {
  ["303-3264388-0339515"] = {
    orderCode = "303-3264388-0339515",
    bookingDate = os.time({year=2026, month=11, day=12, hour=12}),
    subAccountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    orderPositions = { { purpose = "Unbekannt" } },
  },
  ["303-1656784-8251549"] = {
    orderCode = "303-1656784-8251549",
    bookingDate = os.time({year=2026, month=11, day=13, hour=12}),
    subAccountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    orderPositions = { { purpose = "Kabel" } },
  },
}

local requested = {}
env.connectShopRaw = function(method, urlArg)
  local u = tostring(urlArg)
  table.insert(requested, u)
  if u:find("order-details", 1, true) and u:find("303-3264388-0339515", 1, true) then
    return [[<html><body><div class="a-box a-alert a-alert-error" id="errorbanner">
      <h4 class="a-alert-heading">Wir können deine Bestelldetails nicht laden</h4>
      </div></body></html>]], "utf-8"
  end
  if u:find("order-details", 1, true) and u:find("303-1656784-8251549", 1, true) then
    return [[<html><body><div id="orderDetails">
      <span>Bestellung 303-1656784-8251549</span>
      </div></body></html>]], "utf-8"
  end
  if u:find("invoice/popover", 1, true) and u:find("303-3264388-0339515", 1, true) then
    error("unloadable retail must not request invoice popover")
  end
  if u:find("invoice/popover", 1, true) and u:find("303-1656784-8251549", 1, true) then
    return [[<ul class="invoice-list"><li>
      <a href="/documents/download/retail-ok/invoice.pdf">Rechnung</a>
      </li></ul>]], "utf-8"
  end
  error("unexpected request: " .. u)
end

env.discoverInvoicesFromOrderCache(os.time())

local sawBad, sawGood = false, false
for _, u in ipairs(requested) do
  if u:find("invoice/popover", 1, true) and u:find("303-3264388", 1, true) then
    sawBad = true
  end
  if u:find("invoice/popover", 1, true) and u:find("303-1656784", 1, true) then
    sawGood = true
  end
end
assert(sawBad == false, "unloadable retail must not hit popover")
assert(sawGood == true, "loadable retail must fetch popover")

local docs = env.LocalStorage.invoiceDocuments or {}
local found = false
for _, meta in pairs(docs) do
  if type(meta) == "table" and meta.orderCode == "303-1656784-8251549" then
    found = true
  end
end
assert(found, "loadable retail invoice meta stored")

print("test_invoice_retail_unloadable_skip: OK")
