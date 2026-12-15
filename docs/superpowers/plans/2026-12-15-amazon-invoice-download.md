# Amazon Rechnungs-PDF-Download Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Echte Amazon-Rechnungs-PDFs (Privat + Business, inkl. Marketplace) über MoneyMoney-Dokumentenabruf bereitstellen; Dateiname `YYYYMMDD Produkt.pdf`; steuerbar per `invoiceAccounts` und `invoiceFiltersMonths`.

**Architecture:** Beim Parsen der Bestelldetails nur Rechnungs-/Invoice-/Tax-Invoice-Links als Metadaten in `LocalStorage.invoiceDocuments` legen. PDFs lädt ausschließlich `FetchStatements` / `GetStatement` (nach `%PDF`-Check). Session nach `EndSession` über persistierte Cookies + `ensureAmazonShopConnection` wiederherstellen (kein Remote-Logout, der den Dokumentenabruf killt).

**Tech Stack:** LuaJIT / MoneyMoney WebBanking API (`FetchStatements`, `GetAvailableStatements`, `GetStatement`, `PDF` ungenutzt), `test/run.sh` + `test/mm_shim.lua`, Fixtures unter `test/fixtures/`.

**Spec:** `docs/superpowers/specs/2026-12-15-amazon-invoice-download-design.md`

## Global Constraints

- Single-file plugin: nur `amazon-bestellungen.lua` (+ Tests/README/Fixtures)
- Nur echte Rechnungen: Label Rechnung / Invoice / Tax Invoice; sonst verwerfen
- Antwort nur mit `%PDF`-Signatur akzeptieren (MIME allein reicht nicht)
- Dateiname: `YYYYMMDD Produkt.pdf` (Rechnungsdatum HTML → sonst Bestelldatum; Produkt = erster Artikel der Rechnung, max. 60 Zeichen)
- Identifier: Amazon-Dokument-ID bevorzugt, sonst `orderCode` + normalisierte URL (ohne volatile Query)
- Kontonotizen: `invoiceAccounts` = `all`|`personal`|`business` (Default `all`); `invoiceFiltersMonths` ≥ 0 (Default `0`)
- Kein PDF-Download in `RefreshAccount`; PDF-Text nur für Dateiname/Split (`PDF():text()`), nicht für Echtheit
- URL nur über `absoluteAmazonUrl` / Host von `baseurl`
- Offline: `./test/run.sh <script.lua>`
- Version nach Feature: `WebBanking.version = 2.13`
- Docs unter `/docs/` sind gitignored → `git add -f` für Spec/Plan

## File map

| File | Responsibility |
| --- | --- |
| `amazon-bestellungen.lua` | Config, Discovery, Cache, Statement-API, EndSession-Cookies |
| `test/fixtures/amazon_invoice_links_retail.html` | Retail-Details mit Rechnung/Invoice + Gegenbeispiele |
| `test/fixtures/amazon_invoice_links_rejected.html` | Lieferschein/Versandbeleg/Summary ohne echte Rechnung |
| `test/test_invoice_settings.lua` | `invoiceAccounts` / `invoiceFiltersMonths` |
| `test/test_invoice_extract.lua` | Label-Filter, Datum, Dateiname, Identifier, Allowlist |
| `test/test_invoice_cache.lua` | `LocalStorage.invoiceDocuments` Merge/Filter |
| `test/test_invoice_statements.lua` | GetAvailableStatements, GetStatement, FetchStatements |
| `README.md` | Kontonotizen + Dokumentenabruf dokumentieren |

---

### Task 1: Einstellungen `invoiceAccounts` / `invoiceFiltersMonths`

**Files:**
- Modify: `amazon-bestellungen.lua` (`config` defaults ~210, `accountOptionKeys` / `accountPowerUserKeys` ~397–414, Validierung analog `ledgerModeProfile`)
- Test: `test/test_invoice_settings.lua`

**Interfaces:**
- Consumes: `applyAccountAttribute`, `resetAccountNoteSettings`, `configDefaults`, `addCalendarMonths`, `invalidDate`
- Produces:
  - `config.invoiceAccounts` (string, default `"all"`)
  - `config.invoiceFiltersMonths` (number, default `0`)
  - `normalizeInvoiceAccounts(value) -> "all"|"personal"|"business"`
  - `invoiceAccountKindAllowed(kind) -> boolean`
  - `invoiceDateWithinFilterMonths(posixDate, now) -> boolean` (Kalendermonate, analog `orderOutsideScanFiltersMonths`)

- [ ] **Step 1: Failing test schreiben**

Create `test/test_invoice_settings.lua`:

```lua
-- Run: test/run.sh test/test_invoice_settings.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

assert(env.normalizeInvoiceAccounts(nil) == "all")
assert(env.normalizeInvoiceAccounts("personal") == "personal")
assert(env.normalizeInvoiceAccounts("business") == "business")
assert(env.normalizeInvoiceAccounts("all") == "all")
assert(env.normalizeInvoiceAccounts("nope") == "all")

env.config.invoiceAccounts = "personal"
assert(env.invoiceAccountKindAllowed("personal") == true)
assert(env.invoiceAccountKindAllowed("business") == false)
env.config.invoiceAccounts = "business"
assert(env.invoiceAccountKindAllowed("personal") == false)
assert(env.invoiceAccountKindAllowed("business") == true)
env.config.invoiceAccounts = "all"
assert(env.invoiceAccountKindAllowed("personal") == true)
assert(env.invoiceAccountKindAllowed("business") == true)

env.config.invoiceFiltersMonths = 0
local now = os.time({year=2026, month=12, day=15, hour=12})
local old = os.time({year=2025, month=1, day=1, hour=12})
assert(env.invoiceDateWithinFilterMonths(old, now) == true)
env.config.invoiceFiltersMonths = 6
local recent = os.time({year=2026, month=10, day=1, hour=12})
assert(env.invoiceDateWithinFilterMonths(recent, now) == true)
assert(env.invoiceDateWithinFilterMonths(old, now) == false)

print("test_invoice_settings: OK")
```

- [ ] **Step 2: Test ausführen (muss fehlschlagen)**

Run: `./test/run.sh test/test_invoice_settings.lua`

Expected: FAIL (`normalizeInvoiceAccounts` nil / not defined)

- [ ] **Step 3: Minimale Implementierung**

In `amazon-bestellungen.lua`:

1. `config`-Defaults ergänzen:
```lua
  invoiceAccounts='all',
  invoiceFiltersMonths=0,
```

2. `invoiceAccounts` in `accountOptionKeys` (wie `ledgerMode`); `invoiceFiltersMonths` in `accountPowerUserKeys` (wie `scanFiltersMonths`).

3. Funktionen (nahe `ledgerModeProfile`):
```lua
local invoiceAccountModes={
  all=true,
  personal=true,
  business=true,
}

function normalizeInvoiceAccounts(value)
  local key=tostring(value or ''):lower():gsub("^%s+",""):gsub("%s+$","")
  if key == '' then
    return 'all'
  end
  if invoiceAccountModes[key] then
    return key
  end
  print("unknown invoiceAccounts '"..tostring(value)
    .."' (allowed: all, personal, business); using all")
  return 'all'
end

function invoiceAccountKindAllowed(kind)
  local mode=normalizeInvoiceAccounts(config.invoiceAccounts)
  if mode == 'all' then
    return kind == 'personal' or kind == 'business'
  end
  return mode == kind
end

function invoiceDateWithinFilterMonths(posixDate, now)
  local months=tonumber(config.invoiceFiltersMonths) or 0
  if months < 0 then
    print("invoiceFiltersMonths < 0 ignored; using 0")
    months=0
  end
  if months <= 0 then
    return true
  end
  if type(posixDate) ~= 'number' or posixDate <= 0 or posixDate == invalidDate then
    return false
  end
  now = now or os.time()
  local cutoff=addCalendarMonths(now, -months)
  if type(cutoff) ~= 'number' then
    return false
  end
  local parts=os.date('*t', cutoff)
  cutoff=os.time({
    year=parts.year, month=parts.month, day=parts.day,
    hour=0, min=0, sec=0,
  })
  return posixDate >= cutoff
end
```

- [ ] **Step 4: Test erneut (PASS)**

Run: `./test/run.sh test/test_invoice_settings.lua`

Expected: `test_invoice_settings: OK`

- [ ] **Step 5: Commit**

```bash
git add -f amazon-bestellungen.lua test/test_invoice_settings.lua
git commit -m "$(cat <<'EOF'
feat(amazon): Kontonotizen invoiceAccounts und invoiceFiltersMonths

Steuert Scope (Privat/Business/alle) und Altersfenster für den
kommenden Rechnungs-Dokumentenabruf.

EOF
)"
```

---

### Task 2: Extraktion, Dateiname, Identifier, Allowlist

**Files:**
- Create: `test/fixtures/amazon_invoice_links_retail.html`
- Create: `test/fixtures/amazon_invoice_links_rejected.html`
- Modify: `amazon-bestellungen.lua`
- Test: `test/test_invoice_extract.lua`

**Interfaces:**
- Consumes: `absoluteAmazonUrl`, `getDate` / POSIX-Datumshilfen, `normalizeInvoiceAccounts`
- Produces:
  - `isInvoiceDocumentLabel(text) -> boolean`
  - `isRejectedInvoiceDocumentLabel(text) -> boolean`
  - `normalizeInvoiceDownloadUrl(url) -> string|nil`
  - `buildInvoiceIdentifier(meta) -> string`
  - `buildInvoiceFilename(meta) -> string`
  - `parseInvoiceDateFromText(text) -> number|nil` (POSIX, oder nil)
  - `sanitizeInvoiceProductName(name, orderCode) -> string`
  - `extractInvoiceCandidates(html, orderCtx) -> array of meta tables`

Meta-Felder je Eintrag:
```lua
{
  identifier=string,
  url=string,
  orderCode=string,
  accountKind="personal"|"business",
  accountNumber=string|nil, -- MoneyMoney accountNumber wenn bekannt
  invoiceDate=number,       -- POSIX
  productName=string,
  label=string,
}
```

- [ ] **Step 1: Fixtures + failing test**

`test/fixtures/amazon_invoice_links_retail.html` (Auszug der relevanten Links):

```html
<html><body>
<div id="orderDetails">
  <a href="/gp/invoice/download.html?orderId=303-1234567-8901234&documentType=Invoice&documentID=INV-AAA">Rechnung herunterladen</a>
  <span class="invoice-date">Rechnungsdatum 3. Oktober 2026</span>
  <a href="/gp/invoice/download.html?orderId=303-1234567-8901234&documentType=Invoice&documentID=INV-BBB">Invoice</a>
  <a href="/documents/download/TAX-CCC?type=TaxInvoice">Tax Invoice</a>
</div>
</body></html>
```

`test/fixtures/amazon_invoice_links_rejected.html`:

```html
<html><body>
<div id="orderDetails">
  <a href="/gp/invoice/download.html?documentType=PackingSlip">Lieferschein</a>
  <a href="/gp/ship-slip.pdf">Versandbeleg</a>
  <a href="/gp/summary.pdf">Order Summary</a>
  <a href="https://evil.example/gp/invoice/download.html?documentType=Invoice">Rechnung</a>
</div>
</body></html>
```

`test/test_invoice_extract.lua`:

```lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

assert(env.isInvoiceDocumentLabel("Rechnung herunterladen") == true)
assert(env.isInvoiceDocumentLabel("Tax Invoice") == true)
assert(env.isInvoiceDocumentLabel("Lieferschein") == false)
assert(env.isRejectedInvoiceDocumentLabel("Lieferschein") == true)

local orderCtx = {
  orderCode = "303-1234567-8901234",
  orderDate = os.time({year=2026, month=10, day=1, hour=12}),
  accountKind = "personal",
  accountNumber = "user@example.com",
  productName = "USB-C Kabel 2m",
}

local f = assert(io.open("test/fixtures/amazon_invoice_links_retail.html", "rb"))
local retail = f:read("*all"); f:close()
local html = mm.HTML(retail)
local found = env.extractInvoiceCandidates(html, orderCtx)
assert(#found >= 1)
assert(found[1].filename == nil)
local name = env.buildInvoiceFilename(found[1])
assert(name:match("^%d%d%d%d%d%d%d%d .+%.pdf$"))
assert(env.sanitizeInvoiceProductName("", "303-1234567-8901234")
  == "Bestellung-303-1234567-8901234")

local rf = assert(io.open("test/fixtures/amazon_invoice_links_rejected.html", "rb"))
local rejectedHtml = rf:read("*all"); rf:close()
local rejected = env.extractInvoiceCandidates(mm.HTML(rejectedHtml), orderCtx)
assert(#rejected == 0)

local bad = env.normalizeInvoiceDownloadUrl(
  "https://evil.example/gp/invoice/download.html?documentType=Invoice")
assert(bad == nil)

print("test_invoice_extract: OK")
```

- [ ] **Step 2: Test ausführen (FAIL)**

Run: `./test/run.sh test/test_invoice_extract.lua`

Expected: FAIL (Funktionen fehlen)

- [ ] **Step 3: Implementierung**

```lua
function isRejectedInvoiceDocumentLabel(text)
  if type(text) ~= 'string' then
    return false
  end
  local t=text:lower()
  local bad={
    "lieferschein", "packing slip", "packingslip",
    "versandbeleg", "shipping slip", "order summary",
    "zusammenfassung", "zahlungsübersicht", "payment summary",
  }
  for _,marker in ipairs(bad) do
    if t:find(marker, 1, true) then
      return true
    end
  end
  return false
end

function isInvoiceDocumentLabel(text)
  if type(text) ~= 'string' or text == '' then
    return false
  end
  if isRejectedInvoiceDocumentLabel(text) then
    return false
  end
  local t=text:lower()
  if t:find("tax invoice", 1, true) then
    return true
  end
  if t:find("rechnung", 1, true) or t:find("invoice", 1, true) then
    return true
  end
  return false
end

function normalizeInvoiceDownloadUrl(url)
  if type(url) ~= 'string' or url == '' then
    return nil
  end
  local ok, abs = pcall(absoluteAmazonUrl, url)
  if not ok or type(abs) ~= 'string' then
    return nil
  end
  -- Drop volatile query keys; keep document id / order id / type.
  local path, query = abs:match("^(https://[^?#]+)(%?.*)$")
  if path == nil then
    return abs
  end
  local keep = {}
  for key, value in query:gmatch("([%w_%-]+)=([^&]*)") do
    local lk = key:lower()
    if lk == "orderid" or lk == "documentid" or lk == "documenttype"
        or lk == "type" or lk == "relatedrequestid" then
      table.insert(keep, key.."="..value)
    end
  end
  if #keep == 0 then
    return path
  end
  table.sort(keep)
  return path.."?"..table.concat(keep, "&")
end

function sanitizeInvoiceProductName(name, orderCode)
  local raw = name
  if type(raw) ~= 'string' or raw:gsub("%s","") == '' then
    raw = "Bestellung-"..tostring(orderCode or "ohne-nummer")
  end
  raw = raw:gsub("[\\/:*?\"<>|]+", "-")
  raw = raw:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if #raw > 60 then
    raw = raw:sub(1, 60):gsub("%s+$", "")
  end
  if raw == '' then
    raw = "Bestellung-"..tostring(orderCode or "ohne-nummer")
  end
  return raw
end

function parseInvoiceDateFromText(text)
  if type(text) ~= 'string' or text == '' then
    return nil
  end
  -- Reuse plugin getDate on a trailing date phrase when present.
  local date = getDate(text)
  if date == nil or date == invalidDate then
    return nil
  end
  return date
end

function buildInvoiceIdentifier(meta)
  if type(meta) ~= 'table' then
    error("buildInvoiceIdentifier: meta required")
  end
  if type(meta.documentId) == 'string' and meta.documentId ~= '' then
    return meta.documentId
  end
  local orderCode = tostring(meta.orderCode or "")
  local url = tostring(meta.url or "")
  if orderCode == '' or url == '' then
    error("buildInvoiceIdentifier: documentId or orderCode+url required")
  end
  return orderCode.."|"..url
end

function buildInvoiceFilename(meta)
  local ts = meta.invoiceDate or meta.orderDate
  if type(ts) ~= 'number' or ts == invalidDate then
    error("buildInvoiceFilename: invoiceDate/orderDate required")
  end
  local ymd = os.date("%Y%m%d", ts)
  local product = sanitizeInvoiceProductName(meta.productName, meta.orderCode)
  return ymd.." "..product..".pdf"
end

function extractInvoiceCandidates(html, orderCtx)
  local out = {}
  if html == nil or type(orderCtx) ~= 'table' then
    return out
  end
  if not invoiceAccountKindAllowed(orderCtx.accountKind) then
    return out
  end
  local orderDate = orderCtx.orderDate
  local productName = orderCtx.productName
  html:xpath('.//a[@href]'):each(function(_, anchor)
    local label = anchor:text() or ''
    if not isInvoiceDocumentLabel(label) then
      return
    end
    local href = anchor:attr('href')
    local url = normalizeInvoiceDownloadUrl(href)
    if url == nil then
      return
    end
    local surrounding = anchor:xpath('./ancestor::*[1]'):text() or label
    local invoiceDate = parseInvoiceDateFromText(surrounding)
    if invoiceDate == nil then
      invoiceDate = orderDate
    end
    if type(invoiceDate) ~= 'number' or invoiceDate == invalidDate then
      return
    end
    if not invoiceDateWithinFilterMonths(invoiceDate, os.time()) then
      return
    end
    local documentId = url:match("[?&]documentID=([^&]+)")
      or url:match("[?&]documentId=([^&]+)")
      or url:match("/download/([^/?#]+)")
    local meta = {
      documentId = documentId,
      url = url,
      orderCode = orderCtx.orderCode,
      accountKind = orderCtx.accountKind,
      accountNumber = orderCtx.accountNumber,
      invoiceDate = invoiceDate,
      orderDate = orderDate,
      productName = productName,
      label = label,
    }
    meta.identifier = buildInvoiceIdentifier(meta)
    table.insert(out, meta)
  end)
  return out
end
```

Live-DOM (Popover/JSON) ggf. in Folge-Commit anpassen; Label-/URL-Regeln bleiben.

- [ ] **Step 4: Test PASS**

Run: `./test/run.sh test/test_invoice_extract.lua`

- [ ] **Step 5: Commit**

```bash
git add -f amazon-bestellungen.lua \
  test/fixtures/amazon_invoice_links_retail.html \
  test/fixtures/amazon_invoice_links_rejected.html \
  test/test_invoice_extract.lua
git commit -m "$(cat <<'EOF'
feat(amazon): Rechnungs-Links extrahieren und Dateinamen bauen

Strikte Label-Filter, amazon.de-Allowlist und YYYYMMDD Produkt.pdf
ohne PDF-Download.

EOF
)"
```

---

### Task 3: Cache + Hook in Bestelldetails

**Files:**
- Modify: `amazon-bestellungen.lua` (`AMAZON_LOGIN_STATE_KEYS`, `getOrderDetails`, Remember-Hilfen)
- Create: `test/test_invoice_cache.lua`

**Interfaces:**
- Consumes: `extractInvoiceCandidates`, `invoiceAccountKindAllowed`, `invoiceDateWithinFilterMonths`
- Produces:
  - `LocalStorage.invoiceDocuments` = `{ [identifier] = meta, ... }` (meta ohne Binärdaten)
  - `rememberInvoiceDocuments(metas)`
  - `listStoredInvoiceDocuments(filter) -> array`
  - `orderCtxForInvoiceDiscovery(order) -> table|nil`
  - Hook: nach erfolgreichem Detail-Parse Discovery aufrufen

- [ ] **Step 1: Failing test**

```lua
-- in test/test_invoice_cache.lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")
env.LocalStorage = {}
env.config.invoiceAccounts = "all"
env.config.invoiceFiltersMonths = 0

local metas = {{
  identifier = "INV-AAA",
  url = "https://www.amazon.de/gp/invoice/download.html?documentID=INV-AAA",
  orderCode = "303-1234567-8901234",
  accountKind = "personal",
  accountNumber = "user@example.com",
  invoiceDate = os.time({year=2026, month=10, day=3, hour=12}),
  orderDate = os.time({year=2026, month=10, day=1, hour=12}),
  productName = "USB-C Kabel",
  label = "Rechnung",
}}
env.rememberInvoiceDocuments(metas)
assert(type(env.LocalStorage.invoiceDocuments) == "table")
assert(env.LocalStorage.invoiceDocuments["INV-AAA"] ~= nil)
local listed = env.listStoredInvoiceDocuments({})
assert(#listed == 1)
env.config.invoiceAccounts = "business"
listed = env.listStoredInvoiceDocuments({})
assert(#listed == 0)
print("test_invoice_cache: OK")
```

- [ ] **Step 2: FAIL erwarten** — `./test/run.sh test/test_invoice_cache.lua`

- [ ] **Step 3: Implementierung**

1. `'invoiceDocuments'` zu `AMAZON_LOGIN_STATE_KEYS` hinzufügen.

2.
```lua
function rememberInvoiceDocuments(metas)
  if type(LocalStorage) ~= 'table' then
    return
  end
  if type(LocalStorage.invoiceDocuments) ~= 'table' then
    LocalStorage.invoiceDocuments = {}
  end
  if type(metas) ~= 'table' then
    return
  end
  for _, meta in ipairs(metas) do
    if type(meta) == 'table' and type(meta.identifier) == 'string' then
      LocalStorage.invoiceDocuments[meta.identifier] = {
        identifier = meta.identifier,
        url = meta.url,
        orderCode = meta.orderCode,
        accountKind = meta.accountKind,
        accountNumber = meta.accountNumber,
        invoiceDate = meta.invoiceDate,
        orderDate = meta.orderDate,
        productName = meta.productName,
        label = meta.label,
      }
    end
  end
end

function listStoredInvoiceDocuments(opts)
  opts = opts or {}
  local now = opts.now or os.time()
  local since = opts.since
  local out = {}
  if type(LocalStorage) ~= 'table' or type(LocalStorage.invoiceDocuments) ~= 'table' then
    return out
  end
  for _, meta in pairs(LocalStorage.invoiceDocuments) do
    if type(meta) == 'table'
        and invoiceAccountKindAllowed(meta.accountKind)
        and invoiceDateWithinFilterMonths(meta.invoiceDate or meta.orderDate, now)
        and (since == nil or (meta.invoiceDate or meta.orderDate or 0) >= since) then
      table.insert(out, meta)
    end
  end
  table.sort(out, function(a, b)
    return (a.invoiceDate or 0) > (b.invoiceDate or 0)
  end)
  return out
end

function firstOrderProductName(order)
  if type(order) ~= 'table' or type(order.orderPositions) ~= 'table' then
    return nil
  end
  -- Positions use purpose (not name); see getPositionsFromDetails.
  for _, pos in ipairs(order.orderPositions) do
    if type(pos) == 'table' and type(pos.purpose) == 'string' and pos.purpose ~= '' then
      return pos.purpose
    end
  end
  return nil
end

function orderCtxForInvoiceDiscovery(order)
  if type(order) ~= 'table' or type(order.orderCode) ~= 'string' then
    return nil
  end
  local kind = order.subAccountKind
  if kind ~= 'personal' and kind ~= 'business' then
    return nil
  end
  local orderDate = order.bookingDate
  if type(orderDate) ~= 'number' or orderDate == invalidDate then
    return nil
  end
  return {
    orderCode = order.orderCode,
    orderDate = orderDate,
    accountKind = kind,
    accountNumber = order.accountNumber,
    productName = firstOrderProductName(order),
  }
end

function discoverInvoicesFromOrderDetails(order, html)
  local ctx = orderCtxForInvoiceDiscovery(order)
  if ctx == nil or html == nil then
    return
  end
  rememberInvoiceDocuments(extractInvoiceCandidates(html, ctx))
end
```

3. Am Ende von `getOrderDetails` vor `return parsed` (html ist das NodeSet von `connectShopWithCheck`):
```lua
  if parsed == true then
    discoverInvoicesFromOrderDetails(order, html)
  end
```

- [ ] **Step 4: PASS** — `./test/run.sh test/test_invoice_cache.lua`

- [ ] **Step 5: Commit**

```bash
git add -f amazon-bestellungen.lua test/test_invoice_cache.lua
git commit -m "$(cat <<'EOF'
feat(amazon): Rechnungs-Metadaten im Login-State cachen

Discovery nach erfolgreichem Bestelldetail-Parse; noch kein PDF-Abruf.

EOF
)"
```

---

### Task 4: PDF-Download + `GetStatement`

**Files:**
- Modify: `amazon-bestellungen.lua` (`connectShopRaw`-Nutzung oder schlanker Raw-GET mit mimeType)
- Test: `test/test_invoice_statements.lua` (PDF-Erkennung + Stub-Connection)

**Interfaces:**
- Consumes: `connectShopRaw` (stubbar wie ABA-Tests), `absoluteAmazonUrl`, `listStoredInvoiceDocuments`
- Produces:
  - `isPdfResponse(content) -> boolean` — nur `%PDF-` (Spec: kein Erfolg ohne Signatur)
  - `downloadInvoicePdf(url) -> content|nil, err`
  - `lookupInvoiceDocument(identifier) -> meta|nil`
  - `GetStatement(account, statementId) -> pdf|error string`

- [ ] **Step 1: Failing test**

```lua
package.path = "./test/?.lua;" .. package.path
local mm = require("mm_shim")
local env = mm.loadPlugin("amazon-bestellungen.lua")

assert(env.isPdfResponse("%PDF-1.4\n...") == true)
assert(env.isPdfResponse("<html>") == false)
assert(env.isPdfResponse(nil) == false)

-- connection is local in the plugin; stub connectShopRaw (existing harness pattern).
env.connectShopRaw = function(method, urlArg)
  assert(method == "GET")
  if tostring(urlArg):find("INV-OK", 1, true) then
    return "%PDF-1.7\nok", "binary"
  end
  return "<html>login</html>", "utf-8"
end
local pdf, err = env.downloadInvoicePdf(
  "https://www.amazon.de/gp/invoice/download.html?documentID=INV-OK")
assert(pdf ~= nil and pdf:sub(1,5) == "%PDF-")
pdf, err = env.downloadInvoicePdf(
  "https://www.amazon.de/gp/invoice/download.html?documentID=INV-BAD")
assert(pdf == nil)

print("test_invoice_statements_pdf: OK")
```

FetchStatements-Tests in Task 5 in derselben Datei ergänzen.

- [ ] **Step 2: FAIL** — Funktionen fehlen

- [ ] **Step 3: Implementierung**

```lua
function isPdfResponse(content)
  return type(content) == 'string' and content:sub(1, 5) == '%PDF-'
end

function downloadInvoicePdf(url)
  local ok, abs = pcall(absoluteAmazonUrl, url)
  if not ok or type(abs) ~= 'string' then
    return nil, "ungültige Rechnungs-URL"
  end
  -- connectShopRaw is stubbable offline; do not use connectShop (HTML parse).
  local content = connectShopRaw("GET", abs)
  if isPdfResponse(content) then
    return content, nil
  end
  return nil, "Antwort ist kein PDF"
end

function lookupInvoiceDocument(identifier)
  if type(identifier) ~= 'string' or identifier == '' then
    return nil
  end
  local docs = LocalStorage and LocalStorage.invoiceDocuments
  if type(docs) ~= 'table' then
    return nil
  end
  local meta = docs[identifier]
  if type(meta) == 'table' and type(meta.url) == 'string' then
    return meta
  end
  for _, candidate in pairs(docs) do
    if type(candidate) == 'table' and candidate.identifier == identifier
        and type(candidate.url) == 'string' then
      return candidate
    end
  end
  return nil
end

function GetStatement(account, statementId)
  local id = statementId
  if type(statementId) == 'table' then
    id = statementId.id or statementId.identifier or statementId.statementId
  end
  if type(id) ~= 'string' or id == '' then
    return "Amazon: Rechnungs-ID fehlt."
  end
  local meta = lookupInvoiceDocument(id)
  if meta == nil then
    return "Amazon: Unbekannte Rechnungs-ID."
  end
  if not invoiceAccountKindAllowed(meta.accountKind) then
    return "Amazon: Rechnung wegen invoiceAccounts übersprungen."
  end
  if not invoiceDateWithinFilterMonths(meta.invoiceDate or meta.orderDate, os.time()) then
    return "Amazon: Rechnung außerhalb von invoiceFiltersMonths."
  end
  local pdf, err = downloadInvoicePdf(meta.url)
  if pdf then
    return pdf
  end
  return "Amazon: Rechnungs-Download fehlgeschlagen ("..tostring(err)..")."
end
```

- [ ] **Step 4: PASS**

- [ ] **Step 5: Commit**

```bash
git add -f amazon-bestellungen.lua test/test_invoice_statements.lua
git commit -m "$(cat <<'EOF'
feat(amazon): Rechnungs-PDFs laden und GetStatement anbieten

Nur Antworten mit %PDF-Signatur; Session über bestehende Connection-Hilfen.

EOF
)"
```

---

### Task 5: `GetAvailableStatements` + `FetchStatements` + EndSession

**Files:**
- Modify: `amazon-bestellungen.lua` (`EndSession`, Statement-API, ggf. Account-Zuordnung)
- Modify: `test/test_invoice_statements.lua`
- Modify: `README.md`
- Version → `2.13`

**Interfaces:**
- Consumes: `listStoredInvoiceDocuments`, `GetStatement`, `buildInvoiceFilename`, `ensureAmazonShopConnection`
- Produces:
  - `GetAvailableStatements(account, since) -> array|{error}`
  - `FetchStatements(accounts, knownIdentifiers) -> {statements=...}|error`
  - `EndSession`: kein Remote-Logout mehr, der Cookies für den nachfolgenden Dokumentenabruf zerstört (BoA-Pattern); Connection weiter auf `nil` setzen; Cookies bleiben in `LocalStorage`

- [ ] **Step 1: Failing FetchStatements-Test ergänzen**

```lua
env.LocalStorage = {
  invoiceDocuments = {
    ["INV-AAA"] = {
      identifier = "INV-AAA",
      url = "https://www.amazon.de/gp/invoice/download.html?documentID=INV-AAA",
      orderCode = "303-1234567-8901234",
      accountKind = "personal",
      accountNumber = "user@example.com",
      invoiceDate = os.time({year=2026, month=10, day=3, hour=12}),
      orderDate = os.time({year=2026, month=10, day=1, hour=12}),
      productName = "USB-C Kabel",
      label = "Rechnung",
    },
  },
  cookies = "session-id=x; at-acbde=y",
}
env.config.invoiceAccounts = "all"
env.config.invoiceFiltersMonths = 0
env.downloadInvoicePdf = function(url)
  return "%PDF-1.7\nfake", nil
end

local available = env.GetAvailableStatements({accountNumber="user@example.com"}, nil)
assert(type(available) == "table" and #available >= 1)

local fetched = env.FetchStatements(
  {{accountNumber="user@example.com"}},
  {})
assert(type(fetched) == "table" and type(fetched.statements) == "table")
assert(#fetched.statements == 1)
assert(fetched.statements[1].filename:match("%.pdf$"))
assert(fetched.statements[1].pdf:sub(1,5) == "%PDF-")

local skipped = env.FetchStatements(
  {{accountNumber="user@example.com"}},
  {"INV-AAA"})
assert(#skipped.statements == 0)
print("test_invoice_statements: OK")
```

- [ ] **Step 2: FAIL**

- [ ] **Step 3: Implementierung**

```lua
function buildKnownInvoiceIdentifierSet(knownIdentifiers)
  local knownSet = {}
  if type(knownIdentifiers) ~= 'table' then
    return knownSet
  end
  for _, key in ipairs(knownIdentifiers) do
    if type(key) == 'string' then
      knownSet[key] = true
    elseif type(key) == 'table' and type(key.identifier) == 'string' then
      knownSet[key.identifier] = true
    end
  end
  for key, flag in pairs(knownIdentifiers) do
    if type(key) == 'string' and flag then
      knownSet[key] = true
    end
  end
  return knownSet
end

function invoiceMetaMatchesAccount(meta, account)
  if type(account) ~= 'table' or type(account.accountNumber) ~= 'string' then
    return true
  end
  if type(meta.accountNumber) ~= 'string' or meta.accountNumber == '' then
    return true
  end
  return meta.accountNumber == account.accountNumber
end

function resolveInvoiceAccount(accounts, meta)
  if type(accounts) ~= 'table' then
    return nil
  end
  if type(meta) == 'table' and type(meta.accountNumber) == 'string' then
    for _, acc in ipairs(accounts) do
      if type(acc) == 'table' and acc.accountNumber == meta.accountNumber then
        return acc
      end
    end
  end
  return accounts[1]
end

function GetAvailableStatements(account, since)
  local list = listStoredInvoiceDocuments({ since = since })
  local statements = {}
  for _, meta in ipairs(list) do
    if invoiceMetaMatchesAccount(meta, account) then
      table.insert(statements, {
        id = meta.identifier,
        name = buildInvoiceFilename(meta):gsub("%.pdf$", ""),
        periodEnd = os.date("%Y-%m-%d", meta.invoiceDate or meta.orderDate),
        formats = "PDF",
      })
    end
  end
  return statements
end

function FetchStatements(accounts, knownIdentifiers)
  if type(accounts) ~= 'table' or accounts[1] == nil then
    return "Amazon: Kein Konto für den Rechnungsabruf."
  end
  local knownSet = buildKnownInvoiceIdentifierSet(knownIdentifiers)
  local statements = {}
  for _, meta in ipairs(listStoredInvoiceDocuments({})) do
    if not knownSet[meta.identifier] then
      local account = resolveInvoiceAccount(accounts, meta)
      local pdf = GetStatement(account, meta.identifier)
      if type(pdf) ~= 'string' or not isPdfResponse(pdf) then
        print("Amazon invoice skip:", meta.identifier, pdf)
      else
        table.insert(statements, {
          pdf = pdf,
          identifier = meta.identifier,
          name = buildInvoiceFilename(meta):gsub("%.pdf$", ""),
          filename = buildInvoiceFilename(meta),
          creationDate = meta.invoiceDate or meta.orderDate,
          timezone = "Europe/Berlin",
          account = account,
        })
      end
    end
  end
  table.sort(statements, function(a, b)
    return (a.creationDate or 0) > (b.creationDate or 0)
  end)
  return { statements = statements }
end
```

`EndSession`: Remote-Logout entfernen (BoA/Presidential: MoneyMoney ruft Statements danach auf):

```lua
function EndSession ()
  clearAccountSetupState()
  tryCompleteInitialSync(os.time(), true)
  -- Do not remote-sign-out: MoneyMoney may call FetchStatements after EndSession.
  -- Cookies remain in LocalStorage; ensureAmazonShopConnection / connectShopRaw restore them.
  if type(LocalStorage) == 'table' then
    suspendAmazonLoginState(LocalStorage)
  end
  connection = nil
  secPassword=nil
  secUsername=nil
  cookieImportSession=false
end
```

`WebBanking{version = 2.13, ...}` setzen.

README: Tabelle um `invoiceAccounts`, `invoiceFiltersMonths` erweitern; kurzer Abschnitt „Rechnungen / Dokumente abrufen“.

- [ ] **Step 4: Alle Invoice-Tests + Smoke**

```bash
./test/run.sh test/test_invoice_settings.lua
./test/run.sh test/test_invoice_extract.lua
./test/run.sh test/test_invoice_cache.lua
./test/run.sh test/test_invoice_statements.lua
```

Expected: alle `OK`

- [ ] **Step 5: Commit**

```bash
git add -f amazon-bestellungen.lua test/test_invoice_statements.lua README.md
git commit -m "$(cat <<'EOF'
feat(amazon): FetchStatements für Rechnungs-PDFs (2.13)

Dokumentenabruf mit knownIdentifiers, Dateiname YYYYMMDD Produkt.pdf;
EndSession ohne Remote-Logout für nachfolgenden PDF-Abruf.

EOF
)"
```

---

## Spec coverage (self-review)

| Spec-Anforderung | Task |
| --- | --- |
| Echte Rechnungen inkl. Marketplace, Label-Filter | 2 |
| `%PDF`-Check; PDF-Text nur Name/Split, nicht Echtheit | 4 |
| Mehrere PDFs → Dateiname vom ersten Produkt (`purpose`) der Rechnung | 2+3 |
| Spec-Einheit `normalizeInvoiceMeta` | 2 (`normalizeInvoiceDownloadUrl` + Identifier/Dateiname) |
| Discovery beim Umsatzabruf, PDF nur Dokumentenabruf | 3+5 |
| Datum HTML → sonst Bestelldatum; `invalidDate` verwerfen | 2 |
| Privat + Business (`subAccountKind` Pflicht, kein Default personal) | 1+3 |
| `invoiceAccounts`, `invoiceFiltersMonths` (Kalendermonate wie `scanFiltersMonths`) | 1+3+5 |
| Identifier stabil / knownIdentifiers | 2+5 |
| Allowlist Host | 2 |
| Kontozuordnung in GetAvailableStatements/FetchStatements | 5 |
| Fehler ohne Dummies | 2–5 |
| Offline-Tests (`mm.HTML`, `connectShopRaw`-Stub) | 1–5 |
| Keine Browser-Extension-Änderung | — (Abgrenzung) |
| EndSession ohne Remote-Logout | 5 |

## Placeholder scan

Keine TBD/TODO in den Steps. Synthetische Fixtures sind Ausgangspunkt; Live-DOM-Nachzug = Folge-Commit in Task 2/3.
