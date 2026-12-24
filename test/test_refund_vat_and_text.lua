-- Refund VAT gross-up (business net "Summe der Erstattung") and refund text = product title.
-- Full return 303-7172429-9548350: purchase -15,09 gross, refund row 12,68 net -> credit +15,09 with item title.
-- Run: test/run.sh test/test_refund_vat_and_text.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")
env.secUsername = "test@example.com"

local function itemBlock(title, price, returned, qtyText)
  local block = '<div class="a-fixed-left-grid-inner">'
    .. '<div data-component="purchasedItemsRightGrid">'
    .. '<div data-component="itemTitle">' .. title .. '</div>'
    .. '<div data-component="unitPrice"><span class="a-offscreen">EUR ' .. price .. '</span></div>'
    .. (qtyText and '<div data-component="quantity">' .. qtyText .. '</div>' or '')
    .. '</div>'
  if returned then
    block = block .. '<a href="/gp/returns/status/foo">Status der Rücksendung/Erstattung</a>'
  end
  return block .. '</div>'
end

local function summaryRow(label, amount)
  return '<div class="od-line-item-row">'
    .. '<span class="od-line-item-row-label">' .. label .. '</span>'
    .. '<span class="od-line-item-row-content">EUR ' .. amount .. '</span></div>'
end

local function parseOrder(code, itemsHtml, rowsHtml)
  local html = '<div id="orderDetails">'
    .. '<div data-component="orderDate">30. November 2026</div>'
    .. itemsHtml .. rowsHtml .. '</div>'
  env.connectShopWithCheck = function() return mm.HTML(html) end
  local order = {
    orderCode = code,
    orderPositions = {}, orderSum = 0, orderTotal = 0,
    bookingDate = 0, detailsDate = 0, subAccountKind = "business",
  }
  assert(env.getOrderDetails(order) == true, "order details must parse for " .. code)
  return order
end

local function emitOrder(order)
  local ctx = {
    divisor = -100, transactions = {},
    accountNumber = "test@example.com", now = os.time() + 86400,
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

local function findTx(txs, name, positive)
  for _, tx in ipairs(txs) do
    if tx.name == name and (positive == nil or (tx.amount > 0) == positive) then
      return tx
    end
  end
  return nil
end

local function setKeepStorno(on)
  env.applyAccountAttribute("keepStorno", on and "true" or "false")
end

local EMOS_TITLE = "Emos Bleiakku 12V 7,2Ah"
local function emosHtml()
  return itemBlock(EMOS_TITLE, "15,09", true),
    summaryRow("Zwischensumme:", "12,68")
    .. summaryRow("Summe ohne MwSt.:", "12,68")
    .. summaryRow("Anzurechnende MwSt.:", "2,41")
    .. summaryRow("Summe:", "15,09")
    .. summaryRow("Summe der Erstattung", "12,68")
    .. summaryRow("Gesamtsumme:", "0,00")
end

print("== business full return: net refund row grossed up to purchase amount ==")
do
  setKeepStorno(false)
  local items, rows = emosHtml()
  local order = parseOrder("303-7172429-9548350", items, rows)
  assert(env.adjustmentCreditCents(order) == 1509,
    "net 12,68 at 19 % must book as gross 15,09, got " .. tostring(env.adjustmentCreditCents(order)))
  local txs = emitOrder(order)
  assert(#txs == 0, "full return default must emit nothing, got " .. names(txs))
end

print("== business full return keepStorno: refund shows purchase text and gross amount ==")
do
  local items, rows = emosHtml()
  local order = parseOrder("303-7172429-9548350", items, rows)
  setKeepStorno(true)
  local txs = emitOrder(order)
  setKeepStorno(false)
  local purchase = findTx(txs, EMOS_TITLE, false)
  local refund = findTx(txs, EMOS_TITLE, true)
  assert(purchase ~= nil and math.abs(purchase.amount + 15.09) < 0.001,
    "purchase -15,09 with product text, got " .. names(txs))
  assert(refund ~= nil and math.abs(refund.amount - 15.09) < 0.001,
    "refund +15,09 with same product text, got " .. names(txs))
end

print("== business partial return: net refund row matches returned gross ==")
do
  setKeepStorno(false)
  local order = parseOrder("303-partial-net",
    itemBlock("Amazon Basics Toslink Kabel", "4,59", false)
      .. itemBlock("Digitus HDMI Kabel", "2,88", true),
    summaryRow("Summe der Erstattung", "2,42")
      .. summaryRow("Gesamtsumme:", "7,47"))
  assert(env.adjustmentCreditCents(order) == 288,
    "net 2,42 at 19 % must book as gross 2,88, got " .. tostring(env.adjustmentCreditCents(order)))
  local txs = emitOrder(order)
  assert(#txs == 1, "only kept item, no phantom Ruecksendekosten, got " .. names(txs))
  assert(txs[1].name == "Amazon Basics Toslink Kabel" and math.abs(txs[1].amount + 4.59) < 0.001,
    "kept item -4,59, got " .. names(txs))
end

print("== gross refund row stays unchanged (Rowenta) ==")
do
  local order = parseOrder("303-gross-full",
    itemBlock("Rowenta Heizluefter", "49,99", true),
    summaryRow("Summe der Erstattung", "49,99")
      .. summaryRow("Gesamtsumme:", "0,00"))
  assert(env.adjustmentCreditCents(order) == 4999,
    "already gross refund must not be grossed up, got " .. tostring(env.adjustmentCreditCents(order)))
  setKeepStorno(true)
  local txs = emitOrder(order)
  setKeepStorno(false)
  local refund = findTx(txs, "Rowenta Heizluefter", true)
  assert(refund ~= nil and math.abs(refund.amount - 49.99) < 0.001,
    "refund +49,99 with product text, got " .. names(txs))
end

print("== gross refund with retained shipping stays unchanged (Seac) ==")
do
  setKeepStorno(false)
  local order = parseOrder("303-retained",
    itemBlock("Seac Maske", "22,49", false)
      .. itemBlock("Seac Glaeser", "50,37", true),
    summaryRow("Summe der Erstattung", "48,38")
      .. summaryRow("Gesamtsumme:", "72,86"))
  assert(env.adjustmentCreditCents(order) == 4838,
    "gross refund minus retained shipping stays 48,38, got " .. tostring(env.adjustmentCreditCents(order)))
  local txs = emitOrder(order)
  local net = findTx(txs, "Rücksendekosten", false)
  assert(net ~= nil and math.abs(net.amount + 1.99) < 0.001,
    "retained shipping 1,99, got " .. names(txs))
end

print("== reduced 7 percent VAT: net refund row grossed up ==")
do
  local order = parseOrder("303-reduced",
    itemBlock("Buch Artikel", "10,70", true),
    summaryRow("Summe der Erstattung", "10,00")
      .. summaryRow("Gesamtsumme:", "0,00"))
  assert(env.adjustmentCreditCents(order) == 1070,
    "net 10,00 at 7 % must book as gross 10,70, got " .. tostring(env.adjustmentCreditCents(order)))
end

print("== unclassified single item: gross-up via billed sum, refund text from the one position ==")
do
  local order = parseOrder("303-unclassified",
    itemBlock(EMOS_TITLE, "15,09", false),
    summaryRow("Summe ohne MwSt.:", "12,68")
      .. summaryRow("Anzurechnende MwSt.:", "2,41")
      .. summaryRow("Summe der Erstattung", "12,68")
      .. summaryRow("Gesamtsumme:", "0,00"))
  assert(env.adjustmentCreditCents(order) == 1509,
    "single position gross 15,09 proves net refund, got " .. tostring(env.adjustmentCreditCents(order)))
  setKeepStorno(true)
  local txs = emitOrder(order)
  setKeepStorno(false)
  local refund = findTx(txs, EMOS_TITLE, true)
  assert(refund ~= nil and math.abs(refund.amount - 15.09) < 0.001,
    "refund +15,09 with the single item text, got " .. names(txs))
end

print("== two returned items: refund text joins both product titles ==")
do
  local order = parseOrder("303-two-returned",
    itemBlock("Artikel A", "10,00", true)
      .. itemBlock("Artikel B", "20,00", true),
    summaryRow("Summe der Erstattung", "30,00")
      .. summaryRow("Gesamtsumme:", "0,00"))
  setKeepStorno(true)
  local txs = emitOrder(order)
  setKeepStorno(false)
  local refund = findTx(txs, "Artikel A, Artikel B", true)
  assert(refund ~= nil and math.abs(refund.amount - 30.00) < 0.001,
    "refund joins returned titles, got " .. names(txs))
end

print("== already booked net refund leaf blocks gross re-registration ==")
do
  local items, rows = emosHtml()
  local probe = parseOrder("303-7172429-9548350", items, rows)
  local dateKey
  for date in pairs(probe.refundTransactions or {}) do dateKey = date end
  assert(dateKey ~= nil, "probe parse must register a refund leaf")

  local booked = parseOrder("303-7172429-9548350", items, rows)
  booked.refundTransactions = {
    [dateKey] = { [1268] = { emittedAccounts = { ["test@example.com"] = true } } },
  }
  local items2, rows2 = emosHtml()
  env.connectShopWithCheck = function()
    return mm.HTML('<div id="orderDetails">'
      .. '<div data-component="orderDate">30. November 2026</div>'
      .. items2 .. rows2 .. '</div>')
  end
  assert(env.getOrderDetails(booked) == true, "re-parse must succeed")
  assert(booked.refundTransactions[dateKey][1268] ~= nil, "booked net leaf stays")
  assert(booked.refundTransactions[dateKey][1509] == nil,
    "gross leaf must not duplicate an already booked net refund")
end

print("== unbooked net predecessor leaf is replaced by the gross amount ==")
do
  local items, rows = emosHtml()
  local probe = parseOrder("303-7172429-9548350", items, rows)
  local dateKey
  for date in pairs(probe.refundTransactions or {}) do dateKey = date end
  assert(dateKey ~= nil, "probe parse must register a refund leaf")

  local pending = parseOrder("303-7172429-9548350", items, rows)
  pending.refundTransactions = { [dateKey] = { [1268] = {} } }
  local items2, rows2 = emosHtml()
  env.connectShopWithCheck = function()
    return mm.HTML('<div id="orderDetails">'
      .. '<div data-component="orderDate">30. November 2026</div>'
      .. items2 .. rows2 .. '</div>')
  end
  assert(env.getOrderDetails(pending) == true, "re-parse must succeed")
  assert(pending.refundTransactions[dateKey][1268] == nil, "stale net leaf replaced")
  assert(pending.refundTransactions[dateKey][1509] ~= nil, "gross leaf registered")
end

print("== gross partial refund equal to returned gross stays unchanged ==")
do
  local order = parseOrder("303-gross-partial",
    itemBlock("Behaltener Artikel", "1,90", false)
      .. itemBlock("Zurueckgegebener Artikel", "10,00", true),
    summaryRow("Summe der Erstattung", "10,00")
      .. summaryRow("Gesamtsumme:", "1,90"))
  assert(env.adjustmentCreditCents(order) == 1000,
    "gross refund 10,00 for returned goods 10,00 stays 10,00, got "
      .. tostring(env.adjustmentCreditCents(order)))
end

print("== refund equal to returned gross is not grossed up to a coincidental billed total ==")
do
  local order = parseOrder("303-gross-billed-coincidence",
    itemBlock("Kleinkram", "0,70", false)
      .. itemBlock("Buch Artikel", "10,00", true),
    summaryRow("Summe der Erstattung", "10,00")
      .. summaryRow("Gesamtsumme:", "10,70"))
  assert(env.adjustmentCreditCents(order) == 1000,
    "10,00 at 7 % would match the 10,70 billed total by coincidence; refund stays 10,00, got "
      .. tostring(env.adjustmentCreditCents(order)))
end

print("== refund leaf stores the booking text at registration (SSOT) ==")
do
  local items, rows = emosHtml()
  local order = parseOrder("303-7172429-9548350", items, rows)
  local leaf
  for _, byAmount in pairs(order.refundTransactions or {}) do
    for _, candidate in pairs(byAmount) do leaf = candidate end
  end
  assert(leaf ~= nil and leaf.bookingText == EMOS_TITLE,
    "refund leaf must carry the returned item title, got " .. tostring(leaf and leaf.bookingText))
end

print("== stored refund text wins over later position title changes ==")
do
  local items, rows = emosHtml()
  local order = parseOrder("303-7172429-9548350", items, rows)
  order.returnedPositions[1].purpose = "Changed title"
  setKeepStorno(true)
  local txs = emitOrder(order)
  setKeepStorno(false)
  local refund = findTx(txs, EMOS_TITLE, true)
  assert(refund ~= nil and math.abs(refund.amount - 15.09) < 0.001,
    "refund keeps the booking text stored at registration, got " .. names(txs))
end

print("== unclassified multi-item: refund text attributed by line amount within the order ==")
do
  local order = parseOrder("028-4814939-7918761",
    itemBlock("Hausfelder Teller Set", "14,99", false)
      .. itemBlock("Kopierpapier A4", "9,00", false)
      .. itemBlock("Trockensack", "15,99", false),
    summaryRow("Summe der Erstattung", "14,99")
      .. summaryRow("Gesamtsumme:", "39,98"))
  local leaf
  for _, byAmount in pairs(order.refundTransactions or {}) do
    for _, candidate in pairs(byAmount) do leaf = candidate end
  end
  assert(leaf ~= nil and leaf.bookingText == "Hausfelder Teller Set",
    "refund of 14,99 must attribute to the 14,99 position of the same order, got "
      .. tostring(leaf and leaf.bookingText))
  leaf.bookingText = nil
  setKeepStorno(true)
  local txs = emitOrder(order)
  setKeepStorno(false)
  local refund = findTx(txs, "Hausfelder Teller Set", true)
  assert(refund ~= nil and math.abs(refund.amount - 14.99) < 0.001,
    "legacy leaf without stored text derives the amount-matched title at emit, got " .. names(txs))
end

print("== unclassified multi-item: refund of one unit of a qty-2 position ==")
do
  local order = parseOrder("028-unit-tier",
    itemBlock("LED Streifen", "7,50", false, "2")
      .. itemBlock("Klebeband", "9,00", false),
    summaryRow("Summe der Erstattung", "7,50")
      .. summaryRow("Gesamtsumme:", "24,00"))
  local leaf
  for _, byAmount in pairs(order.refundTransactions or {}) do
    for _, candidate in pairs(byAmount) do leaf = candidate end
  end
  assert(leaf ~= nil and leaf.bookingText == "LED Streifen",
    "refund of one 7,50 unit must attribute to the LED Streifen position, got "
      .. tostring(leaf and leaf.bookingText))
end

print("== unclassified multi-item: two positions with the refund amount join their titles ==")
do
  local order = parseOrder("028-ambiguous-amount",
    itemBlock("Becher Rot", "14,99", false)
      .. itemBlock("Becher Blau", "14,99", false)
      .. itemBlock("Teller", "9,00", false),
    summaryRow("Summe der Erstattung", "14,99")
      .. summaryRow("Gesamtsumme:", "38,98"))
  local leaf
  for _, byAmount in pairs(order.refundTransactions or {}) do
    for _, candidate in pairs(byAmount) do leaf = candidate end
  end
  assert(leaf ~= nil and leaf.bookingText == "Becher Rot, Becher Blau",
    "both amount-matched positions join, got " .. tostring(leaf and leaf.bookingText))
end

print("== unclassified multi-item: refund amount matches no position keeps the order-code text ==")
do
  local order = parseOrder("028-no-amount-match",
    itemBlock("Hausfelder Teller Set", "14,99", false)
      .. itemBlock("Kopierpapier A4", "9,00", false),
    summaryRow("Summe der Erstattung", "12,00")
      .. summaryRow("Gesamtsumme:", "23,99"))
  setKeepStorno(true)
  local txs = emitOrder(order)
  setKeepStorno(false)
  local refund = findTx(txs, "Erstattung für Bestellung 028-no-amount-match", true)
  assert(refund ~= nil and math.abs(refund.amount - 12.00) < 0.001,
    "unattributable refund keeps the order-code text, got " .. names(txs))
end

print("== digital order: Gesamterstattungsbetrag row books the full refund (D01-3152448-3202205) ==")
do
  setKeepStorno(false)
  local order = parseOrder("D01-3152448-3202205",
    '<h4>Rücksendung abgeschlossen</h4>'
      .. itemBlock("Dune: Part Two (Bonus X-Ray Version)", "17,99", false),
    summaryRow("Artikel-Zwischensumme:", "15,12")
      .. summaryRow("Gesamtbetrag vor Steuern:", "15,12")
      .. summaryRow("MwSt:", "2,87")
      .. summaryRow("Gesamtbetrag für diese Bestellung:", "17,99")
      .. summaryRow("Gesamterstattungsbetrag:", "17,99"))
  assert(order.orderTotal == 1799,
    "digital gross total row must anchor orderTotal, got " .. tostring(order.orderTotal))
  assert(order.explicitRefundRow == true,
    "digital Gesamterstattungsbetrag row must count as explicit refund")
  local txs = emitOrder(order)
  assert(#txs == 0,
    "normal mode drops the zero-net full digital return pair, got " .. names(txs))
  setKeepStorno(true)
  local keptOrder = parseOrder("D01-3152448-3202205-kept",
    '<h4>Rücksendung abgeschlossen</h4>'
      .. itemBlock("Dune: Part Two (Bonus X-Ray Version)", "17,99", false),
    summaryRow("Artikel-Zwischensumme:", "15,12")
      .. summaryRow("Gesamtbetrag vor Steuern:", "15,12")
      .. summaryRow("MwSt:", "2,87")
      .. summaryRow("Gesamtbetrag für diese Bestellung:", "17,99")
      .. summaryRow("Gesamterstattungsbetrag:", "17,99"))
  local kept = emitOrder(keptOrder)
  setKeepStorno(false)
  local purchase = findTx(kept, "Dune: Part Two (Bonus X-Ray Version)", false)
  local refund = findTx(kept, "Dune: Part Two (Bonus X-Ray Version)", true)
  assert(purchase ~= nil and math.abs(purchase.amount + 17.99) < 0.001,
    "keepStorno shows the digital purchase gross, got " .. names(kept))
  assert(refund ~= nil and math.abs(refund.amount - 17.99) < 0.001,
    "keepStorno shows the digital refund gross with item title, got " .. names(kept))
end

print("test_refund_vat_and_text OK")
