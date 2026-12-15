-- Run: test/run.sh test/test_invoice_extract.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

assert(env.isInvoiceDocumentLabel("Rechnung herunterladen") == true)
assert(env.isInvoiceDocumentLabel("Rechnung") == true)
assert(env.isInvoiceDocumentLabel("Rechnung 1") == true)
assert(env.isInvoiceDocumentLabel("Tax Invoice") == true)
assert(env.isInvoiceDocumentLabel("Lieferschein") == false)
assert(env.isInvoiceDocumentLabel("Druckbare Bestellübersicht") == false)
assert(env.isInvoiceDocumentLabel("Rechnung anfordern") == false)
assert(env.isRejectedInvoiceDocumentLabel("Lieferschein") == true)

local orderCtx = {
  orderCode = "302-5485575-6866738",
  orderDate = os.time({year=2026, month=11, day=30, hour=12}),
  accountKind = "personal",
  accountNumber = "user@example.com",
  productName = "Grillspatel für Grill",
}

local f = assert(io.open("test/fixtures/amazon_invoice_popover_multi.html", "rb"))
local multi = f:read("*all"); f:close()
local found = env.extractInvoiceCandidates(mm.HTML(multi), orderCtx)
assert(#found == 2, "expected two real invoice PDFs, got "..tostring(#found))
assert(found[1].url:find("/documents/download/", 1, true))
local name = env.buildInvoiceFilename(found[1])
assert(name:match("^%d%d%d%d%d%d%d%d .+%.pdf$"), name)
assert(env.sanitizeInvoiceProductName("", "302-5485575-6866738")
  == "Bestellung-302-5485575-6866738")

local sf = assert(io.open("test/fixtures/amazon_invoice_popover_single.html", "rb"))
local single = sf:read("*all"); sf:close()
local one = env.extractInvoiceCandidates(mm.HTML(single), orderCtx)
assert(#one == 1)

local bad = env.normalizeInvoiceDownloadUrl(
  "https://evil.example/documents/download/x/invoice.pdf")
assert(bad == nil)

local bizList = assert(io.open("test/fixtures/amazon_invoice_business_list_snippet.html", "rb"))
local bizHtml = bizList:read("*all"); bizList:close()
local pops = env.collectInvoicePopoverUrlsFromListHtml(mm.HTML(bizHtml))
assert(#pops == 1, "business data-a-popover url")
assert(pops[1]:find("invoice/popover", 1, true))
assert(pops[1]:find("303%-7172429%-9548350"))

local persList = assert(io.open("test/fixtures/amazon_invoice_list_card.html", "rb"))
local persHtml = persList:read("*all"); persList:close()
local pops2 = env.collectInvoicePopoverUrlsFromListHtml(mm.HTML(persHtml))
assert(#pops2 >= 1)

print("test_invoice_extract: OK")
