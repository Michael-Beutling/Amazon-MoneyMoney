# Amazon Bestellungen 2.26

Unsignierte aktuelle Version: Persönliche Storno-Formulierung „nicht
belastet“ wird erkannt; vollständig stornierte Bestellungen werden
nicht mehr als Kauf gebucht.

## Änderungen

- Unbilled-Storno-Erkennung um die Formulierung persönlicher
  Bestellseiten ergänzt: „Deine Artikel wurden storniert. Für diese
  Artikel wurdest du nicht belastet.“ (Beispiele:
  303-8830997-9895501, gemeldet, und 028-4515919-3271503, deren Seite
  diese Formulierung nachweislich trägt). Bisher kannte die
  Erkennung nur die Formulierung der Firmenkonten („…wurde dir nicht
  in Rechnung gestellt“) sowie die englischen Varianten „not billed“
  und „was not charged“. Eine so formulierte, vollständig stornierte
  Bestellung wurde deshalb wie ein normaler Kauf gebucht, obwohl
  Amazon sie nie berechnet hat. Jetzt gilt auch für sie: Im
  Normalmodus (`keepStorno=false`) erscheint sie nicht; mit
  `keepStorno=true` erscheint der Artikel mit einer ausgleichenden
  Storno-Zeile. Bei nur teilweise stornierten Bestellungen wird
  weiterhin nur der betroffene Artikel ausgenommen.
- Die drei bisher getrennten Phrasenlisten (Statusbereich,
  Storno-Bannerstummelseite und Artikelblock) sind zu einer
  gemeinsamen Liste zusammengeführt, damit die Formulierungsklassen
  nicht wieder auseinanderlaufen. Die englische Form „not charged“
  deckt dabei auch „was not charged“ und „were not charged“ ab.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.26 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits erzeugte Buchungen zu stornierten Bestellungen korrigiert
   die Erweiterung nicht von selbst. Für Bestellungen, die Amazon als
   storniert und nicht belastet ausweist, in MoneyMoney **alle**
   zugehörigen Buchungen löschen, danach `resetCache` in den
   Kontonotizen auf einen neuen Wert setzen und die Historie neu
   einlesen. Die stornierten Bestellungen erscheinen dann nicht mehr.
4. Erwartung am Beispiel 303-8830997-9895501: Trägt ihre Seite
   dieselbe Formulierung („nicht belastet“), erscheint die
   Bestellung nach dem Löschen, `resetCache` und dem Neueinlesen im
   Normalmodus nicht mehr.
