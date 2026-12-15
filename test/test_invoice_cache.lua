-- Run: test/run.sh test/test_invoice_cache.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {})
env.applyAccountAttribute("invoiceAccounts", "all", true)
env.applyAccountAttribute("invoiceFiltersMonths", "0", true)

local metas = {{
  identifier = "INV-AAA",
  url = "https://www.amazon.de/documents/download/INV-AAA/invoice.pdf",
  orderCode = "303-1234567-8901234",
  accountKind = "personal",
  accountNumber = "user@example.com",
  invoiceDate = os.time({year=2026, month=10, day=3, hour=12}),
  orderDate = os.time({year=2026, month=10, day=1, hour=12}),
  productName = "USB-C Kabel",
  label = "Rechnung",
}}
env.rememberInvoiceDocuments(metas)
assert(type(env.LocalStorage.invoiceDocuments) == "table")
assert(env.LocalStorage.invoiceDocuments["INV-AAA"] ~= nil)
local listed = env.listStoredInvoiceDocuments({})
assert(#listed == 1)
env.applyAccountAttribute("invoiceAccounts", "business", true)
listed = env.listStoredInvoiceDocuments({})
assert(#listed == 0)
env.applyAccountAttribute("invoiceAccounts", "all", true)
env.applyAccountAttribute("invoiceFiltersMonths", "2", true)
local now = os.time({year=2026, month=12, day=15, hour=12})
listed = env.listStoredInvoiceDocuments({ now = now })
assert(#listed == 0, "Oct invoice outside 2-month window from Dec")

print("test_invoice_cache: OK")
