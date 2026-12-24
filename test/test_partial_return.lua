-- Partial return: default nets to Rücksendekosten; keepStorno shows item+refund.
-- Run: test/run.sh test/test_partial_return.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

local bookingDate = os.time({ year = 2026, month = 7, day = 22 })
local now = os.time() + 86400
local NET_TEXT = "Rücksendekosten"

local fixtureHtml = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juli 2026</div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Seac Extreme 50, Tauch- und Speerfischermaske</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 22,49</span></div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Seac Extreme optische Glaeser, Korrekturlinse für Tauchmaske in beide Richtungen</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 50,37</span></div>
    </div>
    <a href="/gp/returns/status/foo">Status der Rücksendung/Erstattung</a>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 149,69</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Summe der Erstattung</span>
    <span class="od-line-item-row-content">EUR 48,38</span>
  </div>
</div>
]]

local function parseHtml()
  env.connectShopWithCheck = function() return mm.HTML(fixtureHtml) end
  local order = {
    orderCode = "303-4257459-5320353",
    orderPositions = {},
    orderSum = 0,
    orderTotal = 0,
    bookingDate = bookingDate,
    detailsDate = 0,
    subAccountKind = "business",
  }
  env.getOrderDetails(order)
  return order
end

local function emitOrder(order)
  local ctx = {
    mixed = true,
    divisor = -100,
    transactions = {},
    accountNumber = "sub:business",
    now = now,
    periodly = false,
    balance = 0,
  }
  env.appendOrderToRefresh(ctx, order, order.orderCode)
  return ctx.transactions
end

local function names(txs)
  local out = {}
  for _, tx in ipairs(txs) do
    table.insert(out, tx.name)
  end
  return table.concat(out, " | ")
end

print("== partial return default: kept items + Rücksendekosten net ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local order = parseHtml()
  assert(#order.orderPositions == 1, "kept item only, got " .. tostring(#order.orderPositions))
  assert(#order.returnedPositions == 1, "returned item stored, got " .. tostring(#(order.returnedPositions or {})))
  assert(order.returnedPositions[1].amount == 5037, "returned gross 50,37")
  assert(env.compactPartialReturnCents(order).netExpenseCents == 199, "net 1,99")
  local txs = emitOrder(order)
  local refunds, netLines, returnedItems = 0, 0, 0
  for _, tx in ipairs(txs) do
    if tx.amount > 0 then
      refunds = refunds + 1
    elseif tx.name == NET_TEXT then
      netLines = netLines + 1
      assert(math.abs(tx.amount - (-1.99)) < 0.001, "Rücksendekosten -1,99, got " .. tostring(tx.amount))
    elseif (tx.name or ""):find("Seac Extreme optische", 1, true) then
      returnedItems = returnedItems + 1
    end
  end
  assert(refunds == 0, "default must not emit refund line, got " .. names(txs))
  assert(returnedItems == 0, "default must not emit returned item, got " .. names(txs))
  assert(netLines == 1, "default must emit Rücksendekosten, got " .. names(txs))
end

print("== keepStorno shows returned item and refund ==")
do
  env.applyAccountAttribute("keepStorno", "true")
  local order = parseHtml()
  local txs = emitOrder(order)
  env.applyAccountAttribute("keepStorno", "false")
  local refunds, returnedItems = 0, 0
  for _, tx in ipairs(txs) do
    if tx.amount > 0 then
      refunds = refunds + 1
      assert((tx.name or ""):find("Seac Extreme optische", 1, true) ~= nil,
        "refund carries the returned item text, got " .. names(txs))
      assert(math.abs(tx.amount - 48.38) < 0.001, "refund +48,38")
    elseif (tx.name or ""):find("Seac Extreme optische", 1, true) then
      returnedItems = returnedItems + 1
      assert(math.abs(tx.amount - (-50.37)) < 0.001, "returned item -50,37")
    elseif tx.name == NET_TEXT then
      error("keepStorno must not emit Rücksendekosten, got " .. names(txs))
    end
  end
  assert(returnedItems == 1, "keepStorno must emit returned item, got " .. names(txs))
  assert(refunds == 1, "keepStorno must emit refund, got " .. names(txs))
end

print("== partial return excess refund emits credit and marks adjustments ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local order = {
    orderCode = "303-excess-0000000",
    bookingDate = bookingDate,
    returnedPositions = {
      { purpose = "Returned item", amount = 1000, qty = 1 },
    },
    refundTransactions = {
      [bookingDate] = {
        [2500] = {},
      },
    },
    subAccountKind = "business",
  }
  local compact = env.compactPartialReturnCents(order)
  assert(compact ~= nil, "expected compact partial return")
  assert(compact.netExpenseCents == 0, "refund exceeds returned gross")
  assert(compact.excessRefundCents == 1500, "excess refund 15 EUR")
  local ctx = {
    mixed = true,
    divisor = -100,
    transactions = {},
    accountNumber = "sub:business",
    now = now,
    periodly = false,
    balance = 0,
  }
  env.emitOrderAdjustments(ctx, order, order.orderCode, true)
  local refunds = 0
  for _, tx in ipairs(ctx.transactions) do
    if tx.amount > 0 then
      refunds = refunds + 1
      assert(tx.name == "Returned item",
        "excess refund carries the returned item text, got " .. names(ctx.transactions))
      assert(math.abs(tx.amount - 15.0) < 0.001, "excess refund capped to +15,00, got " .. tostring(tx.amount))
    end
  end
  assert(refunds == 1, "excess path must emit one refund, got " .. names(ctx.transactions))
  assert(env.isOrderEmittedForAccount(order.refundTransactions[bookingDate][2500], ctx.accountNumber),
    "refund leaf must be marked emitted after excess path")
end

-- Live layout (303-8830997-9895501, checked in browser): the return-status
-- link sits in shipmentConnections outside the item grids, and the returned
-- item's pop link carries returnUnitMappingId. The kept item has a pop link
-- without the mapping (return eligibility only) and must stay a purchase.
local mappingFixtureHtml = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juli 2026</div>
  <div data-component="shipmentsRightGrid">
    <div class="shipmentConnections">
      <a href="/spr/returns/prep?orderId=303-8830997-9895501">Status der Rücksendung/Erstattung</a>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel A behalten</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 26,99</span></div>
    </div>
    <a href="/your-orders/pop/x?itemId=A">Artikel verwalten</a>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel B zurueckgegeben</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 27,19</span></div>
    </div>
    <a href="/your-orders/pop/y?itemId=B&amp;returnUnitMappingId=unit-42">Deinen Artikel anzeigen</a>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 54,18</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Summe der Erstattung</span>
    <span class="od-line-item-row-content">EUR 27,19</span>
  </div>
</div>
]]

local function parseMappingHtml()
  env.connectShopWithCheck = function() return mm.HTML(mappingFixtureHtml) end
  local order = {
    orderCode = "303-8830997-9895501",
    orderPositions = {},
    orderSum = 0,
    orderTotal = 0,
    bookingDate = bookingDate,
    detailsDate = 0,
    subAccountKind = "business",
  }
  env.getOrderDetails(order)
  return order
end

print("== returnUnitMappingId marks returned item, eligibility pop does not ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local order = parseMappingHtml()
  assert(#order.orderPositions == 1, "kept item only, got " .. tostring(#order.orderPositions))
  assert(order.orderPositions[1].amount == 2699, "kept item stays purchase at 26,99")
  assert(#order.returnedPositions == 1, "mapping item stored as returned, got " .. tostring(#(order.returnedPositions or {})))
  assert(order.returnedPositions[1].amount == 2719, "returned item gross 27,19")
  assert(env.compactPartialReturnCents(order).netExpenseCents == 0, "refund fully covers returned item")
  local txs = emitOrder(order)
  assert(#txs == 1, "default emits kept item only, got " .. names(txs))
  assert(math.abs(txs[1].amount - (-26.99)) < 0.001, "kept item -26,99, got " .. names(txs))
end

print("== keepStorno shows mapping-returned item and refund ==")
do
  env.applyAccountAttribute("keepStorno", "true")
  local order = parseMappingHtml()
  local txs = emitOrder(order)
  env.applyAccountAttribute("keepStorno", "false")
  local refunds, returnedItems, keptItems = 0, 0, 0
  for _, tx in ipairs(txs) do
    if tx.amount > 0 then
      refunds = refunds + 1
      assert(math.abs(tx.amount - 27.19) < 0.001, "refund +27,19")
    elseif (tx.name or ""):find("Artikel B", 1, true) then
      returnedItems = returnedItems + 1
      assert(math.abs(tx.amount - (-27.19)) < 0.001, "returned item -27,19")
    elseif (tx.name or ""):find("Artikel A", 1, true) then
      keptItems = keptItems + 1
    end
  end
  assert(keptItems == 1, "keepStorno emits kept item, got " .. names(txs))
  assert(returnedItems == 1, "keepStorno emits returned item, got " .. names(txs))
  assert(refunds == 1, "keepStorno emits refund, got " .. names(txs))
end

-- Business layout without pop links (303-0995274-7159560 in the MoneyMoney
-- log): returned items carry an empty itemReturnEligibility block, kept
-- items the return-window sentence. The fallback reclassifies by subset
-- amount matching against the refund row.
local function eligHtml(kind)
  if kind == "window" then
    return '<div class="a-row"><span class="a-size-small">Zeitraum für Rückgabe endet am 27. Mai 2026</span></div>'
  end
  if kind == "support" then
    return '<div class="a-row"><span>Zeitraum für Produkt-Support endet am 15. April 2027</span></div>'
  end
  return ""
end

local function eligItemHtml(title, priceText, kind)
  return '<div class="a-fixed-left-grid-inner"><div data-component="purchasedItemsRightGrid">'
    .. '<div data-component="itemTitle">' .. title .. '</div>'
    .. '<div data-component="unitPrice"><span class="a-offscreen">EUR ' .. priceText .. '</span></div>'
    .. '<div data-component="itemReturnEligibility">' .. eligHtml(kind) .. '</div>'
    .. '</div></div>'
end

local function eligFixtureHtml(itemsHtml, totalText, refundText)
  local rows = '<div class="od-line-item-row"><span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>'
    .. '<span class="od-line-item-row-content a-text-bold">EUR ' .. totalText .. '</span></div>'
  if refundText ~= nil then
    rows = rows .. '<div class="od-line-item-row"><span class="od-line-item-row-label">Summe der Erstattung</span>'
      .. '<span class="od-line-item-row-content">EUR ' .. refundText .. '</span></div>'
  end
  return '<div id="orderDetails"><div data-component="orderDate">22. Juli 2026</div>'
    .. '<div class="shipmentConnections"><a href="/spr/returns/prep?x=1">Status der Rücksendung/Erstattung</a></div>'
    .. itemsHtml .. rows .. '</div>'
end

local function parseEligHtml(html, orderCode)
  env.connectShopWithCheck = function() return mm.HTML(html) end
  local order = {
    orderCode = orderCode,
    orderPositions = {},
    orderSum = 0,
    orderTotal = 0,
    bookingDate = bookingDate,
    detailsDate = 0,
    subAccountKind = "business",
  }
  env.getOrderDetails(order)
  return order
end

print("== eligibility fallback: business layout without pop links ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = eligFixtureHtml(
    eligItemHtml("Heizluefter behalten", "74,99", "window")
      .. eligItemHtml("Heizluefter zurueck", "49,99", "empty"),
    "124,98", "49,99")
  local order = parseEligHtml(html, "303-elig-0000001")
  assert(#order.returnedPositions == 1, "empty-eligibility item returned, got " .. tostring(#(order.returnedPositions or {})))
  assert(order.returnedPositions[1].amount == 4999, "returned gross 49,99")
  assert(order.orderSum == 7499, "orderSum kept only, got " .. tostring(order.orderSum))
  local txs = emitOrder(order)
  assert(#txs == 1, "default emits kept item only, got " .. names(txs))
  assert(math.abs(txs[1].amount - (-74.99)) < 0.001, "kept -74,99")
end

print("== eligibility fallback resolves duplicate prices ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = eligFixtureHtml(
    eligItemHtml("Linse behalten", "50,37", "window")
      .. eligItemHtml("Maske behalten", "22,49", "window")
      .. eligItemHtml("Linse zurueck", "50,37", "empty"),
    "123,23", "48,38")
  local order = parseEligHtml(html, "303-elig-0000002")
  assert(#order.returnedPositions == 1, "only the empty-eligibility duplicate returned")
  assert(env.compactPartialReturnCents(order).netExpenseCents == 199, "retained 1,99")
  local txs = emitOrder(order)
  local netLines = 0
  for _, tx in ipairs(txs) do
    if tx.name == NET_TEXT then
      netLines = netLines + 1
    end
  end
  assert(netLines == 1, "default emits Ruecksendekosten net line, got " .. names(txs))
end

print("== eligibility fallback: expired windows decide by refund subset ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = eligFixtureHtml(
    eligItemHtml("Beutel behalten", "12,99", "empty")
      .. eligItemHtml("Spachtelmasse zurueck", "7,79", "empty")
      .. eligItemHtml("Deckel behalten", "15,99", "empty"),
    "36,77", "7,79")
  local order = parseEligHtml(html, "028-elig-0000003")
  assert(#order.returnedPositions == 1 and order.returnedPositions[1].amount == 779,
    "unique refund subset returned")
  assert(order.orderSum == 1299 + 1599, "orderSum kept only")
end

print("== eligibility fallback: ambiguous duplicates stay purchases ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = eligFixtureHtml(
    eligItemHtml("Kandidat eins", "20,00", "empty")
      .. eligItemHtml("Kandidat zwei", "20,00", "empty")
      .. eligItemHtml("Behalten", "10,00", "window"),
    "50,00", "20,00")
  local order = parseEligHtml(html, "303-elig-0000004")
  assert(#(order.returnedPositions or {}) == 0, "tie must not reclassify")
  assert(#order.orderPositions == 3, "all stay purchases")
end

print("== eligibility fallback: support window and missing refund row no-op ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = eligFixtureHtml(eligItemHtml("Huellen Artikel", "31,99", "support"), "31,99", "20,23")
  local order = parseEligHtml(html, "306-elig-0000005")
  assert(#(order.returnedPositions or {}) == 0, "support-window item kept (refund without return)")
  local html2 = eligFixtureHtml(eligItemHtml("Offener Artikel", "49,99", "empty"), "49,99", nil)
  local order2 = parseEligHtml(html2, "303-elig-0000006")
  assert(#(order2.returnedPositions or {}) == 0, "no refund row, no reclassification")
end

print("== eligibility fallback: retained tolerance boundary ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local acceptHtml = eligFixtureHtml(
    eligItemHtml("Zurueck zehn", "10,00", "empty") .. eligItemHtml("Behalten fuenf", "5,00", "window"),
    "15,00", "5,10")
  local accepted = parseEligHtml(acceptHtml, "303-elig-0000007")
  assert(#accepted.returnedPositions == 1, "diff 490 within tolerance accepted")
  local rejectHtml = eligFixtureHtml(
    eligItemHtml("Zurueck zehn", "10,00", "empty") .. eligItemHtml("Behalten fuenf", "5,00", "window"),
    "15,00", "5,09")
  local rejected = parseEligHtml(rejectHtml, "303-elig-0000008")
  assert(#(rejected.returnedPositions or {}) == 0, "diff 491 beyond tolerance rejected")
end

print("== eligibility fallback: candidate cap ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local function manyItems(n)
    local parts = {}
    for i = 1, n do
      parts[#parts + 1] = eligItemHtml("Artikel " .. i, string.format("%d,%02d", 1, i), "empty")
    end
    return table.concat(parts)
  end
  local function totalFor(n)
    local cents = 0
    for i = 1, n do
      cents = cents + 100 + i
    end
    return string.format("%d,%02d", math.floor(cents / 100), cents % 100)
  end
  local order16 = parseEligHtml(eligFixtureHtml(manyItems(16), totalFor(16), "1,05"), "303-elig-0000016")
  assert(#order16.returnedPositions == 1, "16 candidates still classify")
  local order17 = parseEligHtml(eligFixtureHtml(manyItems(17), totalFor(17), "1,05"), "303-elig-0000017")
  assert(#(order17.returnedPositions or {}) == 0, "17 candidates exceed cap, no-op")
end

print("== eligibility fallback: business net refund grosses up ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = eligFixtureHtml(eligItemHtml("Bleiakku zurueck", "15,09", "empty"), "12,68", "12,68")
  local order = parseEligHtml(html, "303-7172429-9548350")
  assert(#order.returnedPositions == 1 and order.returnedPositions[1].amount == 1509,
    "net-refund item returned at gross")
  local txs = emitOrder(order)
  assert(#txs == 0, "full reversal emits nothing by default, got " .. names(txs))
  env.applyAccountAttribute("keepStorno", "true")
  local order2 = parseEligHtml(html, "303-7172429-9548350")
  local txs2 = emitOrder(order2)
  env.applyAccountAttribute("keepStorno", "false")
  local refundSum = 0
  for _, tx in ipairs(txs2) do
    if tx.amount > 0 then
      refundSum = refundSum + tx.amount
    end
  end
  assert(math.abs(refundSum - 15.09) < 0.001, "keepStorno refund grossed up to 15,09, got " .. tostring(refundSum))
end

print("== eligibility fallback: extras term beyond retained tolerance ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  -- Discount extras of 8,00 explain most of the gap; without the extras
  -- term the 8,00 difference alone would exceed the 4,90 tolerance.
  local html = eligFixtureHtml(
    eligItemHtml("Artikel mit Rabatt", "20,00", "empty") .. eligItemHtml("Behalten klein", "5,00", "window"),
    "17,00", "12,00")
  local order = parseEligHtml(html, "303-elig-0000009")
  assert(#order.returnedPositions == 1, "extras term bridges the gap")
end

print("== eligibility fallback: quantity contributes to candidate gross ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local item = '<div class="a-fixed-left-grid-inner"><div class="od-item-view-qty">2</div>'
    .. '<div data-component="purchasedItemsRightGrid">'
    .. '<div data-component="itemTitle">Zwei Stueck</div>'
    .. '<div data-component="unitPrice"><span class="a-offscreen">EUR 10,00</span></div>'
    .. '<div data-component="itemReturnEligibility"></div>'
    .. '</div></div>'
  local html = eligFixtureHtml(item .. eligItemHtml("Behalten", "5,00", "window"), "25,00", "20,00")
  local order = parseEligHtml(html, "303-elig-0000010")
  assert(#order.returnedPositions == 1 and order.returnedPositions[1].qty == 2,
    "quantity-2 candidate returned at gross 20,00")
end

-- Shipment-scoped prep link (305-5686988-3710730 in the MoneyMoney log):
-- one shipments container, one item per a-fixed-right-grid-inner shipment;
-- only the returned item's shipmentConnections carries returns/prep.
local function shipmentItemHtml(title, priceText, kind, prep)
  local conn = prep
    and '<a href="/spr/returns/prep?orderId=x">Status der Rücksendung/Erstattung</a>'
    or '<a href="/ps/product-support/order?x=1">Produktsupport erhalten</a>'
  return '<div class="a-box"><div class="a-box-inner"><div class="a-fixed-right-grid">'
    .. '<div class="a-fixed-right-grid-inner">'
    .. '<div class="a-fixed-right-grid-col a-col-left"><div data-component="shipmentsLeftGrid">'
    .. '<div data-component="shipmentStatus"></div>'
    .. '<div data-component="purchasedItems"><div class="a-fixed-left-grid-inner">'
    .. '<div data-component="purchasedItemsRightGrid">'
    .. '<div data-component="itemTitle">' .. title .. '</div>'
    .. '<div data-component="unitPrice"><span class="a-offscreen">EUR ' .. priceText .. '</span></div>'
    .. '<div data-component="itemReturnEligibility">' .. eligHtml(kind) .. '</div>'
    .. '</div></div></div></div></div>'
    .. '<div class="a-fixed-right-grid-col a-col-right"><div data-component="shipmentsRightGrid">'
    .. '<div data-component="shipmentConnections">' .. conn .. '</div></div></div>'
    .. '</div></div></div></div>'
end

local function shipmentsFixtureHtml(shipmentsHtml, extraRowsHtml, totalText, refundText)
  local rows = extraRowsHtml
    .. '<div class="od-line-item-row"><span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>'
    .. '<span class="od-line-item-row-content a-text-bold">EUR ' .. totalText .. '</span></div>'
    .. '<div class="od-line-item-row"><span class="od-line-item-row-label">Summe der Erstattung</span>'
    .. '<span class="od-line-item-row-content">EUR ' .. refundText .. '</span></div>'
  return '<div id="orderDetails"><div data-component="orderDate">7. August 2025</div>'
    .. '<div data-component="shipments"><div class="a-box-group">' .. shipmentsHtml .. '</div></div>'
    .. rows .. '</div>'
end

print("== prep shipment restricts fallback pool (305-5686988) ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = shipmentsFixtureHtml(
    shipmentItemHtml("suptek Monitor Halterung", "22,89", "empty", false)
      .. shipmentItemHtml("Philips 346E2LAE Monitor", "222,94", "empty", false)
      .. shipmentItemHtml("Viewsonic VX3418 Monitor", "309,95", "empty", true),
    '<div class="od-line-item-row"><span class="od-line-item-row-label">Gutschein eingelöst:</span>'
      .. '<span class="od-line-item-row-content">EUR 1,93</span></div>',
    "500,71", "260,46")
  local order = parseEligHtml(html, "305-5686988-3710730")
  assert(#order.returnedPositions == 1 and order.returnedPositions[1].amount == 30995,
    "only the prep-shipment item returned, got " .. tostring(#(order.returnedPositions or {})))
  assert(#order.orderPositions == 2, "suptek and Philips stay purchases")
  assert(order.orderSum == 2289 + 22294, "orderSum kept only")
  local txs = emitOrder(order)
  local keptPurchases, credits, returnedPurchases = 0, 0, 0
  for _, tx in ipairs(txs) do
    if tx.amount > 0 then
      credits = credits + 1
    elseif tx.name == "suptek Monitor Halterung" or tx.name == "Philips 346E2LAE Monitor" then
      keptPurchases = keptPurchases + 1
    elseif tx.name == "Viewsonic VX3418 Monitor" then
      returnedPurchases = returnedPurchases + 1
    end
  end
  assert(keptPurchases == 2, "suptek and Philips booked as purchases, got " .. names(txs))
  assert(returnedPurchases == 0, "Viewsonic not booked as purchase, got " .. names(txs))
  assert(credits == 0, "no excess credit on kept items, got " .. names(txs))
end

print("== prep shipment agrees with eligibility (Rowenta shape) ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local html = shipmentsFixtureHtml(
    shipmentItemHtml("Heizluefter behalten", "74,99", "window", false)
      .. shipmentItemHtml("Heizluefter zurueck", "49,99", "empty", true),
    "", "124,98", "49,99")
  local order = parseEligHtml(html, "303-0995274-7159560")
  assert(#order.returnedPositions == 1 and order.returnedPositions[1].amount == 4999,
    "prep-shipment item returned")
end

print("== prep pool cap applies after restriction ==")
do
  env.applyAccountAttribute("keepStorno", "false")
  local parts = {}
  local cents = 0
  for i = 1, 15 do
    parts[#parts + 1] = shipmentItemHtml("Fremd " .. i, string.format("1,%02d", i), "empty", false)
    cents = cents + 100 + i
  end
  parts[#parts + 1] = shipmentItemHtml("Prep eins", "1,16", "empty", true)
  parts[#parts + 1] = shipmentItemHtml("Prep zwei", "1,17", "empty", true)
  cents = cents + 116 + 117
  local total = string.format("%d,%02d", math.floor(cents / 100), cents % 100)
  local order = parseEligHtml(shipmentsFixtureHtml(table.concat(parts), "", total, "1,17"), "303-elig-1000017")
  assert(#order.returnedPositions == 1 and order.returnedPositions[1].amount == 117,
    "17 empty candidates, prep pool of 2 still classifies")
  local many = {}
  local cents2 = 0
  for i = 1, 17 do
    many[#many + 1] = shipmentItemHtml("Prep Artikel " .. i, string.format("1,%02d", i), "empty", true)
    cents2 = cents2 + 100 + i
  end
  local total2 = string.format("%d,%02d", math.floor(cents2 / 100), cents2 % 100)
  local order2 = parseEligHtml(shipmentsFixtureHtml(table.concat(many), "", total2, "1,05"), "303-elig-1000018")
  assert(#(order2.returnedPositions or {}) == 0, "prep pool above cap stays unclassified")
end

print("test_partial_return OK")
