-- Run: test/run.sh test/test_invoice_statements.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {
  invoiceDocuments = {},
  cookies = "session-id=x; at-acbde=y",
})

assert(env.isPdfResponse("%PDF-1.4\n...") == true)
assert(env.isPdfResponse("<html>") == false)
assert(env.isPdfResponse(nil) == false)

env.connectShopRaw = function(method, urlArg)
  assert(method == "GET")
  local u = tostring(urlArg)
  if u:find("INV%-OK") or u:find("INV-OK", 1, true) or u:find("INV%-AAA") or u:find("INV-AAA", 1, true) then
    return "%PDF-1.7\nok", "binary"
  end
  if u:find("documents/download", 1, true) then
    return "%PDF-1.7\nfake", "binary"
  end
  return "<html>login</html>", "utf-8"
end

local pdf, err = env.downloadInvoicePdf(
  "https://www.amazon.de/documents/download/INV-OK/invoice.pdf")
assert(pdf ~= nil and pdf:sub(1,5) == "%PDF-", tostring(err))
pdf, err = env.downloadInvoicePdf(
  "https://www.amazon.de/gp/css/summary/print.html?orderID=1")
assert(pdf == nil)

env.LocalStorage.invoiceDocuments = {
  ["INV-AAA"] = {
    identifier = "INV-AAA",
    url = "https://www.amazon.de/documents/download/INV-AAA/invoice.pdf",
    orderCode = "303-1234567-8901234",
    accountKind = "personal",
    accountNumber = "user@example.com",
    invoiceDate = os.time({year=2026, month=11, day=30, hour=12}),
    orderDate = os.time({year=2026, month=11, day=30, hour=12}),
    productName = "USB-C Kabel",
    label = "Rechnung",
  },
}
env.applyAccountAttribute("invoiceAccounts", "all", true)
env.applyAccountAttribute("invoiceFiltersMonths", "0", true)

local available = env.GetAvailableStatements({accountNumber="user@example.com"}, nil)
assert(type(available) == "table" and #available >= 1)

local fetched = env.FetchStatements(
  {{accountNumber="user@example.com"}},
  {})
assert(type(fetched) == "table" and type(fetched.statements) == "table")
assert(#fetched.statements == 1)
assert(fetched.statements[1].filename:match("%.pdf$"))
assert(fetched.statements[1].pdf:sub(1,5) == "%PDF-")
assert(fetched.statements[1].filename:find("20261130", 1, true))

local skipped = env.FetchStatements(
  {{accountNumber="user@example.com"}},
  {"INV-AAA"})
assert(#skipped.statements == 0)

print("test_invoice_statements: OK")
