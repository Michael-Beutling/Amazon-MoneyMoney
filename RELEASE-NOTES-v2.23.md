# Amazon Bestellungen 2.23

Unsignierte aktuelle Version: Bestellungen, die Amazon als Ganzes
storniert und nicht berechnet hat, werden zuverlässig nicht gebucht.

## Änderungen

- Unbilled-Storno-Erkennung: Für eine vollständig stornierte Bestellung
  (Beispiel 306-2348144-6009139, Crucial MX500 SSD) schloss die
  Erweiterung aus dem Statusbanner „Storniert … nicht in Rechnung
  gestellt“ bisher nur dann auf „nicht berechnet“, wenn beide
  Textteile im Text desselben Knotens standen. Auf alten
  Bestellseiten steht die Überschrift „Storniert“ in einem eigenen
  Element als der Satz „… wurde dir nicht in Rechnung gestellt“ —
  dann wurde die Bestellung wie einen normalen Kauf gebucht. Beim
  Neueinlesen entstand so eine neue Kaufbuchung für eine nie
  bezahlte Bestellung (hier −189,23 € ohne Kategorie, zusätzlich zur
  alten Buchung aus der Zeit vor der Storno-Behandlung). Die
  Erkennung sucht die beiden Textteile jetzt im gesamten
  Statusbereich der Sendung beziehungsweise im Bannerbereich.
  Teilweise stornierte Bestellungen bleiben unverändert: Nur der
  stornierte Artikel entfällt, die übrigen Artikel werden gebucht.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.23 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits erzeugte Buchungen zu stornierten Bestellungen korrigiert
   die Erweiterung nicht von selbst. Für Bestellungen, die Amazon als
   „Storniert“ und nicht berechnet ausweist, in MoneyMoney **alle**
   zugehörigen Buchungen löschen (auch ältere Kaufbuchungen zu diesen
   Bestellungen — es wurde nie etwas abgebucht), danach `resetCache`
   in den Kontonotizen auf einen neuen Wert setzen und die Historie
   neu einlesen. Die stornierten Bestellungen erscheinen dann nicht
   mehr.
4. Erwartung am Beispiel 306-2348144-6009139: Nach dem Löschen der
   beiden Buchungen (−163,66 € alt und −189,23 € aus dem letzten
   Durchlauf) und dem Neueinlesen erscheint die Bestellung nicht mehr.
