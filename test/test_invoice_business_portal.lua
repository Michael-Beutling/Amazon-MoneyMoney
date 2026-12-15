-- Business invoices come from /b2b/invoices. A successful portal list must not
-- probe those orders via order-details/popover. Personal orders still use popover.
-- Run: test/run.sh test/test_invoice_business_portal.lua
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

local csrfCases = {
  { "<input type='hidden' name='anti-csrftoken-a2z' value='csrf-single'/>", "csrf-single" },
  { "<input type='hidden' value='csrf-value-first' name='anti-csrftoken-a2z' />", "csrf-value-first" },
  { '<input type="hidden" name="anti-csrftoken-a2z" value="csrf-double"/>', "csrf-double" },
  { '<input type="hidden" value="csrf-double-first" name="anti-csrftoken-a2z"/>', "csrf-double-first" },
  { '<input name="anti-csrftoken-a2z" value=\'csrf-mixed\' />', "csrf-mixed" },
  { "<input name='anti-csrftoken-a2z' value=\"csrf-mixed2\" />", "csrf-mixed2" },
}
for _, case in ipairs(csrfCases) do
  assert(env.extractAmazonAntiCsrfToken(case[1]) == case[2], "csrf extract: "..case[2])
end
assert(env.extractAmazonAntiCsrfToken(
  '<meta name="anti-csrftoken-a2z" content="meta-must-not-win"/>'
    .. "<input name='anti-csrftoken-a2z' value='input-wins'/>") == "input-wins")
assert(env.extractAmazonAntiCsrfToken(
  '<meta name="anti-csrftoken-a2z" content="meta-only"/>') == nil,
  "meta csrf must not be used for portal POSTs")
assert(env.extractBusinessInvoicePortalGroupId(
  'other groupId: "A9WRONGID01"; pageContext: { groupId: "A1PORTALGROUP01" }')
  == "A1PORTALGROUP01")
assert(env.isBusinessInvoiceListJson('  {"transactionSummaries":[]}'))
assert(env.isBusinessInvoiceListJson('<html>') == false)

local now = os.time()
local recentMs = now * 1000
local oldMs = os.time({ year = 2020, month = 1, day = 1, hour = 12 }) * 1000
local portalJson = [[{"totalTransactionsCount":2,"transactionSummaries":[
  {"type":"INVOICE","id":"PORTALNEW","dl":"TOKENNEW","orderId":"303-2222222-2222222","transactionDate":"]]
  .. tostring(recentMs) .. [["},
  {"type":"INVOICE","id":"PORTALOLD","dl":"TOKENOLD","orderId":"303-3333333-3333333","transactionDate":"]]
  .. tostring(oldMs) .. [["}
],"lastEvaluatedKey":null}]]

env.LocalStorage.OrderCache = {
  ["303-2222222-2222222"] = {
    orderCode = "303-2222222-2222222",
    bookingDate = now,
    subAccountKind = "business",
    accountNumber = "AO.3BUSINESSID02",
    orderPositions = { { purpose = "PortalArtikel" } },
  },
  ["303-1111111-1111111"] = {
    orderCode = "303-1111111-1111111",
    bookingDate = now,
    subAccountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    orderPositions = { { purpose = "Kabel" } },
  },
}

local postedErrorPage = false
env.connectShopRaw = function(method, urlArg)
  local u = tostring(urlArg)
  if u:find("/b2b/invoices/transactions/", 1, true) then
    postedErrorPage = true
    error("error page must not be followed by the invoice list")
  end
  if u:find("/b2b/invoices", 1, true) and not u:find("document/pdf", 1, true) then
    return '<html><title dir="ltr">Error Page</title>'
      .. '<input name="anti-csrftoken-a2z" value="csrf-token"/></html>', "utf-8"
  end
  return "<html></html>", "utf-8"
end
assert(env.discoverBusinessInvoicesFromPortal(now) == false, "error page must skip the portal")
assert(postedErrorPage == false, "error page must not POST the invoice list")

local requested = {}
local listHeadersSeen = nil
env.connectShopRaw = function(method, urlArg, body, contentType, headers)
  local u = tostring(urlArg)
  table.insert(requested, method .. " " .. u)
  if u:find("/b2b/invoices/transactions/", 1, true) then
    if not u:find("/transactions/A1PORTALGROUP01", 1, true) then
      error("portal list must use the group id from the invoice page")
    end
    listHeadersSeen = headers
    assert(contentType == "application/json", "portal list Content-Type")
    assert(type(headers) == "table", "portal list headers required")
    assert(headers["anti-csrftoken-a2z"] == "csrf-token", "portal list must send input csrf")
    assert(headers["Content-Type"] == "application/json", "portal list header Content-Type")
    assert(headers["Accept"] == "application/json")
    assert(type(headers["Referer"]) == "string" and headers["Referer"]:find("groupId=A1PORTALGROUP01", 1, true),
      "portal list Referer must use portal group id")
    return portalJson, "utf-8"
  end
  if u:find("/b2b/invoices", 1, true) and not u:find("document/pdf", 1, true) then
    if u:find("groupId=A3BUSINESSID02", 1, true) then
      return '<html><title dir="ltr">Error Page</title>'
        .. '<input name="anti-csrftoken-a2z" value="csrf-token"/></html>', "utf-8"
    end
    -- MoneyMoney HTML uses single-quoted attributes; meta token must be ignored.
    return '<html><title>Manage Your Invoice Page</title>'
      .. '<meta name="anti-csrftoken-a2z" content="meta-forbidden"/>'
      .. '<script>return { "pageContext": { groupId: "A1PORTALGROUP01" } }</script>'
      .. "<input type='hidden' name='anti-csrftoken-a2z' value='csrf-token'/></html>", "utf-8"
  end
  if u:find("document/pdf", 1, true) or u:find("documents/download", 1, true) then
    return "%PDF-1.7\nok", "binary"
  end
  if u:find("invoice/popover", 1, true) and u:find("303-2222222-2222222", 1, true) then
    error("business order must not use invoice popover when portal succeeded")
  end
  if u:find("order-details", 1, true) and u:find("303-2222222-2222222", 1, true) then
    error("business order must not load order details when portal succeeded")
  end
  if u:find("order-details", 1, true) and u:find("303-1111111-1111111", 1, true) then
    return [[<html><body><div id="orderDetails"><span>Bestellung</span></div></body></html>]], "utf-8"
  end
  if u:find("invoice/popover", 1, true) and u:find("303-1111111-1111111", 1, true) then
    return [[<ul><li><a href="/documents/download/PERSONAL1/invoice.pdf">Rechnung</a></li></ul>]], "utf-8"
  end
  return "<html></html>", "utf-8"
end

local rawOnly = env.extractInvoiceCandidatesFromRaw(
  '<a href="/documents/download/RAW1/invoice.pdf">Rechnung</a>',
  {
    orderCode = "303-1111111-1111111",
    orderDate = now,
    accountKind = "personal",
    accountNumber = "AO.3PERSONALID01",
    productName = "Kabel",
  })
assert(#rawOnly == 1, "raw popover markup must yield the invoice pdf")
assert(rawOnly[1].identifier == "RAW1")

local businessAcc = {
  accountNumber = "AO.3BUSINESSID02",
  attributes = { invoiceAccounts = "all", invoiceFiltersMonths = "1" },
}
local personalAcc = {
  accountNumber = "AO.3PERSONALID01",
  attributes = { invoiceAccounts = "all", invoiceFiltersMonths = "1" },
}
local fetched = env.FetchStatements({ personalAcc, businessAcc }, {})
assert(type(fetched) == "table", "FetchStatements must return statements")
local ids = {}
for _, st in ipairs(fetched.statements) do
  ids[st.identifier] = st
  assert(st.pdf:sub(1, 5) == "%PDF-")
end
assert(ids.PORTALNEW ~= nil, "recent portal invoice downloaded")
assert(ids.PORTALNEW.filename:find("PortalArtikel", 1, true), "portal filename uses order product")
assert(ids.PORTALOLD == nil, "invoice outside invoiceFiltersMonths dropped")
assert(ids.PERSONAL1 ~= nil, "personal popover invoice downloaded")

local sawBusinessProbe = false
for _, u in ipairs(requested) do
  if u:find("303-2222222-2222222", 1, true)
      and (u:find("order-details", 1, true) or u:find("invoice/popover", 1, true)) then
    sawBusinessProbe = true
  end
end
assert(sawBusinessProbe == false)
assert(listHeadersSeen ~= nil, "portal list must be requested")

print("test_invoice_business_portal: OK")
