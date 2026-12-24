package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua", {OrderCache={}, invoiceDocuments={}})
env.applyAccountAttribute("invoiceAccounts", "all", true)
env.applyAccountAttribute("invoiceFiltersMonths", "2", true)
local calls = {}
env.connectShopRaw = function(method, url)
  table.insert(calls, tostring(url))
  if tostring(url):find("invoice/popover", 1, true) then
    return assert(io.open("test/fixtures/amazon_invoice_popover_single.html","rb")):read("*all"), "utf-8"
  end
  return "%PDF-1.4\nx", "binary"
end
-- Seed cache with valid booking date (list date parse may miss fixture layout).
env.LocalStorage.OrderCache["302-6344665-1160369"] = {
  orderCode="302-6344665-1160369",
  bookingDate=os.time({year=2026,month=11,day=30,hour=12}),
  subAccountKind="personal",
  orderPositions={{purpose="Gepp Feinkost",amount=1,qty=1}},
}
local html = assert(io.open("test/fixtures/amazon_invoice_list_card.html","rb")):read("*all")
env.discoverInvoicesFromOrderListHtml(mm.HTML(html), "personal", nil)
local n=0; for _ in pairs(env.LocalStorage.invoiceDocuments or {}) do n=n+1 end
print("docs", n, "calls", #calls)
assert(n >= 1)
assert(#calls >= 1)
print("test_invoice_discovery_list: OK")
