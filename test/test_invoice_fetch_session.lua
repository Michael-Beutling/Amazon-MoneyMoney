-- FetchStatements after EndSession must still match the combined account.
-- Missing invoice meta must rediscover even when another invoice is already stored.
-- Run: test/run.sh test/test_invoice_fetch_session.lua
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

local personalMeta = {
  identifier = "INV-PER",
  url = "https://www.amazon.de/documents/download/INV-PER/invoice.pdf",
  orderCode = "303-1111111-1111111",
  accountKind = "personal",
  accountNumber = "AO.3PERSONALID01",
  invoiceDate = os.time({year=2026, month=11, day=1, hour=12}),
  orderDate = os.time({year=2026, month=11, day=1, hour=12}),
  productName = "Kabel",
  label = "Rechnung",
}
env.LocalStorage.invoiceDocuments = { ["INV-PER"] = personalMeta }
env.LocalStorage.OrderCache = {
  ["303-1111111-1111111"] = {
    orderCode = "303-1111111-1111111",
    bookingDate = personalMeta.orderDate,
    subAccountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    orderPositions = { { purpose = "Kabel" } },
  },
  ["303-2222222-2222222"] = {
    orderCode = "303-2222222-2222222",
    bookingDate = os.time({year=2026, month=11, day=2, hour=12}),
    subAccountKind = "business",
    accountNumber = "AO.3BUSINESSID02",
    orderPositions = { { purpose = "Adapter" } },
  },
}

-- Simulate EndSession clearing live credentials but keeping login key.
env.secUsername = nil
env.secPassword = nil
assert(env.amazonLoginIdentityEmail() == "user@example.com")
assert(env.matchesCombinedAccountEmail("user@example.com") == true)
assert(env.invoiceMetaMatchesAccount(personalMeta, { accountNumber = "user@example.com" }) == true)

local requested = {}
env.connectShopRaw = function(method, urlArg)
  local u = tostring(urlArg)
  table.insert(requested, u)
  if u:find("invoice/popover", 1, true) and u:find("303-2222222-2222222", 1, true) then
    return [[<ul class="invoice-list"><li>
      <a href="/documents/download/INV-BIZ/invoice.pdf">Rechnung</a>
      </li></ul>]], "utf-8"
  end
  if u:find("invoice/popover", 1, true) and u:find("303-1111111-1111111", 1, true) then
    error("order with stored invoice must not be rediscovered when onlyMissing")
  end
  if u:find("documents/download", 1, true) then
    return "%PDF-1.7\nok", "binary"
  end
  return "<html></html>", "utf-8"
end

local combined = { accountNumber = "user@example.com", attributes = { invoiceAccounts = "all" } }
local fetched = env.FetchStatements({ combined }, {})
assert(type(fetched) == "table")
assert(#fetched.statements >= 1)

local hasBiz = false
for _, st in ipairs(fetched.statements) do
  if st.identifier == "INV-BIZ" or (st.filename and st.filename:find("Adapter", 1, true)) then
    hasBiz = true
  end
end
-- business meta may use generated identifier
local docs = env.LocalStorage.invoiceDocuments
local bizStored = false
for _, meta in pairs(docs) do
  if type(meta) == "table" and meta.orderCode == "303-2222222-2222222" then
    bizStored = true
  end
end
assert(bizStored, "missing business invoice must be rediscovered")

local available = env.GetAvailableStatements(combined, nil)
assert(type(available) == "table" and #available >= 2, "combined account sees personal+business")

print("test_invoice_fetch_session: OK")
