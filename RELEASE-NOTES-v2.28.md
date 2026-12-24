# Amazon Bestellungen 2.28

Unsignierte aktuelle Version: Bei Teilrückgaben ohne
Rückgabe-Pop-Links (Firmenkonten und ältere Seiten) schränkt der
Rücksendungs-Statuslink der jeweiligen Sendung die Suche nach dem
zurückgegebenen Artikel ein; die beiden behaltenen Artikel werden
nicht mehr fälschlich als Rückgabe verbucht.

## Änderungen

- Die Teilrückgabe-Heuristik für Bestellungen ohne Pop-Links
  (geleerte Rückgabe-Berechtigungsblöcke, seit 2.27) wählte den
  zurückgegebenen Artikel allein nach der Nähe der Summe zur
  Erstattung. Liegt der Rücksendungs-Statuslink („Status der
  Rücksendung/Erstattung“, `/spr/returns/prep`) nur in der
  Sendung des zurückgegebenen Artikels, wird die Kandidatenliste
  jetzt auf diese Sendung beschränkt; Artikel anderer Sendungen
  mit abgelaufener Rückgabefrist scheiden aus. Bestellungen ohne
  Versandcontainer bleiben unbeeinflusst. Beispiel:
  305-5686988-3710730 (suptek-Monitorhalterung 22,89 € und
  Philips-Monitor 222,94 € behalten, Viewsonic-Monitor 309,95 €
  zurückgegeben; Erstattung 260,46 €). Bisher waren fälschlich
  die beiden behaltenen Artikel als Rückgabe verbucht, der
  zurückgegebene Monitor erschien als Kauf und die Differenz
  von 14,63 € als Gutschrift auf der Monitorhalterung. Jetzt
  erscheinen nur die beiden behaltenen Artikel.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.28 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
3. Bereits erzeugte Buchungen korrigiert die Erweiterung nicht von
   selbst. Am Beispiel 305-5686988-3710730 in MoneyMoney alle
   Buchungen dieser Bestellung löschen, deren Betrag oder Text sich
   beim Neuimport ändert — bei der Buchungsart `normal` die Zeilen
   über −309,95 € (Viewsonic) und +14,63 € (Monitorhalterung), bei
   `mix` auch die Gegenbuchung („Amazon Gegenbuchung“) dieser
   Bestellung, bei `monthly` und `yearly` zusätzlich die alten
   Sammelbuchungen (siehe „Falsche Beträge oder Texte korrigieren“
   in der README). Danach `resetCache` in den Kontonotizen auf
   einen neuen Wert setzen und die Historie neu einlesen.
   Erwartung: nur die beiden behaltenen Artikel (suptek 22,89 €,
   Philips 222,94 €) erscheinen.
