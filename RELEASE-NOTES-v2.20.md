# Amazon Bestellungen 2.20

Unsignierte aktuelle Version: Stornierte Einzelartikel und Rabatte bei
Erstattungen korrekt buchen.

## Änderungen

- #36: Einzeln stornierte und nicht berechnete Artikel werden nicht mehr
  als Kauf gebucht. Sie bleiben nur mit `keepStorno=true` sichtbar und
  werden dort durch die Storno-Zeile ausgeglichen. Bisher konnte ein
  solcher Artikel die übrigen Artikel einer Bestellung mitbuchen, obwohl
  Amazon ihn nie berechnet hat.
- #5: Die Versand-MwSt.-Aufschlagung greift jetzt auch bei mehreren
  Versandzeilen (z. B. Teillieferungen) statt nur bei genau einer Zeile.
- #5: Ein Aktionsrabatt („Werbeaktion“/„Rabatt“) neben einer ausdrücklichen
  Erstattungszeile („Summe der Erstattung“) wird wieder gebucht, statt als
  Rücksendekosten-Anteil verschluckt zu werden. Das gilt auch für
  Teilrückgaben mit Nettobuchung, wenn die Bestellsumme positiv ist.
  „Gutschein eingelöst“-Zeilen auf Rückgabeseiten bleiben wie bisher
  ungebuchte Erstattungsausgleiche; die Nettozeile ohne Erstattungsbetrag
  (Gesamtsumme 0) bleibt unverändert.
- #34: Die Monats-/Jahres-Sammelbuchungen verrechnen Erstattungen der
  Folgeperiode weiterhin korrekt (durch Tests abgesichert, keine
  Verhaltensänderung).

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.20 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Mit Standardeinstellungen (`keepStorno=false`, `ledgerMode=normal`)
   ein Konto abrufen, dessen Bestellung noch nicht importiert ist und bei
   der ein Artikel storniert wurde. Wurde die Bestellung schon importiert,
   die betroffenen Umsätze in MoneyMoney löschen, `resetCache` auf einen
   neuen Wert setzen und die Historie neu einlesen (siehe Kontonotizen
   in der README).
4. Erwartung: Der stornierte Artikel erscheint nicht als Kauf; die
   Buchungen ergeben die von Amazon berechnete Summe. Mit
   `keepStorno=true` erscheint er stattdessen mit einer ausgleichenden
   Storno-Zeile; mit `ledgerMode=mix` kommen die üblichen
   Gegenbuchungen hinzu.
