# Signieren, Notarisieren und DMG

Für die Weitergabe außerhalb des Mac App Store wird ein gültiges **Developer ID Application**-Zertifikat mit privatem Schlüssel benötigt. „Apple Development“ ist nur für Entwicklungszwecke geeignet und wird hier nicht als Veröffentlichungssignatur verwendet. Die App läuft ohne App Sandbox; für Hardened Runtime sind keine Ausnahmen oder Debug-Entitlements erforderlich.

## Lokal prüfen

```sh
./build.sh
./package-dmg.sh --preview
```

Das Vorschau-DMG enthält die lokal signierte App, den Programme-Link und eine Installationsanleitung mit einem klaren Vorschauhinweis. Es ist nicht notarisiert und nicht als öffentlicher Release gedacht. Das Skript prüft vor und nach dem schreibgeschützten Einbinden die App-Signatur sowie den ausführbaren Inhalt.

## Developer-ID-Build

Zertifikatnamen anzeigen (in einer Entwicklungs-Sandbox kann der Schlüsselbund nicht vollständig sichtbar sein):

```sh
security find-identity -v -p codesigning
```

```sh
SIGNING_IDENTITY='Developer ID Application: NAME (TEAMID)' ./build.sh
```

Der Build setzt Hardened Runtime und verwendet bei einer Zertifikatsignatur einen sicheren Apple-Zeitstempel. Die Signatur wird vor dem Packen außerhalb von iCloud streng geprüft. Das ZIP enthält die unveränderte, signierte App. Die entpackte Entwicklungskopie unter `build/` kann zusätzliche Finder-Metadaten von iCloud erhalten und wird deshalb nicht als Quelle für DMGs verwendet.

## Notarisierter Release

### Vorhandenen Xcode-Account für die App verwenden

`prepare-xcode-archive.sh` legt aus dem geprüften ZIP ein macOS-App-Archiv im lokalen Xcode-Archivordner an. Im Organizer erscheint die App unter **Archives**. Xcode kann die App über den angemeldeten Apple-Account zur Notarisierung übermitteln. Das wurde für Version 0.6.0 (10) mit `xcodebuild -exportArchive`, Methode `developer-id`, Ziel `upload` und manueller Signatur erfolgreich ausgeführt. Dafür wurden keine Zugangsdaten aus Xcode ausgelesen und keine Passwörter in Skripten gespeichert.

Nach Apples Annahme lässt sich die App im Organizer über **Export Notarized App** oder mit `xcodebuild -exportNotarizedApp -archivePath PFAD -exportPath AUSGABE` exportieren. Das DMG kann anschließend erstellt werden. Für die zusätzliche Notarisierung des DMG und einen vollständig automatischen Ablauf dient das folgende Schlüsselbundprofil.

Für den bereits übermittelten Xcode-Auftrag dieses Projekts speichert `build/xcode-notary-state.plist` Archivpfad und Auftrags-ID. `finish-xcode-release.sh` setzt genau diesen Auftrag mit `NOTARY_PROFILE` und `SIGNING_IDENTITY` fort, ohne die App erneut hochzuladen. Es übernimmt die tatsächlich von Xcode hochgeladene App, heftet deren Ticket an, erstellt und signiert das DMG und reicht dieses einmalig ein. Bereits gespeicherte DMG-Aufträge werden bei erneutem Aufruf fortgesetzt. Kandidaten bleiben bei einem Timeout erhalten. Die Wartezeit je Auftrag ist über `NOTARY_WAIT_TIMEOUT` einstellbar (Standard 20 Minuten).

### Automatischer Ablauf für App und DMG

Ein bestehendes `notarytool`-Schlüsselbundprofil verwenden. Zugangsdaten gehören weder in den Quellcode noch in die Chat-Nachricht. Falls noch keines existiert, interaktiv auf dem eigenen Mac einrichten:

```sh
xcrun notarytool store-credentials 'Evnia-Notary'
```

Das Werkzeug fragt Apple-Account, Team-ID und ein app-spezifisches Passwort ab und speichert die Zugangsdaten im Schlüsselbund. Alternativ können die von Apple unterstützten API-Schlüssel verwendet werden. Der Profilname ist frei wählbar.

```sh
SIGNING_IDENTITY='Developer ID Application: NAME (TEAMID)' \
NOTARY_PROFILE='Evnia-Notary' ./release.sh
```

Der Ablauf prüft den Profilzugriff, baut und signiert die App, übermittelt ihr ZIP an Apple und heftet das angenommene Notarisierungsticket an die App. Erst dann wird das DMG erstellt und ebenfalls signiert, notarisiert und mit seinem Ticket versehen. App und DMG werden abschließend mit Gatekeeper geprüft. Ein öffentlicher Dateiname entsteht erst nach erfolgreichen Prüfungen. Der installierte App-Inhalt trägt dadurch auch nach dem Herausziehen aus dem DMG ein eigenes Ticket.

Die Annahmeberichte liegen unter `build/notarization-app.json` und `build/notarization-dmg.json`. Die Übermittlungs-ID wird jeweils vorher in einer eigenen `*-submission.json` gespeichert. Nach einem Timeout nicht blind erneut hochladen: diese ID verwenden, um den laufenden Auftrag mit `notarytool info`, `wait` bzw. `log` fortzusetzen. Das App-ZIP und das signierte `*-candidate.dmg` bleiben für das spätere Anheften des Tickets erhalten; erst nach Apples Annahme wird der Kandidat zum endgültigen DMG.

Ergebnisse: `build/Evnia-Control-VERSION-arm64.dmg`, die portable SHA-256-Prüfsumme und das ZIP mit der signierten, notarisierten App. Ziel ist Apple Silicon ab macOS 13. Es wird kein Installationsskript ausgeführt und keine Systemschutzfunktion verändert.

Quellen: [Apple: Notarisierung](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), [Apple: Software verpacken](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution).


## Ab Version 0.7: Sparkle und GitHub Releases

Die App enthält Sparkle 2.10.0, gepinnt in `prepare-sparkle.sh` inklusive SHA-256 der offiziellen Distribution. `build.sh` bindet das Framework ein und signiert alle enthaltenen Helfer von innen nach außen. Release-Builds verwenden Developer ID, Hardened Runtime und sichere Zeitstempel ohne Ausnahmen. Lokale Ad-hoc-Builds haben keinen Hardened Runtime, damit Library Validation das ad-hoc-signierte Framework nicht blockiert; diese Builds dürfen nicht veröffentlicht werden.

`AppVersion.json` ist die Quelle für Versions- und Buildnummer; die Buildnummer muss pro Update steigen. `Updates/config.json` enthält ausschließlich öffentliche Angaben: Repository, Feed-URL und öffentlichen Ed25519-Schlüssel sowie den Namen des Schlüsselbundkontos. Der private Sparkle-Schlüssel wurde über das offizielle `generate_keys --account local.evniamac.control` erzeugt und bleibt im Schlüsselbund. Nicht exportieren oder in GitHub speichern.

Für einen Release `Updates/<Version>.txt` mit den Änderungen anlegen und ausführen:

```sh
SIGNING_IDENTITY='Developer ID Application: Florian Krause (Y8U8CFWY42)' \
NOTARY_PROFILE='Evnia-Notary' NOTARY_WAIT_TIMEOUT=45s ./release.sh
```

Das Skript speichert eingereichte Dateien und Auftrags-IDs in `build/releases/<Version>-<Build>/`. Bei Apple-Wartezeitüberschreitung denselben Befehl wiederholen: bestehende App- und DMG-Aufträge werden abgefragt, nicht nochmals hochgeladen. Nach einer erfolgten Einreichung denselben Build nicht ändern; Änderungen benötigen eine höhere Buildnummer. Vor Veröffentlichung `./verify-distribution.sh` und `./Tests/Updates/run.sh build/updates/<Version>` ausführen.

`prepare-update-feed.sh` erzeugt mit Sparkles offiziellem `generate_appcast` den signierten Feed und das signierte Update-Archiv. Das aktuelle Feed-Verzeichnis enthält nur die aktuelle Update-Version; ältere Releases bleiben auf GitHub verfügbar. Der Feed ist über `https://github.com/rndmgizmo/evnia-control/releases/latest/download/appcast.xml` erreichbar. Zum neuesten normalen GitHub-Release `v<Version>` gehören exakt das finale DMG, dessen SHA-256-Datei und `appcast.xml` aus `build/updates/<Version>/`. Testberichte, `verification.json`, lokale Pfade oder Schlüsselbunddaten nicht hochladen. Der Feed darf nach dem Signieren nicht bearbeitet werden. Bei Draft-Korrekturen alte Assets ersetzen, bevor der Release veröffentlicht wird.

Die Ed25519-Prüfung mit CryptoKit verwendet den eingebauten öffentlichen Schlüssel und prüft außerdem die Ablehnung manipulierter Archiv- und Feed-Bytes. Für einen echten Update-Test eine separate Test-App mit gleicher Bundle-ID/Team-ID, niedrigerer Buildnummer und eigenem `SUDefaultsDomain` verwenden. Der Testadapter enthält keine Monitorsteuerung und unterbindet den automatischen Neustart; nach dem Update die installierten Bytes und Gatekeeper prüfen. Die normale Benutzerinstallation nicht als Testziel verwenden.

Sparkle-Dokumentation: https://sparkle-project.org/documentation/ und https://sparkle-project.org/documentation/programmatic-setup/ .


## Anmeldestart ab 0.7.2

Die Haupt-App registriert sich nur nach Betätigung des Schalters über `SMAppService.mainApp`. Es gibt keine zusätzliche Login-Helper-App, keinen LaunchAgent und keine eigenen Dateien in `~/Library/LaunchAgents`. Die Statusanzeige liest den Systemzustand; abgelehnte Änderungen werden nicht als erfolgreich gespeichert. Registrierungen aus Testkopien und nicht installierten Pfaden werden verhindert. Das Login-Start-Ereignis wird in `applicationDidFinishLaunching` ausgewertet; die Aktivierung ist bis zu einem manuellen Öffnen `accessory`, sodass bei Anmeldung kein Dock-Symbol aufblitzt.

Tests: `./Tests/Login/run.sh`; ein gezielter Prozess-/Oberflächentest kann die signierte App mit `--background --ui-preview` öffnen. Dieser Testpfad startet weder Monitorverbindung noch Integrationspolling. Für einen vollständigen Live-Test den Schalter in der installierten App aktivieren, mögliche Freigaben in macOS bestätigen und später selbst ab- und anmelden. Diesen Vorgang nicht während automatischer Tests auslösen.

Primärquellen: https://developer.apple.com/documentation/servicemanagement/smappservice und https://developer.apple.com/documentation/coreservices/keyaelaunchedasloginitem .
