# Amazon — MoneyMoney-Erweiterung

Bestellungen von amazon.de als Umsätze in MoneyMoney — und Rechnungs-PDFs
über *Dokumente abrufen* (Privat und Amazon Business).

Version: **2.29**

Repository: https://github.com/rosch100/Amazon-MoneyMoney

Gemeinsame Infos: https://github.com/rosch100/moneymoney-extensions

Fork von [Michael Beutling](https://github.com/Michael-Beutling/Amazon-MoneyMoney).

## Installation

Dateiname: **`amazon-bestellungen.lua`**. Der Name `amazon-orders.lua` ist durch
die Erweiterung von Michael Beutling belegt; alle Erweiterungen liegen im selben
Download-Verzeichnis.

Aus diesem Repository (unsigniert, Version 2.29, Signatur ausstehend):
[amazon-bestellungen.lua](https://raw.githubusercontent.com/rosch100/Amazon-MoneyMoney/master/amazon-bestellungen.lua)

Unter demselben Dateinamen bietet die Website weiterhin die signierte Version
**2.09** an.

Datei nach
`~/Library/Containers/com.moneymoney-app.retail/Data/Library/Application Support/MoneyMoney/Extensions`
kopieren oder im Klon `./link_ext.sh` ausführen.

Für unsignierte Plugins: MoneyMoney-Beta verwenden und die Signaturprüfung unter
*MoneyMoney → Einstellungen → Erweiterungen* ausschalten.

### Bot-Prüfung, Passwort und Bestätigungscode

Amazon kann vor dem Login eine Bot-Prüfung (AWS WAF / Captcha) verlangen.
MoneyMoney zeigt dafür möglichst den Dialog „Amazon Bot-Prüfung“. Das ist weder
der Passwort-Dialog noch die Abfrage eines Bestätigungscodes (OTP).

Fehlt die Captcha-Anzeige, schlägt sie fehl oder läuft der Abruf ohne Dialog:
Es erscheint eine Bot-Prüfung-Meldung, nicht „Passwort falsch“. Dann im Browser
bei amazon.de anmelden, mit dem MoneyMoney-Helper Cookies kopieren und
`COOKIE:…` als Passwort eintragen (siehe unten). Ein Browser auf demselben Mac
teilt die Session nicht von allein mit MoneyMoney.

## Einrichten

*Konto hinzufügen* → *Andere* → *Amazon Bestellungen*.

Benutzername: Amazon-E-Mail. Passwort: Amazon-Passwort oder Cookie-Import
`COOKIE:…`. Mehrere Amazon-Konten: jeweils einen eigenen Bankzugang mit eigener
E-Mail anlegen.

Sind Privat- und Firmenkonto vorhanden, erscheinen das Gesamtkonto
„Amazon (Privat + Geschäftlich)“ und beide Einzelkonten. Das Gesamtkonto enthält
dieselben Bestellungen wie beide Einzelkonten zusammen. Entweder das Gesamtkonto
oder die Einzelkonten wählen — sonst werden dieselben Bestellungen mehrfach
geführt. Kontoart *Sonstige* belassen.

Alte Zugänge mit anderem Service-Namen oder alten Kontonummern löschen und neu
anlegen; sie werden nicht mehr aktualisiert.

## Cookie-Import

Wenn Benutzername und Passwort an der Bot-Prüfung scheitern, die Browser-Session
übernehmen (wie im
[Hub — Cookie-Import](https://github.com/rosch100/moneymoney-extensions#cookie-import)):

1. Im Browser bei [amazon.de](https://www.amazon.de) anmelden (Bot-Prüfung und
   Zwei-Faktor-Anmeldung erledigen).
2. Mit der
   [MoneyMoney-Helper-Erweiterung](https://github.com/rosch100/moneymoney-extensions/tree/main/browser-extension)
   die Cookies kopieren. Alternativ den Cookie-Header mit einem Editor wie
   [Cookie-Editor](https://cookie-editor.com/) exportieren und daraus
   `COOKIE:session-id=…; at-acbde=…; …` bilden.
3. In MoneyMoney als Passwort einfügen; E-Mail unverändert lassen.
4. Zugang aktualisieren. Der Passwort-Login entfällt; die Session kommt aus den
   Cookies.

Erforderlich: `session-id` und ein Auth-Cookie (`at-acbde` / `at-main` bzw.
`sess-at-acbde` / `sess-at-main`). Bei abgelaufenen Cookies neu exportieren.
Cookie-Strings niemals in Issues posten.

## Nutzung

Den Zugang mehrfach aktualisieren, bis nichts Offenes mehr gemeldet wird. Der
erste vollständige Import kann mehrere Aktualisierungen brauchen.

Die Kontonotiz `scanFiltersMonths` begrenzt auch den Erstimport. Beispiel: `6`
für die letzten sechs Monate, `0` für alle Zeiträume. Bei Geschäftskonten gilt
die Grenze für Business Analytics und ergänzende Jahresfilter. Amazon bietet in
der Bestellliste nur ganze Kalenderjahre an; ein gewähltes Jahr kann deshalb
auch ältere Bestellungen enthalten. Deren Datum wird in den Bestelldetails
geprüft; Umsätze außerhalb des Fensters werden nicht ausgegeben.

Bestellungen außerhalb des Fensters werden übersprungen, auch wenn später
Erstattungen hinzukommen. Verkleinert man das Fenster später, werden bereits
ausgegebene Bestellungen außerhalb des neuen Fensters nicht mehr aktualisiert.

Die Bestellnummer steht unter Referenz, nicht in der Titelzeile. Käufe,
Erstattungen und Rückgaben erscheinen als Umsätze.

Bei Teilrückgaben (manche Artikel behalten, andere zurückgegeben) erscheinen
standardmäßig nur die behaltenen Artikel: Der zurückgegebene Artikel wird nicht
als Kauf gebucht und seine Erstattung nicht zusätzlich gutgeschrieben;
einbehaltene Rücksendekosten erscheinen als eigene Zeile. Mit
`keepStorno=true` erscheinen Kauf und Erstattung dagegen getrennt
(siehe [Konto-Notizen](#konto-notizen)).

Versandkosten, die Amazon (zum Beispiel über Prime) übernimmt, werden
unterdrückt, wenn eine negative Gutschein- oder Aktionsgutschrift einer
positiven Versandposition derselben Bestellung betragsgleich entspricht (netto
oder brutto bei 19 % bzw. 7 % MwSt.). Das gilt auch bei Rücksendungen. Andere
Warenkorb-Gutscheine bleiben ohne Rückgabe erhalten; in Bestellungen mit
Rückgabe werden nicht passend gepaarte Gutscheine und Rabatte nicht gebucht.

### Rechnungen (Dokumente)

Neben den Umsätzen kann die Erweiterung echte Rechnungs-PDFs von Amazon laden.
In MoneyMoney: Konto → **Dokumente abrufen** (`FetchStatements`). Beim ersten
Lauf werden alle noch unbekannten Rechnungen im Fenster `invoiceFiltersMonths`
geholt; später nur neue.

#### So abrufen

1. Zugang mindestens einmal **aktualisieren**, damit Bestellungen im Cache sind
   (wichtig für Privat-Rechnungen und Produktnamen).
2. Das gewünschte Konto wählen (Gesamt-, Privat- oder Geschäftskonto).
3. **Dokumente abrufen** starten.

Steuerung in den Kontonotizen:

| Feld | Standard | Wirkung |
|------|----------|---------|
| `invoiceAccounts` | `all` | `all`, `personal` oder `business` |
| `invoiceFiltersMonths` | `0` | Altersfenster in Monaten; `0` = kein Extra-Limit |

`invoiceFiltersMonths` ist unabhängig von `scanFiltersMonths` (Umsatzimport).

#### Quellen

| Kontoart | Quelle |
|----------|--------|
| Privat | Beim Dokumentenabruf: Bestell-Popover → `/documents/download/…/invoice.pdf` (nicht im Umsatzabruf) |
| Geschäftlich | Rechnungsportal `/b2b/invoices` (Liste per API, PDF per Download-Link) |

Geschäftlich werden derzeit nur Rechnungen mit Status **„Beim Kauf bezahlt“**
abgerufen (Portal-Standardfilter). Kauf auf Rechnung und andere Status fehlen
noch. Privat und digital: Bestellungen, deren Detailseite Amazon nicht laden
kann, werden übersprungen (sonst bricht MoneyMoney mit *Bad Request* /
*Forbidden* ab).

#### Dateiname und Inhalt

- Nur echte Rechnungen. Druckübersichten und „Rechnung anfordern“ entfallen.
- Dateiname: `YYYYMMDD Produkt.pdf` (Rechnungsdatum, sonst Bestelldatum).
- Produktname aus dem PDF-Text (kein OCR), damit Teilbestellungen mit mehreren
  Rechnungen unterscheidbar bleiben.
- Enthält eine PDF-Datei mehrere Rechnungsnummern (häufig Geschäftskonto), wird
  sie anhand der Rechnungsnummer geteilt.

Nach dem Umsatzabruf bleibt die Amazon-Session über Cookies erhalten (kein
Remote-Logout), damit der Dokumentenabruf noch funktioniert.

#### Hinweise

- Gesamtkonto: Rechnungen von Privat und Geschäftlich, sofern
  `invoiceAccounts` das zulässt.
- Bekannte Dokumente speichert MoneyMoney über die Rechnungs-Kennung; ein
  erneuter Abruf lädt sie nicht noch einmal.
- Schlägt der Portalabruf fehl (zum Beispiel falsche Session), meldet das
  Protokollfenster den Grund; bei `debug=true` mehr Details (danach wieder
  entfernen).

### Buchungsarten

Die Kontonotiz `ledgerMode` steuert, wie Käufe und Erstattungen gebucht werden.
Eintrag unter **Konto → Einstellungen → Notizen**. Standard: `normal`.

| Wert | Wirkung |
|------|---------|
| `normal` | Käufe als Ausgaben, Erstattungen als Einnahmen. Keine Ausgleichsbuchungen. |
| `inverse` | Umgekehrt: Käufe als Einnahmen, Erstattungen als Ausgaben. |
| `mix` | Je Bestellung und Buchungstag eine Gegenbuchung. |
| `monthly` | Je Monat eine Sammelbuchung als Ausgleich. |
| `yearly` | Je Jahr eine Sammelbuchung als Ausgleich. |

Beim Dialog „Konten einrichten“ werden noch keine Umsätze geladen. Gebucht wird
erst beim folgenden Abruf. Steht `ledgerMode` dann schon auf `mix`, `monthly`
oder `yearly`, entstehen die Ausgleichsbuchungen mit.

#### Modus wechseln

Von `normal` nach `mix`, `monthly` oder `yearly`: Der nächste Abruf erzeugt die
fehlenden Ausgleichsbuchungen. Vorhandene Umsätze und ihre Kategorien bleiben.
Löschen oder `resetCache` sind dafür nicht nötig. Fehlen lokal gespeicherte
Bestellumsätze (sehr alte Importe), kann der Nachlauf die betroffenen
Bestellungen nicht ausgleichen — dann neu importieren.

Von `mix` nach `monthly` oder `yearly`: Der nächste Abruf erzeugt die
Perioden-Sammelbuchungen aus den Bestellumsätzen (Mix-Gegenbuchungen zählen
nicht mit). Alte Mix-Gegenbuchungen in MoneyMoney bei Bedarf manuell löschen,
sonst stehen beide Ausgleichsarten nebeneinander.

Von `monthly` oder `yearly` nach `mix` (auch nach früherem `mix`): Der nächste
Abruf erzeugt nur die noch fehlenden Mix-Gegenbuchungen. Im Bestellcache
bleiben frühere Mix-Zeilen erhalten, solange MoneyMoney sie noch kennt — so
entstehen keine falschen Zusatzausgleiche. Gelöschte Mix-IDs entfernt der
Abruf aus dem Cache und stellt sie wieder her. Alte Perioden-Sammelbuchungen
in MoneyMoney bei Bedarf manuell löschen, sonst stehen beide Ausgleichsarten
nebeneinander.

Von `mix`, `monthly` oder `yearly` zurück nach `normal`: Es entstehen keine
neuen Ausgleichsbuchungen. Neue Käufe und Erstattungen werden wieder wie bei
`normal` gebucht. Bereits vorhandene Ausgleichsbuchungen in MoneyMoney bleiben
stehen; bei Bedarf manuell löschen.

Zwischen `monthly` und `yearly` (beide Richtungen): Der nächste Abruf erzeugt die
fehlenden Sammelbuchungen der neuen Periode (`resetCache` ist dafür nicht nötig).
Alte Sammelbuchungen der anderen Periode bleiben in MoneyMoney stehen — unerwünschte
manuell löschen, sonst stehen Monats- und Jahresausgleiche nebeneinander.

Zwischen `normal` und `inverse`: Betroffene Umsätze in MoneyMoney löschen,
danach `resetCache` auf einen neuen Wert setzen und das Konto mehrfach
aktualisieren, bis der Hinweis zum Erstimport verschwindet. Sonst bleiben alte
Zeilen mit dem anderen Vorzeichen stehen. `resetCache` allein löscht keine
Umsätze in MoneyMoney.

#### Hinweise zu `monthly` und `yearly`

Identische Zeilen (gleicher Buchungstag, Betrag, Name, Verwendungszweck) zählen
nur einmal. Bei Saldo null entsteht keine Sammelbuchung. Buchungstag ist das
Periodenende, höchstens heute.

Kommt später im gleichen Monat oder Jahr ein neuer Umsatz hinzu, entsteht eine
weitere Sammelbuchung nur für diesen Teil. Der Saldo bleibt ausgeglichen.

`resyncDeletedTransactions` stellt gelöschte Sammelbuchungen nicht wieder her.
Ein normaler Abruf erzeugt sie auch nicht erneut, sobald die Umsätze einmal als
ausgeglichen vermerkt sind. Zum Neuaufbau: unerwünschte Sammelbuchungen löschen,
`resetCache` setzen und die Historie neu einlesen.

`resetCache` ohne vorheriges Löschen der alten Sammelbuchungen ist ungeeignet:
Ähnliche Umsätze können zusammengefasst werden, und neben einer alten
Sammelbuchung kann eine neue mit anderer Kennung entstehen.

## Umlaute und gelöschte Umsätze

Eine normale Aktualisierung ändert bereits gebuchte Zeilen nicht. Titel aus
Bestellungen bis etwa 2015, die als `WÃ¤rme` oder `weiÃŸ` dastehen, werden erst
beim erneuten Aufbau der Umsatzzeile korrigiert.

Dazu `resetCache` in den Kontonotizen auf einen neuen Wert setzen und das Konto
mehrfach aktualisieren, bis der Hinweis zum Erstimport verschwindet. Die ganze
Bestellhistorie wird neu gelesen; vorhandene Umsätze bleiben, gelöschte können
wiederkommen. Zu Sammelbuchungen siehe [Buchungsarten](#buchungsarten).

## Falsche Beträge oder Texte korrigieren

Eine Aktualisierung ändert bereits gebuchte Beträge und Texte nicht. Werden
Zeilen durch einen Fehler oder ein Update falsch gebucht (zum Beispiel ein
Nettobetrag statt des Bruttobetrags bei einer Gutschrift, oder ein alter
Buchungstext), gibt es zwei Wege:

**Neu einlesen (empfohlen):**

1. In MoneyMoney alle Umsätze löschen, deren Text oder Betrag sich beim
   Neuimport ändert. Ändert sich der Text einer ganzen Zeilenart (zum
   Beispiel aller Gutschriften), alle Zeilen mit dem alten Text löschen —
   nicht nur die falsch berechneten. Sonst werden stehen gebliebene alte
   Zeilen wegen der neuen Kennung nicht wiedererkannt und erscheinen
   doppelt.
2. `resetCache` in den Kontonotizen auf einen neuen Wert setzen und das
   Konto mehrfach aktualisieren, bis der Hinweis zum Erstimport
   verschwindet. Unveränderte Umsätze werden wiedererkannt und bleiben
   stehen; gelöschte kommen mit den korrigierten Werten zurück. Bei
   `monthly` und `yearly` vorher auch die alten Sammelbuchungen löschen
   (siehe [Buchungsarten](#buchungsarten)).
3. Nach einem Wechsel zu einer älteren Version die mit der neueren Version
   importierten Zeilen vorher löschen, bevor die Historie neu eingelesen
   wird.

**Einzelne Zeile von Hand korrigieren:**

Betrag und Text direkt in MoneyMoney ändern. Das ist nur eine Notlösung:
Der Cache der Erweiterung behält den alten Wert. Die Handkorrektur nicht
mit einem späteren Neuimport kombinieren (sonst Dublette), und nach dem
Löschen der Zeile käme der alte Wert zurück.
`resyncDeletedTransactions` korrigiert Beträge und Texte nicht — es sendet
nur gespeicherte Werte erneut.

## Konto-Notizen

Schlüssel und Wert unter **Konto → Einstellungen → Notizen**. Die ersten sieben
Felder bietet MoneyMoney beim Anlegen an; weitere nur, wenn sie manuell
eingetragen sind. Leere Werte behalten den Standard. Einzig erlaubter Alias:
`blackListOrders` für `blacklistOrders`.

| Feld | Standard | Wirkung |
|------|----------|---------|
| `resetCache` | leer | Import-Cache löschen und Historie neu aufbauen. Nur bei neuem, nichtleerem Wert. Löscht keine Umsätze in MoneyMoney. |
| `blacklistOrders` | leer | Bestellnummern (kommagetrennt), die nicht als Umsätze ausgegeben werden. |
| `rescanOrder` | leer | Eine bekannte Bestellnummer, deren Details bei jedem Abruf neu geladen werden. Danach leeren. |
| `keepStorno` | `false` | Standard: zurückgegebene Artikel erscheinen nicht als Käufe (Teilrückgabe: nur behaltene Artikel). Nur `true`: Käufe und Erstattungen getrennt behalten, auch bei voller Rückgabe. |
| `nameMaxLength` | `0` | Maximale Titellänge in Zeichen. `0` = unbegrenzt. |
| `resyncDeletedTransactions` | leer | Gespeicherte Umsätze dieses Kontos erneut anbieten. Je Wiederholung neuer, nichtleerer Wert. |
| `ledgerMode` | `normal` | Buchungsart. Siehe [Buchungsarten](#buchungsarten). |
| `limitOrders` | `250` | Obergrenze neuer Bestellungen und Detailseiten pro Abruf. |
| `scanFiltersMonths` | `0` | Altersfenster der Listenfilter in Monaten. Jahresfilter können ältere Bestellungen enthalten. `0` = alle Zeiträume. |
| `invoiceAccounts` | `all` | Rechnungs-PDFs: `all`, `personal` oder `business`. |
| `invoiceFiltersMonths` | `0` | Altersfenster für Rechnungen in Monaten (`0` = kein Extra-Limit). Unabhängig von `scanFiltersMonths`. |
| `cookieLanguage` | leer | Sprache der Amazon-Seiten, z. B. `de-DE` oder `en-GB`. Leer = `de-DE`. Cookie `lc-acbde` mit Unterstrich (`de_DE`). |
| `orderDetailsUrl` | `/your-orders/order-details?orderID=` | Pfadpräfix der Bestelldetails; Bestellnummer wird angehängt. |
| `debug` | `false` | `true` schreibt Details ins Protokollfenster (Fenster → Protokollfenster). Kann Bestellnummern, Links und Notizwerte enthalten. Nur zur Fehlersuche, danach entfernen. |

Bereits bekannte Umsätze ordnet MoneyMoney über `transactionId` zu. Zusätzlich
fasst MoneyMoney ähnliche Zeilen nach Buchungstag, Betrag, Name und
Verwendungszweck zusammen. Wurden Zeilen so zusammengefasst, die betroffenen
Umsätze löschen und mit neuem `resetCache`-Wert neu einlesen. Bei `monthly` und
`yearly` vorher auch alte Sammelbuchungen löschen, sonst können neue neben den
alten stehen.

## Fehler melden

Issues über GitHub:
[Neues Issue](https://github.com/rosch100/Amazon-MoneyMoney/issues/new/choose).
Keine MoneyMoney-Logdateien anhängen; Details gehören ins Bug-Formular.

1. In den Kontonotizen `debug` auf `true` setzen.
2. Abruf wiederholen, bis der Fehler erscheint.
3. Im Protokollfenster die relevanten Zeilen kopieren und redigieren:
   Bestellnummern, Namen, Adressen, Links und Notizwerte entfernen. Keine
   Cookies.
4. Zeilen ins Bug-Formular einfügen und `debug` wieder entfernen.

## Haftung

Keine Haftung für Schäden durch fehlerhafte oder unvollständige Buchungen.
Umsätze vor der Übernahme in die Buchführung prüfen.

## Lizenz

MIT — siehe [LICENSE](LICENSE).
