# Amazon Bestellungen 2.27

Unsignierte aktuelle Version: Teilrückgaben im aktuellen
Seitenlayout werden erkannt; der zurückgegebene Artikel wird im
Normalmodus nicht mehr als Kauf gebucht.

## Änderungen

- Teilrückgabe-Erkennung für das aktuelle Seitenlayout ergänzt:
  Der Link zum Rücksendungsstatus („Status der Rücksendung/
  Erstattung“) liegt jetzt in den Versandverbindungen außerhalb
  der Artikelraster und verweist auf `/spr/returns/prep`, sodass
  die bisherige Suche nach einem Statuslink im Artikelraster ins
  Leere lief. Der zurückgegebene Artikel trägt stattdessen im
  Raster einen Pop-Link mit `returnUnitMappingId`; allein dieser
  Link markiert den Artikel nun als zurückgegeben. Ein Pop-Link
  ohne diese Kennung (nur Rückgabeberechtigung) bleibt ein Kauf.
  Beispiele: 303-8830997-9895501 (gemeldet, auf der Live-Seite und
  in den Buchungen geprüft: 26,99 € behalten, 27,19 €
  zurückgegeben und erstattet) und 028-4814939-7918761 (acht
  Artikel, einer mit 14,99 € zurückgegeben). Bisher wurde der
  zurückgegebene Artikel wie ein Kauf gebucht und die Erstattung
  zusätzlich gutgeschrieben; das Paar blieb sichtbar. Jetzt gilt:
  Im Normalmodus (`keepStorno=false`) erscheint nur der behaltene
  Artikel; mit `keepStorno=true` erscheinen Kauf und Erstattung.
- Firmenkonten (Business) zeigen in den Bestelldetails keine
  Pop-Links; dort wird der zurückgegebene Artikel jetzt an seinem
  geleerten Rückgabe-Berechtigungsblock erkannt (behaltene Artikel
  zeigen die Frist „Zeitraum für Rückgabe endet am …“). Um Fehlgriffe
  bei alten Bestellungen zu vermeiden, wird nur dann umklassifiziert,
  wenn die Kandidaten-Summe eindeutig zur Erstattungssumme passt
  (Differenz durch Rabatte/Versand und einbehaltene Rücksendekosten
  bis 4,90 € erklärt); bei Gleichständen bleibt alles wie bisher.
  Beispiele: 303-0995274-7159560 (74,99 € behalten, 49,99 €
  zurückgegeben), 028-1428809-7345914, 028-8846313-9399502 und
  306-9921330-5157127 (drei zurückgegebene Artikel).
- Behaltene Artikel einer Teilrückgabe werden nicht mehr
  unterdrückt, wenn der Rückgabewert höher ist als die Summe der
  behaltenen Artikel (etwa 27,19 € Rückgabe bei 26,99 € behalten
  in 303-8830997-9895501). Die Prüfung, ob noch behaltene Käufe
  vorliegen, vergleicht jetzt mit allen Kaufpositionen statt nur
  mit den behaltenen; zuvor hätte die reine Klassifizierungskorrektur
  die ganze Bestellung verschwinden lassen.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.27 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits erzeugte Buchungen zu teilretournierten Bestellungen
   korrigiert die Erweiterung nicht von selbst. In MoneyMoney
   **alle** zugehörigen Buchungen der Bestellung löschen, danach
   `resetCache` in den Kontonotizen auf einen neuen Wert setzen
   und die Historie neu einlesen.
4. Erwartung an den Beispielen: 303-8830997-9895501 erscheint mit
   nur dem behaltenen Artikel über 26,99 €; 028-4814939-7918761
   ohne den zurückgegebenen Artikel über 14,99 € und ohne dessen
   Erstattung; bei den Business-Beispielen erscheint jeweils nur der
   behaltene Artikel (303-0995274-7159560: 74,99 €). Der Saldo am Beispiel 303-8830997-9895501 bleibt
   −26,99 € wie bisher; die Gutschein-Buchung über 4,05 € wird
   weiterhin nicht erzeugt (bestehende Semantik).
