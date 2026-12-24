# Amazon Bestellungen 2.18

Unsignierte aktuelle Version: Mix-Nachlauf nach Periodenmodus.

## Änderungen

- Mix-Nachlauf entfernt nur Mix-IDs, die MoneyMoney nicht mehr kennt (gelöscht),
  und zwar vor neuen Gegenbuchungen im selben Abruf. Bekannte Mix-Zeilen bleiben
  im Snapshot — Rückwechsel von `monthly`/`yearly` erzeugt keine Doppelausgleiche.
- Ursache zuvor: Cache wirkte ausgeglichen bzw. verwarf bekannte Mix-Zeilen.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.18 verlinken (`./link_ext.sh`).
3. Konto mit früherem `mix`→`monthly`/`yearly`: `ledgerMode=mix` setzen, abrufen.
4. Erwartung: Mix-Gegenbuchungen erscheinen (alte Perioden-Ausgleiche ggf. löschen).
