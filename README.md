# Presidential Bank — MoneyMoney-Erweiterung

Konten und Umsätze der Presidential Bank in MoneyMoney.

Version: **1.10**
Repository: https://github.com/rosch100/Presidential-Bank-MoneyMoney
Gemeinsame Infos: https://github.com/rosch100/moneymoney-extensions

## Installation

Website-Download (signiert, Version **1.10**):
[moneymoney.app/extensions](https://moneymoney.app/extensions/)

Aus diesem Repository (unsigniert, Version **1.10**, neuerer Code mit Kontoauszügen,
Signatur ausstehend):
[Presidential Bank.lua](https://raw.githubusercontent.com/rosch100/Presidential-Bank-MoneyMoney/main/Presidential%20Bank.lua)

Datei nach
`~/Library/Containers/com.moneymoney-app.retail/Data/Library/Application Support/MoneyMoney/Extensions`
kopieren, oder im Klon `./link_ext.sh` ausführen.

Entwicklungs-Plugins ohne gültige Signatur: MoneyMoney-**Beta**, Signaturprüfung unter
*MoneyMoney → Einstellungen → Erweiterungen* ausschalten.

## Einrichten

*Konto hinzufügen* → *Andere* → **Presidential Bank**.

Benutzername und Passwort des Online-Bankings; bei Nachfrage den MFA-Code
eingeben. Optional Cookie-Import (`COOKIE:…`) —
[Hub — Cookie-Import](https://github.com/rosch100/moneymoney-extensions#cookie-import-beta-extensions).

## Nutzung

Nach dem Einrichten den Zugang aktualisieren. Wurde das Gerät einmal freigeschaltet,
ist beim nächsten Start oft kein neuer Code nötig.

## Kontoauszüge

Die Extension stellt Kontoauszüge über die Kontoauszugsfunktion von MoneyMoney
bereit. Dafür wird die Presidential-Bank-Statement-Seite nach der Anmeldung
über eine geschützte SAML-Verbindung geöffnet. Die Auszüge werden als PDF
angeboten; der Abruf berücksichtigt den im Konto gespeicherten Zeitraum.

## Fehler & Ideen

Issues bitte über GitHub melden:
[Neues Issue](https://github.com/rosch100/Presidential-Bank-MoneyMoney/issues/new/choose).
Keine MoneyMoney-Logdateien anhängen — Details stehen im Bug-Formular.

## Buy me a coffee

Gefällt dir diese Erweiterung? Dann lade mich gerne auf einen Kaffee ein! ☕ Deine Unterstützung hilft mir dabei, weiter an coolen Features zu arbeiten.

[![Buy Me A Coffee](https://img.buymeacoffee.com/button-api/?text=Buy%20me%20a%20coffee&emoji=&slug=rosch100&button_colour=FFDD00&font_colour=000000&font_family=Cookie&outline_colour=000000&coffee_colour=ffffff)](https://buymeacoffee.com/rosch100)

## Lizenz

MIT — siehe [LICENSE](LICENSE).
