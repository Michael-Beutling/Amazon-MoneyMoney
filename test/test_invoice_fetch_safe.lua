-- Run: test/run.sh test/test_invoice_fetch_safe.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {
  invoiceDocuments = {},
  cookies = "session-id=x; at-acbde=y",
})

env.connectShopRaw = function()
  error("network boom")
end

local html = env.fetchInvoicePopoverHtml("/your-orders/invoice/popover?orderId=303-1234567-8901234")
assert(html == nil, "popover must not raise on request failure")

local pdf, err = env.downloadInvoicePdf(
  "https://www.amazon.de/documents/download/INV-X/invoice.pdf")
assert(pdf == nil)
assert(type(err) == "string" and err ~= "")

print("test_invoice_fetch_safe: OK")
