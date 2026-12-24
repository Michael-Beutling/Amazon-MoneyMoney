# Amazon Bestellungen 2.21

Unsignierte aktuelle Version: Gutschriften auf Firmenkonten werden brutto
und mit dem Produkttext gebucht.

## Änderungen

- MWSt bei Gutschriften: Auf Geschäftskonto-Seiten steht die Zeile
  „Summe der Erstattung“ netto, während Artikelpreise und Gesamtsumme
  brutto sind (Beispiel Bestellung 303-7172429-9548350: Kauf −15,09 €,
  Erstattung laut Seite 12,68 € netto). Bisher wurde der Nettobetrag
  unverändert gebucht, sodass Kauf und Gutschrift nicht gleich hoch
  waren. Jetzt wird die Erstattung nur dann um den gesetzlichen
  MwSt-Satz (19 % oder 7 %) auf brutto hochgerechnet, wenn der
  hochgerechnete Betrag centgenau dem Wert der zurückgegebenen Artikel
  oder der Bestellsumme entspricht. Eine Erstattung, die bereits dem
  Bruttowert der zurückgegebenen Artikel entspricht, bleibt immer
  unverändert; ebenso bleiben brutto ausgewiesene Erstattungen mit
  einbehaltenen Rücksendekosten unverändert, solange der
  hochgerechnete Betrag keine bekannte Bruttosumme centgenau trifft.
- Gutschrift-Text: Erstattungen zeigen jetzt denselben Buchungstext wie
  der Kauf (Produkttitel der zurückgegebenen Artikel), statt „Erstattung
  für Bestellung …“ mit der Bestellnummer. Der Text wird bei der
  Auswertung der Bestellseite mit der Gutschrift gespeichert und von
  dort gebucht, sodass Kauf und Gutschrift denselben Text tragen. Die
  Bestellnummer bleibt in der Referenz der Buchung erhalten. Nur wenn sich die zurückgegebenen
  Artikel nicht zuordnen lassen (mehrere Artikel ohne Rückgabekennzeichen),
  bleibt es bei der bisherigen Bezeichnung mit Bestellnummer.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.21 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits gebuchte falsche Gutschriften korrigiert die Erweiterung nicht
   von selbst (das wäre eine Doppelbuchung). Zum Korrigieren in
   MoneyMoney **alle** Buchungen mit dem alten Text „Erstattung für
   Bestellung …“ löschen (Suche nach „Erstattung für Bestellung“;
   Kaufbuchungen mit Produkttitel können stehen bleiben), danach
   `resetCache` in den Kontonotizen auf einen neuen Wert setzen und die
   Historie neu einlesen (siehe Kontonotizen in der README). Wichtig:
   Alle Gutschriften erhalten beim Neueinlesen den neuen Produkttext —
   stehen gelassene alte Gutschriften würden sonst als neue Buchungen
   erkannt und doppelt erscheinen. Bei einer Rückkehr zu einer älteren
   Version entsprechend die mit 2.21 importierten Gutschriften löschen,
   bevor die Historie neu eingelesen wird.
4. Erwartung am Beispiel 303-7172429-9548350: Kauf −15,09 € und
   Gutschrift +15,09 €, beide mit dem Produkttitel als Text. Mit
   Standardeinstellungen (`keepStorno=false`) erscheint eine vollständig
   zurückgegebene Bestellung gar nicht mehr (Kauf und Erstattung heben
   sich auf); ein einbehaltener Rücksendebetrag bleibt als
   „Rücksendekosten“ sichtbar.
