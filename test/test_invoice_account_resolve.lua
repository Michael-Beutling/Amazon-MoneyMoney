-- Run: test/run.sh test/test_invoice_account_resolve.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {
  invoiceDocuments = {},
  cookies = "session-id=x; at-acbde=y",
})
env.secUsername = "user@example.com"
env.LocalStorage.discoveredSubAccounts = {
  { kind = "personal", accountNumber = "A3PERSONALID01", label = "Personal" },
  { kind = "business", accountNumber = "A3BUSINESSID02", label = "Altanis GmbH" },
}

local personalAcc = { accountNumber = "AO.3PERSONALID01", attributes = { invoiceAccounts = "all" } }
local businessAcc = { accountNumber = "AO.3BUSINESSID02", attributes = { invoiceAccounts = "all" } }
local combinedAcc = { accountNumber = "user@example.com", attributes = { invoiceAccounts = "all" } }

local businessMeta = {
  identifier = "INV-BIZ",
  url = "https://www.amazon.de/documents/download/INV-BIZ/invoice.pdf",
  accountKind = "business",
  accountNumber = "AO.3BUSINESSID02",
  invoiceDate = os.time({year=2026, month=11, day=1, hour=12}),
  orderDate = os.time({year=2026, month=11, day=1, hour=12}),
  productName = "Adapter",
  label = "Rechnung",
}

assert(env.resolveInvoiceAccount({ personalAcc }, businessMeta) == nil,
  "must not fall back to first account")
assert(env.resolveInvoiceAccount({ personalAcc, businessAcc }, businessMeta) == businessAcc)
assert(env.resolveInvoiceAccount({ combinedAcc }, businessMeta) == combinedAcc)
assert(env.invoiceMetaMatchesAccount(businessMeta, personalAcc) == false)
assert(env.invoiceMetaMatchesAccount(businessMeta, businessAcc) == true)
assert(env.invoiceMetaMatchesAccount(businessMeta, combinedAcc) == true)

env.LocalStorage.invoiceDocuments = { ["INV-BIZ"] = businessMeta }
env.connectShopRaw = function()
  return "%PDF-1.7\nok", "binary"
end

local fetchedWrong = env.FetchStatements({ personalAcc }, {})
assert(type(fetchedWrong) == "table" and #fetchedWrong.statements == 0,
  "personal-only fetch must skip business invoice")

local fetchedOk = env.FetchStatements({ personalAcc, businessAcc }, {})
assert(#fetchedOk.statements == 1)
assert(fetchedOk.statements[1].account == businessAcc)

local personalOnly = {
  accountNumber = "AO.3PERSONALID01",
  attributes = { invoiceAccounts = "personal", invoiceFiltersMonths = "0" },
}
env.LocalStorage.invoiceDocuments = {
  ["INV-BIZ"] = businessMeta,
  ["INV-PER"] = {
    identifier = "INV-PER",
    url = "https://www.amazon.de/documents/download/INV-PER/invoice.pdf",
    accountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    invoiceDate = os.time({year=2026, month=11, day=2, hour=12}),
    orderDate = os.time({year=2026, month=11, day=2, hour=12}),
    productName = "Kabel",
    label = "Rechnung",
  },
}
local filtered = env.FetchStatements({ personalOnly }, {})
assert(#filtered.statements == 1)
assert(filtered.statements[1].identifier == "INV-PER")

print("test_invoice_account_resolve: OK")
