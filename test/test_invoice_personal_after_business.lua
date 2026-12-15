-- After business portal discovery, personal invoice rediscovery must still run
-- for OrderCache rows without subAccountKind (active session is business).
-- Run: test/run.sh test/test_invoice_personal_after_business.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {
  cacheVersion = 23,
  invoiceDocuments = {},
  cookies = "session-id=x; at-acbde=y",
  discoveredSubAccounts = {
    { kind = "personal", accountNumber = "A3PERSONALID01", label = "Personal" },
    { kind = "business", accountNumber = "A3BUSINESSID02", label = "Altanis GmbH" },
  },
})
env.secUsername = "user@example.com"
env.LocalStorage._activeLoginKey = "user@example.com"

local orderDate = os.time({ year = 2026, month = 11, day = 15, hour = 12 })
env.LocalStorage.OrderCache = {
  ["303-1111111-1111111"] = {
    orderCode = "303-1111111-1111111",
    bookingDate = orderDate,
    -- Intentionally no subAccountKind: stamped incorrectly if active session wins.
    orderPositions = { { purpose = "Privatartikel" } },
  },
  ["303-2222222-2222222"] = {
    orderCode = "303-2222222-2222222",
    bookingDate = orderDate,
    subAccountKind = "business",
    accountNumber = "AO.3BUSINESSID02",
    orderPositions = { { purpose = "Firmenartikel" } },
  },
}

-- Business SPA shell makes activeAmazonSubAccountKind() == business.
local spaShell = env.HTML([[
<html><body><div id="ab-your-orders-anticsrf-token">token</div></body></html>]])
env.bindActiveHtml(spaShell)
assert(env.activeAmazonSubAccountKind() == "business")

local requested = {}
env.connectShopRaw = function(_, urlArg)
  local u = tostring(urlArg)
  table.insert(requested, u)
  if u:find("b2b/invoices", 1, true) then
    return [[<html><head><title>Rechnungen</title></head><body>
      <input name="anti-csrftoken-a2z" value="csrf-token"/>
      <script>window.pageContext={"groupId":"A3BUSINESSID02"}</script>
      </body></html>]], "utf-8"
  end
  if u:find("/b2b/invoices/transactions/", 1, true) then
    return [[{"totalTransactionsCount":0,"transactionSummaries":[]}]], "utf-8"
  end
  if u:find("order-details", 1, true) and u:find("303-1111111-1111111", 1, true) then
    return [[<html><body><div id="orderDetails">Bestellung 303-1111111-1111111</div></body></html>]], "utf-8"
  end
  if u:find("invoice/popover", 1, true) and u:find("303-1111111-1111111", 1, true) then
    return [[<ul class="invoice-list"><li>
      <a href="/documents/download/INV-PRIV/invoice.pdf">Rechnung</a>
      </li></ul>]], "utf-8"
  end
  if u:find("invoice/popover", 1, true) and u:find("303-2222222-2222222", 1, true) then
    error("explicit business order must not use personal popover path when onlyKind=personal")
  end
  if u:find("documents/download", 1, true) then
    return "%PDF-1.7\nprivate", "binary"
  end
  if u:find("order-history", 1, true) or u:find("your-orders", 1, true) then
    return [[<html><body><div id="nav-orders">orders</div></body></html>]], "utf-8"
  end
  return "<html><body></body></html>", "utf-8"
end

env.ensureAmazonSubAccountSession = function()
  return nil
end

local combined = {
  accountNumber = "user@example.com",
  attributes = { invoiceFiltersMonths = "2" },
}
local fetched = env.FetchStatements({ combined }, {})
assert(type(fetched) == "table", "FetchStatements must return a table")

local foundPrivate = false
for _, meta in pairs(env.LocalStorage.invoiceDocuments or {}) do
  if type(meta) == "table" and meta.orderCode == "303-1111111-1111111" then
    foundPrivate = true
    assert(meta.accountKind == "personal", "untyped order must be discovered as personal")
  end
end
assert(foundPrivate, "personal invoice must be discovered after business portal")

local sawPopover = false
for _, u in ipairs(requested) do
  if u:find("invoice/popover", 1, true) and u:find("303-1111111-1111111", 1, true) then
    sawPopover = true
  end
end
assert(sawPopover, "personal popover must be requested")

print("test_invoice_personal_after_business: OK")
