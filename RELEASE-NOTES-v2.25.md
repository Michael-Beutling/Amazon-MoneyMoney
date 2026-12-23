# Amazon Bestellungen 2.25

Unsignierte aktuelle Version: Digitale Bestellungen (z. B. Prime Video)
werden mit Kauf und Erstattung korrekt gebucht.

## Änderungen

- Digitale Bestellungen: Die Bestellübersicht digitaler Bestellungen
  beschriftet die Größe anders („Gesamtbetrag für diese Bestellung“
  statt „Gesamtsumme“, „Gesamterstattungsbetrag“ statt „Summe der
  Erstattung“ — mit kleinem „e“). Die Erweiterung suchte bisher die
  Schreibweise mit großem „E“ und übersah dadurch die
  Erstattungszeile (Beispiel D01-3152448-3202205, „Dune: Part Two“,
  17,99 €, am selben Tag vollständig erstattet): Gebucht wurde nur
  der Kauf über −17,99 €, die Erstattung fehlte. Jetzt werden beide
  Schreibweisen erkannt, und die Brutto-Summe digitaler Seiten dient
  als Bestellsumme. Wie bei physischen Bestellungen gilt: Im
  Normalmodus hebt sich eine vollständige Rückgabe zu null auf und
  erscheint nicht; mit `keepStorno` erscheinen Kauf und Erstattung
  mit dem Produkttitel.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.25 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits erzeugte Buchungen zu digitalen Bestellungen korrigiert
   die Erweiterung nicht von selbst. Für digitale Bestellungen, deren
   Erstattung fehlt oder deren Betrag falsch ist, die zugehörigen
   Buchungen in MoneyMoney löschen, danach `resetCache` in den
   Kontonotizen auf einen neuen Wert setzen und die Historie neu
   einlesen.
4. Erwartung am Beispiel D01-3152448-3202205: Nach dem Löschen der
   Kaufbuchung (−17,99 € vom 21.04.2024) und dem Neueinlesen erscheint
   die Bestellung im Normalmodus nicht mehr (Kauf und Erstattung
   heben sich auf).
