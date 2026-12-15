# Amazon: Rechnungs-PDF-Download

## Ziel

Die Amazon-MoneyMoney-Erweiterung soll echte Rechnungs-PDFs (inkl. Marketplace-Verkäufer-Rechnungen) entdecken und über den MoneyMoney-Dokumentenabruf bereitstellen. Dateiname: `YYYYMMDD Produkt.pdf` (Rechnungsdatum aus HTML, sonst Bestelldatum; Produkt = erster Artikel der jeweiligen Rechnung).

## Ausgangslage

- `amazon-bestellungen.lua` importiert Umsätze aus Bestelldetails; es gibt keinen Rechnungs-PDF-Abruf.
- MoneyMoney bietet dafür `GetAvailableStatements`, `GetStatement` und `FetchStatements` (wie BoA/Presidential).
- Signierte Builds haben kein Dateisystem (`io` ist nil); Ablage erfolgt über MoneyMoney-Dokumente.
- Bestelldetails werden bereits beim Umsatzabruf geladen — geeignete Stelle für Discovery.

## Entscheidungen

| Thema | Wahl |
|---|---|
| Dokumentarten | Alles unter Rechnungsunterlagen/Invoice inkl. Marketplace, sofern echte Rechnung |
| Filter „echt“ | Strikt nach Amazon-Bezeichnung (Rechnung / Invoice / Tax Invoice); Antwort muss `%PDF` sein; Echtheit nicht per PDF-Text |
| Mehrere PDFs | Je PDF ein Dateiname aus dem ersten Produkt dieser Rechnung (nach Download per `PDF():text()`) |
| Abrufweg | Metadaten beim Umsatzabruf sammeln; PDFs nur über Dokumentenabruf |
| Datum im Namen | Primär HTML/Link-Metadaten; sonst Bestelldatum; nach Download ggf. Rechnungsdatum aus PDF-Text |
| Sammel-PDF | Mehrere Rechnungsnummern in einer Datei (Business) → Seiten splitten, je `documentId` zuordnen |
| Konten | Privat und Business, soweit die Oberfläche Rechnungs-PDFs anbietet |
| Einstellungen | Kontonotizen `invoiceAccounts`, `invoiceFiltersMonths` |

## Architektur

Neue Invoice-Schicht in derselben Lua-Datei (MoneyMoney verlangt eine Datei):

1. **Discovery** in der bestehenden Detail-Pipeline (Privat-HTML + Business-Details): nur Links/Einträge mit klarer Rechnung-/Invoice-/Tax-Invoice-Bezeichnung; Metadaten → `LocalStorage.invoiceDocuments` (pro Login-Schlüssel, analog anderer Login-State-Keys).
2. **Abruf** über `GetAvailableStatements` / `GetStatement` / `FetchStatements`: unbekannte IDs laden; Antwort nur bei `%PDF` (bzw. MIME PDF) akzeptieren.
3. **Dateiname:** `YYYYMMDD` = Rechnungsdatum aus HTML, sonst Bestelldatum; nach erfolgreichem Download ggf. Rechnungsdatum und Produkt aus `PDF():text()` (kein OCR). `Produkt` = erster Artikel dieser Rechnung/PDF, dateisicher gekürzt; Endung `.pdf`.
4. **Identifier:** bevorzugt stabile Amazon-Dokument-/Download-ID; fehlt sie, `orderCode` + normalisierte Download-URL (Pfad ohne volatile Query-Parameter). Damit verhindert `knownIdentifiers` Doppel-Downloads.
5. **Sammel-PDF:** Enthält der Download mehrere `Rechnungsnummer`n, Seiten anhand „Seite X von Y“ der jeweiligen Nummer zuordnen und per `/Kids`-Rewrite trennen.

Kein PDF-Download im Kontenrundruf. Keine stillen Fallbacks auf Lieferscheine oder Versandbelege.

## Komponenten und Datenfluss

| Einheit | Aufgabe | Abhängigkeit |
|---|---|---|
| `extractInvoiceCandidates(html, orderCtx)` | XPath/Regex auf Rechnungs-UI; Filter nach Label | Bestellkontext (orderCode, orderDate, account, Produkte) |
| `normalizeInvoiceMeta(candidate)` | Identifier, Datum (`YYYYMMDD`), Produktkurzname, sichere URL | nur amazon.de-Hosts/Pfade |
| `rememberInvoiceDocuments(metas)` | Merge in `LocalStorage.invoiceDocuments` | Login-State / Konto-Schlüssel |
| `GetAvailableStatements` | Liste aus Cache seit `since`, ohne Netzwerk-PDF | LocalStorage + Einstellungen |
| `GetStatement` | PDF per Connection laden + `%PDF`-Check | Session-Cookies |
| `FetchStatements` | Unbekannte IDs → PDF + `filename`/`name`/`creationDate` | GetAvailableStatements + GetStatement |

Ablauf:

1. `RefreshAccount` → Detailseite → `extractInvoiceCandidates` → `rememberInvoiceDocuments` (unter Beachtung der Einstellungen).
2. Nutzer startet Dokumente abrufen → `FetchStatements(accounts, knownIdentifiers)`.
3. Pro neuem Eintrag: `GetStatement` → PDF oder expliziter Fehler/Skip.
4. MoneyMoney speichert mit `filename = "YYYYMMDD Produkt.pdf"`.

Produktname: Discovery zunächst aus der Positionsliste; beim Abruf aus dem PDF-Text (erste Beschreibung vor `ASIN:`, ggf. nur der Abschnitt der `documentId`). Dateisystem-unsichere Zeichen ersetzen; max. 60 Zeichen; leer → `Bestellung-<orderCode>`.

## Einstellungen (Kontonotizen)

Passend zu bestehenden Schlüsseln (`scanFiltersMonths`, `ledgerMode`) und Code-Vokabular (`personal` / `business`):

| Schlüssel | Werte | Default | Bedeutung |
|---|---|---|---|
| `invoiceAccounts` | `all` \| `personal` \| `business` | `all` | Welche Kontoarten Rechnungen entdecken und abrufen |
| `invoiceFiltersMonths` | Ganzzahl ≥ 0 | `0` | Altersfenster in Monaten für Discovery und Abruf; `0` = kein Extra-Limit |

Logik:

- Discovery und `FetchStatements` beachten beide Schlüssel.
- Datum fürs Fenster: Rechnungsdatum aus HTML, sonst Bestelldatum (wie beim Dateinamen).
- `invoiceAccounts=personal` → keine Business-Rechnungen (und umgekehrt).
- Unabhängig von `scanFiltersMonths` (Umsatz-Harvest), damit Rechnungen enger begrenzt werden können als Umsätze.
- Fehlender Schlüssel → Default. Ungültiger Wert → expliziter Fehler bzw. klare Warnung, kein stilles Fallback mitten im Lauf.

## Fehlerbehandlung

- Kein Rechnungs-Link / kein passendes Label → nichts speichern (kein Dummy).
- Fremder Host oder unerlaubter Pfad → verwerfen.
- Download liefert HTML/Login/Captcha oder keinen `%PDF`-Kopf → nicht als Dokument zurückgeben; Eintrag fehlgeschlagen markieren oder beim nächsten Abruf erneut versuchen (kein stilles „Erfolg“).
- Fehlendes Rechnungsdatum → Bestelldatum; fehlt auch das → Eintrag nicht anbieten (kein erfundenes Datum).
- Leerer Produktname → `Bestellung-<orderCode>`.
- Bereits in `knownIdentifiers` → überspringen.
- Business- und Privat-Konten: Dokument dem passenden `account` aus dem `FetchStatements`-Parameter zuordnen.
- Einstellungen außerhalb des Fensters oder der Kontoart → weder entdecken noch abrufen.

## Tests

Offline-Harness erweitern (analog BoA/Presidential):

- Label-Filter: Rechnung/Invoice/Tax Invoice ok; Lieferschein/Versandbeleg/„Summary“ verworfen.
- Datums- und Dateinamensregeln (`YYYYMMDD Produkt.pdf`, Sanitizing, Fallback).
- Identifier-Stabilität und Deduplizierung.
- URL-Allowlist / Lookalike-Hosts.
- `%PDF`-Akzeptanz vs. HTML-Ablehnung.
- `invoiceAccounts` und `invoiceFiltersMonths` (Filter bei Discovery und Abruf).
- `GetAvailableStatements` / `FetchStatements` mit Fixture-HTML und Stub-Connection.

## Abgrenzung

- Kein PDF-Text für Echtheit (Label + `%PDF` bleiben maßgeblich); PDF-Text nur für Dateiname und Sammel-PDF-Split.
- Kein OCR.
- Kein Download im Kontenrundruf.
- Keine Änderungen an der Browser-Helper-Extension.
- Kein Sammel-ZIP-Sonderweg außer dem, was MoneyMoney aus `pdf` bereits unterstützt.
