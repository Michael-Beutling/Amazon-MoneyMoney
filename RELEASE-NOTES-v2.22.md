# Amazon Bestellungen 2.22

Unsignierte aktuelle Version: Gutschrift-Texte werden auch bei
Bestellungen mit mehreren Artikeln aus der Bestellung selbst zugeordnet.

## Änderungen

- Gutschrift-Text bei Mehrartikel-Bestellungen: In 2.21 trugen
  Erstattungen den Produkttitel nur, wenn die Bestellseite einen Artikel
  als zurückgegeben kennzeichnete oder die Bestellung genau einen Artikel
  hatte. Bei älteren Bestellungen mit mehreren Artikeln (zum Beispiel
  028-4814939-7918761) blieb deshalb weiterhin „Erstattung für
  Bestellung …“ stehen. Jetzt wird der Erstattungsbetrag zusätzlich mit
  den Beträgen der Artikel derselben Bestellung abgeglichen: Entspricht
  der Betrag dem Zeilenbetrag (Stückpreis × Menge) eines Artikels — oder,
  bei Rückgabe eines Teils der Menge, dessen Stückpreis —, zeigt die
  Gutschrift den Produkttitel dieses Artikels. Die Zuordnung bleibt
  immer innerhalb der einen Bestellung, die die eindeutige
  Bestellnummer bezeichnet; es wird nie ein Artikel aus einer anderen
  Bestellung verwendet. Tragen zwei Artikel denselben Betrag, werden
  beide Titel genannt. Nur wenn kein Artikel der Bestellung dem Betrag
  entspricht (etwa eine Erstattung für mehrere zurückgegebene Artikel
  zusammen), bleibt es bei der Bezeichnung mit der Bestellnummer.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.22 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits gebuchte Gutschriften mit dem alten Text korrigiert die
   Erweiterung nicht von selbst (das wäre eine Doppelbuchung). Zum
   Korrigieren in MoneyMoney alle Buchungen mit dem Text
   „Erstattung für Bestellung …“ löschen (Kaufbuchungen mit Produkttitel
   können stehen bleiben), danach `resetCache` in den Kontonotizen auf
   einen neuen Wert setzen und die Historie neu einlesen (siehe
   Kontonotizen in der README). Beim Neueinlesen erhalten die
   Gutschriften den zugeordneten Produkttitel; stehen gelassene alte
   Gutschriften würden als neue Buchungen erkannt und doppelt
   erscheinen.
4. Erwartung am Beispiel 028-4814939-7918761: Die Gutschrift über
   14,99 € zeigt den Produkttitel des Artikels dieser Bestellung mit
   14,99 €, nicht mehr die Bestellnummer. Beträge bleiben unverändert.
