package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {OrderCache={}, invoiceDocuments={}})
env.applyAccountAttribute("invoiceAccounts", "all", true)
env.applyAccountAttribute("invoiceFiltersMonths", "2", true)
local calls = {}
env.connectShopRaw = function(method, url)
  table.insert(calls, tostring(url))
  if tostring(url):find("invoice/popover", 1, true) then
    return assert(io.open("test/fixtures/amazon_invoice_popover_business.html","rb")):read("*all"), "utf-8"
  end
  return "%PDF-1.4\nx", "binary"
end
local attr = [[{&quot;url&quot;:&quot;/your-orders/invoice/popover?orderId=303-7172429-9548350&amp;relatedRequestId=ABC&amp;ref=ab_ppx_yo_dt_b_fed_invoice_ajax&quot;}]]
local html = mm.HTML('<html><body><div id="orderDetails">'
  .. '<span data-a-popover="' .. attr .. '"><a href="javascript:void(0)">Rechnung</a></span>'
  .. '</div></body></html>')
local order = {
  orderCode="303-7172429-9548350",
  bookingDate=os.time({year=2026,month=12,day=1,hour=12}),
  subAccountKind="business",
  orderPositions={{purpose="Business Item",amount=1,qty=1}},
}
env.discoverInvoicesFromOrderDetails(order, html)
local n=0; for _ in pairs(env.LocalStorage.invoiceDocuments or {}) do n=n+1 end
assert(n >= 1, "details discovery")
assert(#calls >= 1)
assert(calls[1]:find("relatedRequestId=ABC", 1, true) or calls[1]:find("303-7172429-9548350", 1, true))
print("test_invoice_details_discovery: OK")
