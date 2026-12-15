-- Digital invoices: loadable D01 get popover/PDF; unloadable D01 must not hit
-- /invoice/popover (Amazon HTTP 400 aborts MoneyMoney).
-- Run: test/run.sh test/test_invoice_digital_order_skip.lua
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

assert(env.isDigitalInvoiceOrderCode("D01-0065520-4776649") == true)
assert(env.isDigitalInvoiceOrderCode("303-6798671-8417162") == false)
assert(env.isInvoicePopoverOrderCode("D01-0065520-4776649") == true)
assert(env.buildInvoicePopoverUrl("D01-0065520-4776649") ~= nil)

env.LocalStorage.OrderCache = {
  ["D01-4858133-5253416"] = {
    orderCode = "D01-4858133-5253416",
    bookingDate = os.time({year=2026, month=11, day=10, hour=12}),
    subAccountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    orderPositions = { { purpose = "Kindle" } },
  },
  ["D01-0065520-4776649"] = {
    orderCode = "D01-0065520-4776649",
    bookingDate = os.time({year=2025, month=11, day=21, hour=12}),
    subAccountKind = "business",
    accountNumber = "AO.3BUSINESSID02",
    orderPositions = { { purpose = "WISO Steuer 2026" } },
  },
  ["303-6798671-8417162"] = {
    orderCode = "303-6798671-8417162",
    bookingDate = os.time({year=2026, month=11, day=11, hour=12}),
    subAccountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    orderPositions = { { purpose = "Kabel" } },
  },
}

local requested = {}
env.connectShopRaw = function(method, urlArg)
  local u = tostring(urlArg)
  table.insert(requested, u)
  if u:find("order-details", 1, true) and u:find("D01-4858133-5253416", 1, true) then
    return [[<html><body><div class="a-box a-alert a-alert-error" id="errorbanner">
      <h4 class="a-alert-heading">Wir können deine Bestelldetails nicht laden</h4>
      </div></body></html>]], "utf-8"
  end
  if u:find("order-details", 1, true) and u:find("D01-0065520-4776649", 1, true) then
    return [[<html><body><div id="orderDetails">
      <span>Bestellung D01-0065520-4776649</span>
      </div></body></html>]], "utf-8"
  end
  if u:find("order-details", 1, true) and u:find("303-6798671-8417162", 1, true) then
    return [[<html><body><div id="orderDetails">
      <span>Bestellung 303-6798671-8417162</span>
      </div></body></html>]], "utf-8"
  end
  if u:find("invoice/popover", 1, true) and u:find("D01-4858133-5253416", 1, true) then
    error("unloadable digital must not request invoice popover")
  end
  if u:find("invoice/popover", 1, true) then
    local id = "aaa"
    if u:find("D01-0065520", 1, true) then
      id = "b71f6cfd-ae96-47d5-9c48-ab2660632a65"
    end
    return [[<ul class="invoice-list"><li>
      <a href="/documents/download/]] .. id .. [[/invoice.pdf">Rechnung</a>
      </li></ul>]], "utf-8"
  end
  return "%PDF-1.7\nok", "binary"
end

env.discoverInvoicesFromOrderCache(os.time())

local sawBadPopover, sawGoodPopover, sawRetail = false, false, false
for _, u in ipairs(requested) do
  if u:find("invoice/popover", 1, true) and u:find("D01-4858133", 1, true) then
    sawBadPopover = true
  end
  if u:find("invoice/popover", 1, true) and u:find("D01-0065520", 1, true) then
    sawGoodPopover = true
  end
  if u:find("invoice/popover", 1, true) and u:find("303-6798671", 1, true) then
    sawRetail = true
  end
end
assert(sawBadPopover == false, "unloadable D01 must not hit popover")
assert(sawGoodPopover == true, "loadable D01 must fetch popover")
assert(sawRetail == true, "retail still probed")

local docs = env.LocalStorage.invoiceDocuments or {}
local foundDigital = false
for _, meta in pairs(docs) do
  if type(meta) == "table" and meta.orderCode == "D01-0065520-4776649" then
    foundDigital = true
    assert(meta.url:find("invoice.pdf", 1, true))
  end
end
assert(foundDigital, "digital invoice meta stored")

print("test_invoice_digital_order_skip: OK")
