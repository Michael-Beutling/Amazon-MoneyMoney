-- Run: test/run.sh test/test_invoice_pdf_assign.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")

local function readFile(path)
  local f = assert(io.open(path, "rb"))
  local data = f:read("*all")
  f:close()
  return data
end

local grillText = readFile("test/fixtures/amazon_invoice_personal_grill.txt")
local wineText = readFile("test/fixtures/amazon_invoice_personal_wine.txt")
local multiPdf = readFile("test/fixtures/amazon_invoice_business_multi.pdf")
local twoItemsPdf = readFile("test/fixtures/amazon_invoice_business_two_items.pdf")

local env = mm.loadPlugin("amazon-bestellungen.lua", {
  invoiceDocuments = {},
})

local grillName = env.firstProductNameFromInvoicePdfText(grillText, "DE6CAQC5DAEUD")
assert(grillName and grillName:find("Grillspatel", 1, true), tostring(grillName))

local wineName = env.firstProductNameFromInvoicePdfText(wineText, "DE64FRFDGAEUI")
assert(wineName and wineName:find("Wine Guys", 1, true), tostring(wineName))

local grillDate = env.invoiceDateFromPdfText(grillText, "DE6CAQC5DAEUD")
assert(type(grillDate) == "number" and os.date("%Y%m%d", grillDate) == "20261204",
  tostring(grillDate and os.date("%Y%m%d", grillDate)))

local wineDate = env.invoiceDateFromPdfText(wineText, "DE64FRFDGAEUI")
assert(type(wineDate) == "number" and os.date("%Y%m%d", wineDate) == "20261207",
  tostring(wineDate and os.date("%Y%m%d", wineDate)))

local nums = env.orderedUniqueInvoiceNumbersFromPdfText(
  env.extractInvoicePdfText(multiPdf))
assert(#nums == 2, "expected 2 invoice numbers, got "..tostring(#nums))
assert(nums[1] == "DE60018BLKA7VI")
assert(nums[2] == "DE63QROG5AEUI")

local ranges = env.invoicePageRangesFromPdfText(env.extractInvoicePdfText(multiPdf))
assert(#ranges == 2)
assert(ranges[1].firstPage == 1 and ranges[1].lastPage == 2)
assert(ranges[2].firstPage == 3 and ranges[2].lastPage == 3)

local part1 = env.subsetPdfPages(multiPdf, 1, 2)
local part2 = env.subsetPdfPages(multiPdf, 3, 3)
assert(#part1 == #multiPdf and #part2 == #multiPdf)
local t1 = env.extractInvoicePdfText(part1)
local t2 = env.extractInvoicePdfText(part2)
assert(t1:find("B09WY292B2", 1, true), "first slice ASIN")
assert(not t1:find("B007JQFMZQ", 1, true), "first slice must not contain second ASIN")
assert(t2:find("B007JQFMZQ", 1, true), "second slice ASIN")
assert(not t2:find("B09WY292B2", 1, true), "second slice must not contain first ASIN")

local sliced, _ = env.splitInvoicePdfForDocument(multiPdf, "DE63QROG5AEUI")
local slicedText = env.extractInvoicePdfText(sliced)
assert(slicedText:find("B007JQFMZQ", 1, true))
assert(not slicedText:find("B09WY292B2", 1, true))

-- Single invoice with two line items: do not split; name = first product on PDF.
local twoText = env.extractInvoicePdfText(twoItemsPdf)
local twoNums = env.orderedUniqueInvoiceNumbersFromPdfText(twoText)
assert(#twoNums == 1)
local twoRanges = env.invoicePageRangesFromPdfText(twoText)
assert(#twoRanges == 1)
local firstItem = env.firstProductNameFromInvoicePdfText(twoText, twoNums[1])
assert(firstItem and firstItem:find("Fire TV", 1, true), tostring(firstItem))

-- FetchStatements enriches filename from PDF text and splits business multi-PDF.
local combinedPdf = multiPdf
env.LocalStorage.invoiceDocuments = {
  ["DE60018BLKA7VI"] = {
    identifier = "DE60018BLKA7VI",
    documentId = "DE60018BLKA7VI",
    url = "https://www.amazon.de/b2b/invoices/document/pdf?dl=one",
    orderCode = "303-9767663-2725134",
    accountKind = "business",
    accountNumber = "AO.123456789012",
    invoiceDate = os.time({year=2026, month=10, day=31, hour=12}),
    orderDate = os.time({year=2026, month=10, day=31, hour=12}),
    productName = "WENKO WC-Garnitur",
    label = "Rechnung",
  },
  ["DE63QROG5AEUI"] = {
    identifier = "DE63QROG5AEUI",
    documentId = "DE63QROG5AEUI",
    url = "https://www.amazon.de/b2b/invoices/document/pdf?dl=two",
    orderCode = "303-9767663-2725134",
    accountKind = "business",
    accountNumber = "AO.123456789012",
    invoiceDate = os.time({year=2026, month=10, day=31, hour=12}),
    orderDate = os.time({year=2026, month=10, day=31, hour=12}),
    productName = "WENKO WC-Garnitur",
    label = "Rechnung",
  },
}
env.connectShopRaw = function(method, urlArg)
  assert(method == "GET")
  return combinedPdf, "binary"
end
env.discoverBusinessInvoicesFromPortal = function()
  return true
end
env.discoverInvoicesFromOrderCache = function() end
env.ensureAmazonSubAccountSession = function()
  return nil
end
env.applyAccountAttribute("invoiceAccounts", "all", true)
env.applyAccountAttribute("invoiceFiltersMonths", "0", true)

local fetched = env.FetchStatements(
  {{ accountNumber = "AO.123456789012" }},
  {})
assert(type(fetched) == "table" and #fetched.statements == 2)
local names = {}
for _, st in ipairs(fetched.statements) do
  names[#names + 1] = st.filename
  assert(st.pdf:sub(1, 5) == "%PDF-")
end
table.sort(names)
local joined = table.concat(names, " | ")
assert(joined:find("Vwoqiy", 1, true) or joined:find("Kabelschuhe", 1, true)
    or joined:find("Rundstecker", 1, true),
  "expected first-item name from PDF, got "..joined)
assert(joined:find("WENKO", 1, true) or joined:find("WC-", 1, true)
    or joined:find("Bürste", 1, true) or joined:find("Burste", 1, true),
  "expected second-item name from PDF, got "..joined)
assert(names[1] ~= names[2], "split invoices must not share the same filename")

print("test_invoice_pdf_assign: OK")
