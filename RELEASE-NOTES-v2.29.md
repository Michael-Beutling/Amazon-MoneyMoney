# Amazon Bestellungen 2.29

Unsignierte aktuelle Version: Reine interne Umstrukturierung ohne
Verhaltensänderung.

## Änderungen

- Gemeinsame Abläufe der Erstattungs- und MwSt.-Berechnung zu je
  einer Funktion zusammengefasst: Die Iteration über die
  Erstattungssummen-Zeilen der Bestellübersicht und die gerundete
  MwSt.-Berechnung auf Nettobeträge stehen jetzt an einer Stelle,
  statt an mehreren. Die Buchungsergebnisse bleiben unverändert;
  ein Wechsel von 2.28 auf 2.29 ist für bestehende Buchungen
  folgenlos — es muss nichts gelöscht oder neu eingelesen werden.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.29 verlinken (`./link_ext.sh`) oder aus
   dem Release kopieren.
