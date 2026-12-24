# Amazon Bestellungen 2.16 beta

Unsignierte Testversion: ledgerMode-Nachlauf und Mix-Gegenbuchung pro Kalendertag.

## Änderungen

- Von `mix` nach `monthly`/`yearly`: nächster Abruf erzeugt Perioden-Sammelbuchungen
  (gespeicherte Mix-Gegenbuchungen zählen nicht mit). Alte Mix-Gegenbuchungen in
  MoneyMoney bei Bedarf manuell löschen.
- Mix-Gegenbuchungen netten pro Kalendertag: Gutschein/Extras und Same-Day-
  Erstattungen mit den Positionszeilen.
- Summary-Extras nutzen dieselbe `bookingDate+1`-Basis wie Positionszeilen.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. Diese `amazon-bestellungen.lua` (2.16) in den Extensions-Ordner legen
   (`./link_ext.sh` oder Kopie von
   https://raw.githubusercontent.com/rosch100/Amazon-MoneyMoney/master/amazon-bestellungen.lua).
3. Konto mit bestehenden `mix`-Umsätzen: `ledgerMode=monthly` setzen, abrufen.
4. Erwartung: Monatsausgleiche erscheinen; Gutschein-Bestellungen unter `mix`
   haben eine Gegenbuchung über den Nettowert.

Keine Secrets, vollständigen Bestellnummern oder Logdateien posten — redigierte
Ausschnitte reichen.
