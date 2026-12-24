-- Regressions for GitHub issues #36 (per-item unbilled cancellation excluded),
-- #5 (multi-row shipping VAT gross-up; discount kept beside an explicit refund;
-- compact partial return nets against the order total), and a #34 audit case
-- (monthly collective offsets a later-period refund).
-- Run: test/run.sh test/test_cancelled_item_and_summary_grossup.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

local bookingDate = os.time({ year = 2026, month = 7, day = 22 })
local now = os.time() + 86400

local function parseHtml(html, orderCode)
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

local function emitOrder(order)
  local ctx = {
    divisor = -100,
    transactions = {},
    accountNumber = "sub:business",
    now = now,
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

local function sumAmounts(txs)
  local total = 0
  for _, tx in ipairs(txs) do
    total = total + tx.amount
  end
  return total
end

local function findByName(txs, name)
  for _, tx in ipairs(txs) do
    if tx.name == name then
      return tx
    end
  end
  return nil
end

local function setKeepStorno(on)
  env.applyAccountAttribute("keepStorno", on and "true" or "false")
end

setKeepStorno(false)

------------------------------------------------------------------ #36 PARTIAL
print("== #36 partial unbilled-cancelled item is excluded, billed items stay ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juli 2026</div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel A</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 10,00</span></div>
    </div>
    <div data-component="shipmentStatus"><h4 class="od-status-message"><span>Zugestellt</span></h4></div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel B</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 5,00</span></div>
    </div>
    <div data-component="shipmentStatus">
      <h4 class="od-status-message"><span>Storniert</span></h4>
      <div class="od-status-message">Dieser Artikel wurde storniert. Er wurde dir nicht in Rechnung gestellt.</div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel C</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 7,00</span></div>
    </div>
    <div data-component="shipmentStatus"><h4 class="od-status-message"><span>Zugestellt</span></h4></div>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Versandkosten:</span>
    <span class="od-line-item-row-content">EUR 4,99</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 21,99</span>
  </div>
</div>
]]
  local order = parseHtml(html, "303-partial-cancel-1")
  assert(order.unbilledCancel ~= true,
    "partial cancel must not flag the whole order unbilled")
  assert(#order.orderPositions == 2,
    "only billed items are purchase positions, got " .. tostring(#order.orderPositions))
  assert(order.orderSum == 1700, "orderSum nets billed items only, got " .. tostring(order.orderSum))
  assert(order.orderTotal == 2199, "orderTotal stays the billed total, got " .. tostring(order.orderTotal))
  assert(type(order.cancelledPositions) == "table" and #order.cancelledPositions == 1,
    "cancelled item recorded separately")
  assert(order.cancelledPositions[1].amount == 500, "cancelled item amount 5,00")

  local txs = emitOrder(order)
  assert(math.abs(sumAmounts(txs) - (-21.99)) < 0.001,
    "default emit nets to billed total -21,99, got " .. names(txs))
  assert(findByName(txs, "Artikel B") == nil, "cancelled item not emitted by default")
  assert(findByName(txs, "Versandkosten") ~= nil, "billed shipping stays booked")

  setKeepStorno(true)
  order.emittedAccounts = nil
  local kept = emitOrder(order)
  setKeepStorno(false)
  assert(findByName(kept, "Artikel B") ~= nil, "keepStorno shows the cancelled item")
  assert(findByName(kept, "Versandkosten") ~= nil,
    "keepStorno keeps genuinely billed shipping, got " .. names(kept))
  assert(math.abs(sumAmounts(kept) - (-21.99)) < 0.001,
    "keepStorno cancelled item is offset by Storno line, got " .. names(kept))
end

------------------------------------------------------------------ #36 WHOLE ORDER
print("== #36 whole-order unbilled cancel stays unbilled ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juli 2026</div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel X</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 6,70</span></div>
    </div>
    <div data-component="shipmentStatus">
      <h4 class="od-status-message"><span>Storniert</span></h4>
      <div class="od-status-message">Deine Bestellung wurde storniert. Diese Bestellung wurde dir nicht in Rechnung gestellt.</div>
    </div>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Versandkosten:</span>
    <span class="od-line-item-row-content">EUR 4,99</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 6,70</span>
  </div>
</div>
]]
  local order = parseHtml(html, "303-whole-cancel-1")
  assert(order.unbilledCancel == true, "whole order unbilled must be flagged")
  local txs = emitOrder(order)
  assert(#txs == 0, "whole-order unbilled emits nothing by default, got " .. names(txs))

  setKeepStorno(true)
  order.emittedAccounts = nil
  local kept = emitOrder(order)
  setKeepStorno(false)
  assert(findByName(kept, "Artikel X") ~= nil, "keepStorno shows the unbilled item")
  assert(findByName(kept, "Versandkosten") ~= nil, "keepStorno shows the shipping line")
  assert(math.abs(sumAmounts(kept)) < 0.001,
    "keepStorno whole-order unbilled nets to 0 incl. shipping, got " .. names(kept))
end

print("== #36 order-level cancel banner outside the item grid (306-2348144) ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">17. Juli 2018</div>
  <div class="a-fixed-right-grid-col a-col-left">
    <div data-component="shipmentStatus">
      <div class="a-row">
        <div class="a-section">
          <div class="a-row od-status-message"><span>Storniert</span></div>
          <span>Deine Bestellung wurde storniert. Diese Bestellung wurde dir nicht in Rechnung gestellt.</span>
        </div>
      </div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Crucial MX500 1TB Internes SSD</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 189,23</span></div>
    </div>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 189,23</span>
  </div>
</div>
]]
  local order = parseHtml(html, "306-2348144-6009139")
  assert(order.unbilledCancel == true,
    "order-level cancel banner must flag the whole order unbilled, got " .. tostring(order.unbilledCancel))
  local txs = emitOrder(order)
  assert(#txs == 0, "unbilled cancelled order emits nothing by default, got " .. names(txs))
end

print("== #36 cancel banner without shipmentStatus component ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">17. Juli 2018</div>
  <div class="a-section">
    <div class="a-row od-status-message"><span>Storniert</span></div>
    <span>Deine Bestellung wurde storniert. Diese Bestellung wurde dir nicht in Rechnung gestellt.</span>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Crucial MX500 1TB Internes SSD</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 189,23</span></div>
    </div>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 189,23</span>
  </div>
</div>
]]
  local order = parseHtml(html, "306-2348144-banner-only")
  assert(order.unbilledCancel == true,
    "cancel banner in od-status-message must flag the whole order unbilled, got "
      .. tostring(order.unbilledCancel))
  local txs = emitOrder(order)
  assert(#txs == 0, "unbilled cancelled order emits nothing by default, got " .. names(txs))
end

print("== #36 whole-order cancel without summary rows (305-2781579) ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">10. Juli 2025</div>
  <div class="a-fixed-right-grid-col a-col-left">
    <div data-component="shipmentStatus">
      <div class="a-row">
        <h4 class="od-status-message"><span>Storniert</span></h4>
        <div class="a-section">
          <div class="a-row"><span>Deine Bestellung wurde storniert. Diese Bestellung wurde dir nicht in Rechnung gestellt.</span></div>
        </div>
      </div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Zwilling Messerblock</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 163,80</span></div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Princess Master Juicer</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 38,34</span></div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Fritz!Repeater 1200 AX</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 123,48</span></div>
    </div>
  </div>
</div>
]]
  local order = parseHtml(html, "305-2781579-5966764")
  assert(#order.orderPositions == 3,
    "grid positions must be parsed even without summary rows, got " .. #order.orderPositions)
  assert(order.unbilledCancel == true,
    "whole-order cancel banner must flag the order unbilled, got " .. tostring(order.unbilledCancel))
  local txs = emitOrder(order)
  assert(#txs == 0, "unbilled cancelled order emits nothing by default, got " .. names(txs))
end

------------------------------------------------------------------ #5 MULTI SHIPPING VAT
print("== #5 shipping VAT gross-up across two shipping rows ==")
do
  local order = {
    orderCode = "303-multi-ship-1",
    orderSum = 10000,
    orderTotal = 10595,
    summaryExtras = {
      { name = "Versandkosten A", amount = 300 },
      { name = "Versandkosten B", amount = 200 },
    },
  }
  local extras, leftover = env.resolvedSummaryExtras(order)
  local gross = 0
  for _, extra in ipairs(extras) do
    gross = gross + extra.amount
  end
  assert(leftover == 0, "no unexplained leftover after gross-up, got " .. tostring(leftover))
  assert(gross == 595, "both shipping rows grossed up to 5,95, got " .. tostring(gross))
end

------------------------------------------------------------------ #5 DISCOUNT + EXPLICIT REFUND (no returned item)
print("== #5 genuine discount stays booked beside an explicit refund row ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juli 2026</div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel A</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 20,00</span></div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel B</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 10,00</span></div>
    </div>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Versandkosten:</span>
    <span class="od-line-item-row-content">EUR 4,99</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Werbeaktion:</span>
    <span class="od-line-item-row-content">-EUR 3,00</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 31,99</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Summe der Erstattung</span>
    <span class="od-line-item-row-content">EUR 5,00</span>
  </div>
</div>
]]
  local order = parseHtml(html, "303-discount-refund-1")
  local txs = emitOrder(order)
  assert(findByName(txs, "Werbeaktion") ~= nil,
    "discount must be booked beside explicit refund, got " .. names(txs))
  assert(math.abs(sumAmounts(txs) - (-26.99)) < 0.001,
    "emitted nets to charged total minus refund (-26,99), got " .. names(txs))
end

------------------------------------------------------------------ #5 COMPACT PARTIAL RETURN WITH EXTRAS
print("== #5 compact partial return keeps shipping and discount ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juli 2026</div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel A</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 20,00</span></div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel B</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 10,00</span></div>
    </div>
    <a href="/gp/returns/status/foo">Status der Rücksendung/Erstattung</a>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Versandkosten:</span>
    <span class="od-line-item-row-content">EUR 4,99</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Werbeaktion:</span>
    <span class="od-line-item-row-content">-EUR 3,00</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 31,99</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Summe der Erstattung</span>
    <span class="od-line-item-row-content">EUR 8,00</span>
  </div>
</div>
]]
  local order = parseHtml(html, "303-compact-extras-1")
  local txs = emitOrder(order)
  assert(findByName(txs, "Versandkosten") ~= nil,
    "compact partial return keeps shipping, got " .. names(txs))
  assert(findByName(txs, "Werbeaktion") ~= nil,
    "compact partial return keeps the discount, got " .. names(txs))
  assert(math.abs(sumAmounts(txs) - (-23.99)) < 0.001,
    "emitted nets to total minus refund (-23,99), got " .. names(txs))
end

------------------------------------------------------------------ #34 AUDIT
print("== #34 audit: monthly collective offsets a later-period refund ==")
do
  local profile = env.ledgerModeProfile("monthly")
  local ctx = {
    accountNumber = "test@example.com",
    now = os.time({ year = 2026, month = 2, day = 15, hour = 12 }),
    transactions = {
      { name = "Item A", purpose = "Item A", amount = -30,
        bookingDate = os.time({ year = 2026, month = 1, day = 10, hour = 12 }),
        endToEndReference = "303-audit-34" },
      { name = "Erstattung", purpose = "Erstattung", amount = 10,
        bookingDate = os.time({ year = 2026, month = 2, day = 1, hour = 12 }),
        endToEndReference = "303-audit-34" },
    },
  }
  env.appendPeriodContraTransactions(ctx, profile)
  local janContra, febContra = nil, nil
  for _, tx in ipairs(ctx.transactions) do
    if tx.name == "Amazon Monatsausgleich 2026-01" then
      janContra = tx.amount
    elseif tx.name == "Amazon Monatsausgleich 2026-02" then
      febContra = tx.amount
    end
  end
  assert(janContra ~= nil and math.abs(janContra - 30) < 0.001,
    "January collective offsets the purchase, got " .. tostring(janContra))
  assert(febContra ~= nil and math.abs(febContra + 10) < 0.001,
    "February collective offsets the refund, got " .. tostring(febContra))
  assert(math.abs(sumAmounts(ctx.transactions)) < 0.001, "all periods net to zero")
end

------------------------------------------------------------------ NICHT BELASTET (personal wording)
print("== whole-order cancel with 'nicht belastet' wording stays unbilled ==")
do
  -- Real-page shape (028-4515919-3271503, log 2026-12-23): shipmentStatus
  -- before the item grid, no summary rows, personal wording instead of
  -- "nicht in Rechnung gestellt".
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juni 2026</div>
  <div data-component="shipmentsLeftGrid">
    <div data-component="shipmentStatus">
      <h4 class="od-status-message"><span>Storniert</span></h4>
      <div class="od-status-message">Deine Artikel wurden storniert. Für diese Artikel wurdest du nicht belastet. Prüfe die Bestellübersicht, um den aktualisierten Stand zu sehen.</div>
    </div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel Y</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 42,99</span></div>
    </div>
  </div>
</div>
]]
  local order = parseHtml(html, "303-nicht-belastet-whole")
  assert(order.unbilledCancel == true,
    "whole-order cancel with 'nicht belastet' wording must be flagged unbilled, got "
      .. tostring(order.unbilledCancel))
  local txs = emitOrder(order)
  assert(#txs == 0, "unbilled cancelled order emits nothing by default, got " .. names(txs))

  setKeepStorno(true)
  order.emittedAccounts = nil
  local kept = emitOrder(order)
  setKeepStorno(false)
  assert(findByName(kept, "Artikel Y") ~= nil, "keepStorno shows the unbilled item")
  assert(findByName(kept, "Storno") ~= nil,
    "keepStorno offsets the unbilled item with a Storno line, got " .. names(kept))
  assert(math.abs(sumAmounts(kept)) < 0.001,
    "keepStorno whole-order unbilled nets to 0, got " .. names(kept))
end

print("== partial cancel with 'nicht belastet' wording excludes only that item ==")
do
  local html = [[
<div id="orderDetails">
  <div data-component="orderDate">22. Juli 2026</div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel A</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 10,00</span></div>
    </div>
    <div data-component="shipmentStatus"><h4 class="od-status-message"><span>Zugestellt</span></h4></div>
  </div>
  <div class="a-fixed-left-grid-inner">
    <div data-component="purchasedItemsRightGrid">
      <div data-component="itemTitle">Artikel B</div>
      <div data-component="unitPrice"><span class="a-offscreen">EUR 5,00</span></div>
    </div>
    <div data-component="shipmentStatus">
      <h4 class="od-status-message"><span>Storniert</span></h4>
      <div class="od-status-message">Dieser Artikel wurde storniert. Für diesen Artikel wurdest du nicht belastet.</div>
    </div>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label">Versandkosten:</span>
    <span class="od-line-item-row-content">EUR 4,99</span>
  </div>
  <div class="od-line-item-row">
    <span class="od-line-item-row-label a-text-bold">Gesamtsumme:</span>
    <span class="od-line-item-row-content a-text-bold">EUR 14,99</span>
  </div>
</div>
]]
  local order = parseHtml(html, "303-partial-nicht-belastet")
  assert(order.unbilledCancel ~= true,
    "partial cancel with 'nicht belastet' must not flag the whole order unbilled")
  assert(type(order.cancelledPositions) == "table" and #order.cancelledPositions == 1,
    "cancelled item must be recorded separately, got " .. tostring(#(order.cancelledPositions or {})))
  local txs = emitOrder(order)
  assert(findByName(txs, "Artikel A") ~= nil, "billed item stays booked, got " .. names(txs))
  assert(findByName(txs, "Artikel B") == nil, "cancelled item is not emitted, got " .. names(txs))
  assert(math.abs(sumAmounts(txs) - (-14.99)) < 0.001,
    "default emit nets to billed total -14,99, got " .. names(txs))
end

print("test_cancelled_item_and_summary_grossup OK")
