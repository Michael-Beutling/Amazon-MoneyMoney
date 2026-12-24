# Amazon Bestellungen 2.24

Unsignierte aktuelle Version: Bestellungen, die Amazon als Ganzes
storniert und nicht berechnet hat, werden zuverlässig nicht gebucht.

## Änderungen

- Unbilled-Storno-Erkennung erneut verschärft: Die Auswertung aus
  2.23 suchte die Bannertexte („Storniert“ und „… wurde dir nicht in
  Rechnung gestellt“) über die Textfunktion eines Sammelknotens
  beziehungsweise über Teilbaum-Suchen. Die Textfunktion von
  MoneyMoney liefert für einen Sammelknoten aber nicht den Text des
  ganzen Teilbaums, sodass die Erkennung in MoneyMoney weiterhin
  fehlschlug (Beispiel 305-2781579-5966764 vom 10.07.2025: Zwilling
  Messerblock, Princess Entsafter, Fritz!Repeater — die Bestellung
  wurde als drei Einkäufe über insgesamt −325,62 € gebucht, obwohl
  Amazon sie als „Storniert“ und nicht berechnet ausweist).
  Erstattungen sind nicht betroffen; deren Vorzeichen waren
  unverändert positiv. Die Erkennung sammelt jetzt die Texte der
  einzelnen Elemente im Status- und Bannerbereich und findet beide
  Textteile dadurch unabhängig von der Textfunktion des
  Wirtsprogramms. Teilweise stornierte Bestellungen bleiben
  unverändert: Nur der stornierte Artikel entfällt, die übrigen
  Artikel werden gebucht.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.24 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits erzeugte Buchungen zu stornierten Bestellungen korrigiert
   die Erweiterung nicht von selbst. Für Bestellungen, die Amazon als
   „Storniert“ und nicht berechnet ausweist, in MoneyMoney **alle**
   zugehörigen Buchungen löschen, danach `resetCache` in den
   Kontonotizen auf einen neuen Wert setzen und die Historie neu
   einlesen. Die stornierten Bestellungen erscheinen dann nicht mehr.
4. Erwartung am Beispiel 305-2781579-5966764: Nach dem Löschen der
   drei Buchungen vom 10.07.2025 (−163,80 €, −38,34 € und −123,48 €,
   jeweils ohne Kategorie) und dem Neueinlesen erscheint die
   Bestellung nicht mehr.
