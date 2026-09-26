# CLAUDE.md — Amazon-MoneyMoney plugin

## What this is
A MoneyMoney web-banking extension (`amazon-orders.lua`) that scrapes a user's
Amazon.de order history and exposes it as bank-account transactions. It must
stay a **single, self-contained Lua file** to be recognized by MoneyMoney.
API docs: https://moneymoney.app/api/webbanking/

## Current task (2026-06)
Amazon changed the order-history page layout; the scraper's selectors no longer
match reliably. Goal: update parsing/scraping to the new layout without breaking
the MoneyMoney plugin contract.

## How MoneyMoney runs the plugin (important constraints)
- `HTML(content)` parses with **libxml2's HTML parser + XPath** — no JavaScript
  is executed. So we must target the **raw server HTML** (View Source), NOT the
  browser's post-JS DOM. If a page is client-side rendered, the data won't be in
  the raw HTML and we must find the underlying data/endpoint instead.
- HTML node-set API used by the plugin: `:xpath(q)`, `:text()`, `:attr(name)`,
  `:attr(name,val)` (setter), `:each(fn(index,el))` (1-based), `:length()`,
  `:get(n)` (1-based), `:children()`, `:select(val)`, `:submit()`, `:click()`.
- Signed builds have `io`/`io.open` == nil (no filesystem). Debug/webCache code
  is guarded on `io ~= nil`.

## Scraper architecture (where the layout-specific selectors live)
- `enterOrderList()` — navigate to order history.
- Time/year filter: `const.xpathOrderMonthForm` / `xpathOrderMonthSelect`
  (`<select name="orderFilter|timeFilter">`), looped in `RefreshAccount`.
- Pagination: `//li[contains(@class,"a-last")]/a[@href]` (in `RefreshAccount`).
- `getOrdersFromSummary(html)` — list page → order codes (see "New layout").
- `getOrderDetails(order)` — detail page `#orderDetails`, parsed by
  `getTotalsFromDetails` (grand total + refund rows, one pass) /
  `getPositionsFromDetails` / `bookRefund` / `getOrderaddress`; next rescan set by `getNextRescanDate`.
- Price/date/orderCode helpers: `getPrice`/`getDate`/`getQtyNew`/`getOrderCode`.
  Order-code regex: `[D%d]%d%d-%d%d%d%d%d%d%d-%d%d%d%d%d%d%d`.
  Prices: `(%d+),(%d%d)%s*€`, fallbacks `€(%d+),(%d%d)`, `EUR (%d+),(%d%d)`.
- The old-layout parsers (summary header, shipments, od-returns-panel) and the
  message-center check were removed (2026-09). The `order.returns` booking block
  in `RefreshAccount` stays only for orders cached by old versions; it can go
  once `cacheVersion` is bumped.

## Offline test harness (built, working)
- Runtime: LuaJIT 2.1 + xmlua (libxml2 binding), installed via Homebrew +
  `luarocks --lua-version=5.1 install xmlua`. Rocks live in `~/.luarocks`.
- `test/run.sh <script.lua>` — wrapper that sets PATH + luarocks 5.1 module
  paths and runs the script under luajit. Use this to run any harness script.
- `test/mm_shim.lua` — emulates MoneyMoney's host: `HTML()` returning a
  NodeSet (array-like AND method-bearing) with `:xpath/:text/:attr/:each/`
  `:length/:get/:children`, plus `loadPlugin(path[, {unsigned=true}])` which
  loads `amazon-orders.lua` into a sandboxed env (stubs MM/JSON/LocalStorage/
  Connection/WebBanking; io=nil so it behaves like the signed build, unless
  `unsigned=true`) and returns the env so tests can call its globals (e.g.
  `getOrdersFromSummary`). File-locals (`config`, `html`, `RegressionTest`)
  aren't reachable; see test_smallfixes.lua for workarounds.
- `test/selftest.lua` — runs the real `getOrdersFromSummary` + `getOrderDetails`
  against synthetic NEW-layout list/detail pages (mirroring the structure below);
  passes. Proves the shim + sandbox loading and the parsing work without
  personal data.
- `test/pages/` — drop saved raw HTML pages here (named per scenario).
- The Lua file must stay single-file for MoneyMoney; the harness loads it and
  calls its global functions rather than modifying its structure.
- xmlua `node:search(q)` mirrors libxml2 XPath; `//x` is doc-absolute even from
  a context node, `.//x` / `./x` are relative — same as MoneyMoney.

## New layout findings (2026-06, from saved pages in test/pages/)
- **Order list** `/your-orders/orders?timeFilter=year-YYYY&startIndex=N`:
  - Order cards are `div.order-card.js-order-card`; the **card body is encrypted
    client-side** (Siege CSD, `div.csd-encrypted-sensitive`). MoneyMoney can't
    decrypt it. BUT the order code is plaintext in
    `data-csa-c-slot-id="amzn1.yourorders.order-card.<ORDERCODE>"`.
  - Escape hatch exists: appending `disableCsd=no-js` to the URL makes the server
    return plaintext cards — currently NOT used (we fetch details instead).
  - Time filter still `select[name="timeFilter"]#time-filter` in
    `form.js-time-filter-form` (action `/your-orders/orders`) — existing
    xpathOrderMonthForm/Select selectors still match. Options: `last30`,
    `months-3`, `year-YYYY`.
  - Pagination: `ul.a-pagination li.a-last a[href]` (startIndex steps of 10) —
    existing selector still matches.
- **Order details** page (title "Bestelldetails"), still has `div#orderDetails`,
  now PLAINTEXT with a clean `data-component` interface:
  - `orderDate` ("20. Dezember 2025"), `orderId` ("304-…").
  - Items: each `div[data-component="purchasedItemsRightGrid"]` holds sibling
    `itemTitle`, `unitPrice` (price in `span.a-offscreen`, e.g. "169,98€"),
    `quantity` (this component is ALWAYS empty), `orderedMerchant`. The real
    quantity for qty>1 is a badge over the image: `div.od-item-view-qty > span`
    in the item's left grid (read via ancestor `a-fixed-left-grid-inner`).
    `unitPrice` is the PER-ITEM price, so the line total = unitPrice * qty.
  - Totals: `div.od-line-item-row` rows with `.od-line-item-row-label` /
    `.od-line-item-row-content`. Grand total = **Gesamtsumme** (bold, last row);
    e.g. multi: items 33,97 − coupon 1,82 = Gesamtsumme 32,15.
  - Address: `div[data-component="shippingAddress"]` → `<li>` lines.
  - **Price format changed**: currency now AFTER amount ("169,98€" / "169,98 €")
    and the totals use a non-breaking space (`&#160;` = UTF-8 `\194\160`).
    getPrice now has regexPriceEur + nbsp normalization.

## Architecture change
Old: list page provided per-order date/total/items; details fetched lazily.
New: list cards are encrypted, so getOrdersFromSummary only **enumerates order
codes** (from slot-id) with detailsDate=0; getOrderDetails fetches each order's
plaintext details page and fills date/total/items/address. Caching unchanged, so
repeat runs stay fast. detailsUrl built via const.orderDetailsUrl + code.

## Status / TODO
- DONE & tested (test/test_parse.lua, 5 pages, all pass): list enumeration,
  single/multi-item detail parsing, totals incl. coupon difference, address,
  price format + nbsp, REFUND, DIGITAL order, GIFT CARD.
- CONFIRMED: order-details URL = `/your-orders/order-details?orderID=<code>`
  (set as const.orderDetailsUrl; legacy /gp/css/... paths 301-redirect here;
  overridable via the `orderDetailsUrl` account-settings attribute).
- Refunds: 2024+ layout keeps all items in the summary and adds a
  "Summe der Erstattung" od-line-item-row (cumulative). bookRefund
  books it as a refundTransaction on the ORDER date (no refund date is in the
  DOM). On rescan it only books the difference between the page amount and the
  refunds already stored (dated on detection day), so a grown refund isn't
  counted twice and already-imported refunds stay put (test/test_refund.lua).
  A missing refund row leaves stored refunds untouched. getTotalsFromDetails
  skips "Erstattung" rows so a refund can't be taken for the grand total.
- Digital orders (D01-) and gift cards parse via the same generic detail path
  (no special URL); gift cards have no shippingAddress, which is fine.
- STILL PENDING: business account (poNumber/orderedMerchant not wired) needs a
  sample; per-item partial refund detail; refund date approximated by order date.
- Minor: address `<br>` between street and city yields "Musterstraße 1Musterstadt"
  (no space). Cosmetic (endToEndReference only).
- REMOVED (2026-09): the message-center check (`getMessageList`, used to flag
  orders for rescan). The new `/gp/message` layout has no ajaxToken, so after
  the 2026-07 crash fix it only cost a wasted request per run.
- Rescan policy (2026-09, `getNextRescanDate`): orders younger than
  `const.rescanMaxAge` (1 year) get rescanned 90-180 days out; older ones get
  `const.neverRescan` (fetched once). `rescanOrder`/`resetCache` still force it.
  Tests: `test/test_rescan.lua`, `test/test_refresh.lua` (end-to-end, stubbed).
  A failed detail fetch (no `#orderDetails`) retries after 1, 2, 4 ... days
  (max 30, `order.detailsFailures`) instead of on every run
  (`test/test_smallfixes.lua`).
- Order-list scan (2026-09): `RefreshAccount` reuses the order list the login
  ended on (reloads homepage + list only if the current page has no time
  filter). Paging stops at the first page without orders new in this run, but
  only for filters listed to the end in an earlier run
  (`LocalStorage.orderFilterComplete`, cleared with the order cache and while a
  filter is being listed). Orders added earlier in the same run (last30 before
  months-3) don't count as known. `test/test_pagination.lua`.
- Shared helpers (2026-09): `applyAttribute(k,v)` applies one account attribute
  (config of any type: boolean/number/string, plus string consts) for both
  InitializeSession2 (from `LocalStorage.patcher`) and RefreshAccount;
  `addOrderTransaction` builds every per-order transaction; `clearOrderCaches`
  resets OrderCache + orderFilterCache + orderFilterComplete.
  `test/test_attributes.lua`. `invalidCache`/`cleanInvalidCache` were never
  read and are gone.
- `test/pages/` is gitignored personal data; without it `test_parse.lua` and
  `test_pages_e2e.lua` (end-to-end RefreshAccount over the real pages) can't run.
