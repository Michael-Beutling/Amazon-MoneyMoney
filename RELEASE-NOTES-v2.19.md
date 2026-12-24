# Amazon Bestellungen 2.19

Unsignierte aktuelle Version: Passkey-Konten kommen wieder ins Passwort.

## Änderungen

- #45: Auf der Passkey-Seite folgt die Anmeldung dem Link „Gib dein Passwort
  ein“ (`selectedChallengeType=password`) und meldet sich mit dem hinterlegten
  Passwort an, statt mit der versteckten Fehlerbox abzubrechen.
- Versteckte Fehlerboxen (`aok-hidden` oder `display:none` an der Box oder
  einem Vorfahren) gelten nicht mehr als Anmeldefehler.
- Enthält eine Seite bereits ein `signIn`-Formular, wird es direkt genutzt;
  der Passwort-Link wird nicht geöffnet.
- Der Passwort-Wechsel gilt auch für den erzwungenen Neu-Login beim Abruf
  von Bestelldetails. Fehlt ein Passwort, kommt eine klare Meldung.

## Testhinweise

1. MoneyMoney-**Beta**, Signaturprüfung für unsignierte Erweiterungen aus.
2. `amazon-bestellungen.lua` 2.19 verlinken (`./link_ext.sh`).
3. Konto mit eingerichtetem Passkey: Abruf auslösen (E-Mail und Passwort
   in den Kontodaten hinterlegt).
4. Erwartung: Nach der E-Mail geht es weiter zur Passwortprüfung und zur
   gewohnten Anmeldung, ohne „Passkey-Fehler“.
