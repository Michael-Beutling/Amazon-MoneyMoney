# Amazon Bestellungen 2.17 beta

Unsignierte Testversion: Perioden-Nachlauf monthly↔yearly ohne resetCache.

## Änderungen

- `periodContraCovered` ist je `ledgerMode` getrennt. Wechsel `monthly`↔`yearly`
  erzeugt die fehlenden Sammelbuchungen beim nächsten Abruf (ohne `resetCache`).
- Alte Sammelbuchungen der anderen Periode in MoneyMoney bei Bedarf manuell
  löschen, sonst stehen beide Ausgleichsarten nebeneinander.
- Legacy-Abdeckung (flach, vor 2.17) wandert nach `monthly`.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.17 verlinken (`./link_ext.sh`).
3. Konto mit Monatsausgleichen: `ledgerMode=yearly` setzen, abrufen.
4. Erwartung: Jahresausgleich(e) erscheinen; Monatsausgleiche ggf. löschen.
