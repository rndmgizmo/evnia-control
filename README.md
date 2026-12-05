# Evnia Control — macOS-App

## Version 0.7.2 — Anmeldestart und App-Einstellungen

Unter **App → App-Einstellungen** lässt sich **Beim Anmelden starten** aktivieren. Die App verwendet `SMAppService.mainApp` ab macOS 13; die Registrierung und der aktuelle Freigabestatus stammen direkt von macOS. Falls erforderlich führt eine Schaltfläche zu den Anmeldeobjekten in den Systemeinstellungen. In einer temporären, translozierten oder im DMG gestarteten Kopie ist der Schalter deaktiviert: erst in `/Applications` oder `~/Applications` installieren und von dort öffnen. Änderungen außerhalb der App werden bei erneuter Aktivierung übernommen. Die Option wird nicht beim Update von selbst eingeschaltet.

Ein echter Anmeldestart wird anhand des macOS-Start-Ereignisses erkannt und öffnet weder Fenster noch Dock-Symbol. Die App startet zunächst mit `accessory`-Aktivierungsmodus; nur manuelles Öffnen wechselt in `regular` und zeigt das Fenster. Der Menübar-Betrieb verbindet den Monitor und startet aktivierte Integrationen wie gewohnt. `--background` bildet diesen Startpfad für gezielte Tests nach. Manuelles Öffnen, Beenden und Fenster-Schließen behalten die bisherige Bedienung.

Die **Version einschließlich Buildnummer** steht oben im Hauptfenster und im Bereich App-Einstellungen; die Kurzversion ist in der Menübar-Schnellsteuerung sichtbar. **Nach Updates suchen …** ist direkt unten im Hauptfenster, in den App-Einstellungen, im App-Menü und in der Menübar verfügbar. App-Einstellungen lassen sich auch über **⌘,** oder aus der Menübar öffnen.

[Release 0.7.2 (14)](https://github.com/rndmgizmo/evnia-control/releases/tag/v0.7.2), [lokales DMG](build/Evnia-Control-0.7.2-arm64.dmg), [SHA-256](build/Evnia-Control-0.7.2-arm64.dmg.sha256).

**Teststand:** 15 Prüfungen mit synthetischen Apple-Events und simuliertem Anmeldedienst decken manuellen Start, Hintergrundstart, Freigabe, Fehler und externe Änderungen ab. UI-Vorschau: Start ohne Dock-Eintrag, manuelles Wiederöffnen, sichtbare Version, gesperrter Autostart in Testkopie, Einstellungen aus Menübar und funktionierende manuelle Update-Suche geprüft. Dabei wurde kein echtes Anmeldeobjekt registriert und keine Ab-/Anmeldung ausgelöst. Der Live-Test bei erneuter Anmeldung steht aus. Protokolle: `build/login-tests-0.7.2.txt` und `build/app-settings-0.7.2-test.txt`.

## Version 0.7.1 — Hintergrundbetrieb ohne Dock-Symbol

Beim Schließen des Hauptfensters über den roten Schließknopf oder **⌘W** wird das Fenster ausgeblendet und die App wechselt in den Menübar-Betrieb ohne Dock-Symbol. Schnellsteuerung und Statuslicht laufen weiter. **App öffnen** in der Menübar öffnet das Fenster und zeigt das Dock-Symbol wieder. **Beenden / ⌘Q** beendet die App vollständig mit der bisherigen LED-Rückgabe.

[Release 0.7.1 (13)](https://github.com/rndmgizmo/evnia-control/releases/tag/v0.7.1), [lokales DMG](build/Evnia-Control-0.7.1-arm64.dmg), [SHA-256](build/Evnia-Control-0.7.1-arm64.dmg.sha256). Ab 0.7 über „Nach Updates suchen …“ installierbar. Developer-ID-signiert und Apple-notarisiert.

In einer isolierten `--ui-preview`-Kopie ohne USB-Verbindung geprüft: derselbe Prozess bleibt nach Schließknopf und ⌘W als `accessory` aktiv, Wiederöffnen schaltet auf `regular` zurück, ⌘Q beendet ihn. Die Menübar-Instanz wird beim Fenster-Schließen nicht entfernt; Integrationstimer und USB-Verbindung werden dadurch nicht gestoppt. Nachweise: `build/window-lifecycle-0.7.1.txt`, `build/distribution-0.7.1-checks.log`.

## Version 0.7 — Teams Desktop und Updates

**Release 0.7.0 (12):** [DMG auf GitHub](https://github.com/rndmgizmo/evnia-control/releases/tag/v0.7.0), alternativ [lokales DMG](build/Evnia-Control-0.7.0-arm64.dmg) und [SHA-256](build/Evnia-Control-0.7.0-arm64.dmg.sha256). App und DMG sind Developer-ID-signiert und Apple-notarisiert.

Teams Desktop, Teams Classic und die eingerichtete Brave-PWA werden in einer Integration erfasst und beim laufenden Status benannt. Separate Anruffenster werden getrennt ausgewertet; Mikrofon- und Anruftasten aus verschiedenen Fenstern werden nicht vermischt. Leere Nebenfenster verhindern die Präsenzanzeige nicht; unlesbare Fenster oder Clients führen zu einem unbekannten Zustand. Die native Teams-App ist mit synthetischen Oberflächentests vorbereitet, aber mangels Installation noch nicht live getestet. Die bisherigen PWA- und Discord-Live-Tests bleiben der bestätigte Teststand.

**Updates** sind über das App-Menü, die Menüleisten-Schnellsteuerung und den Bereich „Updates“ erreichbar. Sparkle 2.10.0 lädt neue Versionen aus [GitHub Releases](https://github.com/rndmgizmo/evnia-control/releases), prüft Ed25519-Signaturen und Apple-Signaturen und ersetzt die App nach Bestätigung. Update-Feed und Archiv sind signiert; der private Update-Schlüssel bleibt im Schlüsselbund. Die automatische Suche ist zunächst ausgeschaltet, kann aktiviert werden und läuft dann ungefähr täglich. Automatische Downloads/Installationen und Systemprofil-Übermittlung sind deaktiviert. Update-Abfragen übertragen die IP-Adresse an GitHub, keine Monitorwerte oder Teams-/Discord-Inhalte. Die normale App-Beendigung stellt vor dem Update die Beleuchtung wieder her; Einstellungen liegen weiterhin außerhalb des App-Pakets.

Von 0.6 ist einmalig die Installation der neuen Version nötig. Weitere Versionen lassen sich danach in der App einspielen. Die App muss dazu in einem beschreibbaren Programme-Ordner liegen. Einen gesonderten Admin-Helfer installiert Evnia Control nicht; etwaige benötigte macOS-Berechtigung behandelt Sparkle.

Der veröffentlichte Update-Feed und das DMG wurden erneut von GitHub geladen und bytegenau sowie kryptografisch geprüft. Eine isolierte signierte Test-App wurde von Build 10 auf Build 12 aktualisiert und anschließend erneut per Signatur-, Ticket- und Gatekeeper-Prüfung bestätigt. Für den Dateiaustausch wurde der Testadapter nach dem Download explizit beendet; sein automatischer Neustart war deaktiviert. Die vollständige Produktions-Neustartsequenz samt LED-Rückgabe ist damit noch nicht live geprüft. Details: `build/update-integration-test.txt`.

Testprotokolle: `build/integration-tests-0.7.txt`, `build/state-tests-0.7.txt`, `build/update-signature-tests.txt`, `build/distribution-0.7-checks.log`. Hinweise zum Veröffentlichen: [RELEASE.md](RELEASE.md).

## Archivierter signierter Release 0.6.0 (10)

[Evnia-Control-0.6.0-arm64.dmg](build/Evnia-Control-0.6.0-arm64.dmg) ist mit **Developer ID Application: Florian Krause (Y8U8CFWY42)** signiert und von Apple notarisiert. App und DMG enthalten jeweils das angeheftete Apple-Ticket. Für Macs mit Apple Silicon ab macOS 13; die Mindestversion wurde nicht auf einem älteren Mac getestet.

DMG öffnen und „Evnia Control“ auf „Programme“ ziehen. Eine laufende Kopie vorher beenden. Die bestehende lokale Installation wurde bei der Release-Erstellung nicht ersetzt. [SHA-256-Prüfsumme](build/Evnia-Control-0.6.0-arm64.dmg.sha256).

**Abschlussprüfung am 21. Oktober 2026:** Strenge Signaturprüfung, Apple-Tickets und Gatekeeper für das DMG und die darin enthaltene App erfolgreich. Das DMG wurde schreibgeschützt geöffnet; Version, Architektur, Installationslink und alle zehn ursprünglichen App-Dateien wurden geprüft. Die Dateien sind bytegleich zur von Apple geprüften App; hinzu kommt nur das Notarisierungsticket. DMG-Integrität und SHA-256 stimmen. Nachweise: `build/distribution-verification.txt` und `build/distribution-final-checks.log`.

## Version 0.6 — Teams-Verfügbarkeit

Die Farbausgabe berücksichtigt die am angeschlossenen Monitor sichtbar bestätigte R/B/G-Kanalreihenfolge. Auch eigene Ambiglow-Farben und Anruffarben verwenden diese Korrektur. LED-Sicherungen bleiben unveränderte Rohdaten, damit die vorherige Beleuchtung exakt zurückgegeben wird.

Ambiglow zeigt außerhalb von Anrufen die eigene Teams-Präsenz: **Verfügbar = Grün, Beschäftigt / Nicht stören = Rot, Abwesend / Bin gleich zurück = Gelb**. Offline und unbekannte Zustände geben die Beleuchtung frei. Die Option „Allgemeinen Teams-Status anzeigen“ ist separat abschaltbar. Anruf- und Mikrofonstatus haben Vorrang; nach Gesprächsende erscheint wieder die Verfügbarkeit. Die Menüleiste zeigt denselben Status. Lichtstärke und fünfsekündige Farbvorschauen stehen in „Integrationen“ bereit.

Die lokale Beta-Erkennung liest die eigene Profil-Schaltfläche in Teams und die aktuelle Statuszeile bei geöffnetem eigenen Profilmenü. Sie benötigt keine zusätzliche Anmeldung und ändert den Teams-Status nicht. Fremde Kontaktstatus und angebotene Statusoptionen werden nicht als eigene Präsenz gewertet. Bestehende JSON-Module bleiben kompatibel; optionale Präsenzregeln und die Ereigniszustände `available`, `busy`, `away`, `offline` erweitern die Schnittstelle.

**Geprüft am 21. Oktober 2026:** Teams-Verfügbarkeit und Zustandswechsel live erkannt; Grün, Rot und Gelb vom Benutzer sichtbar bestätigt. Statusframes an allen 44 LEDs zurückgelesen. Separates Abschalten der Verfügbarkeit gibt die vorherige Beleuchtung zurück; erneutes Einschalten ist geprüft. Die Hardwaretests bestätigen zusätzlich die bytegenaue Wiederherstellung einer vorherigen eigenen Farbe und ihrer Steuerung. Protokolle: `build/presence-live-test.txt` und `build/presence-hardware-test.txt`.

## Version 0.5 — Anrufstatus und modulare Integrationen

Neuer Bereich **Integrationen** und Schnellzugriff in der Menüleiste. Teams und Discord können als lokale Beta-Erkennung die Ambiglow-Farbe für Anruf/Mikrofon an oder stumm übernehmen. Farben und Lichtstärke sind einstellbar. Das Statuslicht ist zunächst ausgeschaltet; für die automatische lokale Erkennung muss der Benutzer Evnia Control selbst die macOS-Bedienungshilfen freigeben.

Module sind importierbare JSON-Dateien. Weitere Apps können lokale Beschriftungsregeln verwenden oder Zustände über eine lokale URL-Ereignisschnittstelle mit privatem Schlüssel melden. Ereignisse laufen ohne Erneuerung automatisch ab. Manuelle Lichtänderungen schalten die Automatik aus. Beim Ende einer Statusübernahme wird die vorherige Beleuchtung wiederhergestellt, einschließlich einer eigenen App-Farbe.

**Teststand:** Die Zuordnungslogik wurde mit deutschen/englischen Beispielen geprüft. Beide Statusfarben wurden an allen 44 LEDs zurückgelesen; die Rückgabe an native Beleuchtung sowie eine vorherige eigene Farbe und deren Steuerungszustand wurden am Monitor bestätigt (Protokoll: `build/integration-hardware-retest.txt`). Die macOS-Freigabe wurde nach ausdrücklicher Zustimmung des Benutzers eingerichtet. Laufende Teams-/Discord-Apps ohne Anruf wurden geprüft; Teams-PWA und Discord wurden jeweils im echten Anruf mit offenem und stummem Mikrofon erkannt und die LED-Ausgabe zurückgelesen. Discord verwendet dafür einen zugänglichen Mute-Schalter. Nach dem Beenden beider Anrufe wurde die vorherige Beleuchtung wiederhergestellt. Der vollständige Teststand steht in `build/integration-live-test.txt`. Die Erkennung benötigt zugängliche Anruftasten und kann bei ausgeblendeten oder geänderten Oberflächen unklar bleiben. Anleitung, technische Schnittstelle und Grenzen: [Integrations/README.md](Integrations/README.md).

## Version 0.4 — Schnelleres Laden

Am angeschlossenen 49M2C8900 gemessen: **Bildseite 14,24 → 2,86 Sekunden** bei bereits gespeicherter Funktionsliste. Die Kernwerte sind nach rund 0,96 Sekunden gelesen; erneutes Öffnen der Bildseite oder Menüleiste innerhalb von acht Sekunden benötigt keine USB-Abfragen. Manuelles Aktualisieren der Menüleiste liest alle fünf Werte frisch in rund 0,95 Sekunden.

Die Funktionsliste wird für dieselbe physische USB-Verbindung gespeichert und beim Start wiederverwendet. Ein neues USB-Gerät, erneutes Anstecken, ein Mac-Neustart oder spätestens 24 Stunden verwerfen diese Zuordnung. „USB neu verbinden“ erzwingt ebenfalls das vollständige Neulesen. Der erste Start ohne passende Funktionsliste dauert weiterhin rund 13,7 Sekunden.

Live-Zustände bleiben nur acht Sekunden im Arbeitsspeicher. „Werte neu laden“ und „Aktualisieren“ umgehen diesen Cache. Änderungen und das Wiederverbinden verwerfen alte Zustände. Seiten lesen nur ihre eigenen Werte und die benötigten Modussperren; gepackte Werte werden nur einmal gelesen. Ergebnisse erscheinen schrittweise. USB-Anfragen bleiben seriell, Protokollpausen und bestätigtes Rücklesen nach Änderungen bleiben erhalten.

Alle sieben Seiten wurden live ausgelesen. Messprotokolle: `build/performance-baseline.txt`, `build/performance-cold.txt`, `build/performance-warm.txt`. Tests für Cache-Ablauf, explizites Neulesen, Schreib-/Verbindungsinvalidierung, gepackte Quellen, getrennte EQ-Bänder, Lesefehler und Gerätezuordnung stehen in `Tests/main.swift`.

## Version 0.3.1 — App-Icon

Eigenes Icon mit geschwungenem Ultrawide-Monitor und Ambiglow-Farbverlauf für Finder und Dock. Die Quelldatei `Assets/generate-icon.swift` erzeugt das Motiv; `Assets/build-icon.sh` erstellt alle benötigten Auflösungen. Das Icon ist auch im ZIP-Paket enthalten.

## Version 0.3 — Schnellsteuerung in der Menüleiste

Ein Klick auf das Monitorsymbol öffnet die Schnellsteuerung. Sie bietet **Helligkeit, Lautstärke, Stumm, Bildmodus und Ambiglow** direkt an. Die Helligkeit ist bei aktivem HDR gesperrt. Ambiglow enthält die eingebauten Modi, Warmweiß/Blau, die freie Farbe aus dem Hauptfenster und die Rückgabe an die Monitorsteuerung. Die Schnellfarben nutzen die im Hauptfenster eingestellte Lichtstärke.

Regler senden beim Loslassen; Auswahlfelder und Schalter werden direkt angewendet. Reguläre Änderungen werden wie im Hauptfenster durch Rücklesen bestätigt. Die aktuellen Werte werden beim Öffnen erneut vom Monitor geladen. Die Menüleiste und das Hauptfenster verwenden dieselbe serielle USB-Verbindung.

**Das Schließen des Hauptfensters blendet es jetzt nur aus.** Die App läuft in der Menüleiste weiter. „Alle Einstellungen …“ oder ein Klick auf das Dock-Symbol öffnet das Hauptfenster wieder. „Beenden“ in der Schnellsteuerung oder ⌘Q beendet die App und gibt selbst gesteuertes Ambiglow zurück. Die Schnellsteuerung lässt sich auch mit **⌥⌘E** öffnen, solange Evnia Control die aktive App ist.

Am angeschlossenen Monitor geprüft: Menüleisten-Lautstärke 10 → 11 → 10 mit bestätigtem Rücklesen, Stumm-Schalter und Ambiglow-Schnellfarbe mit Rücklesen aller 44 LEDs und Rückgabe an die Monitorsteuerung. Die HDR-Sperre ist auch im Schnellzugriff sichtbar. Protokoll: `build/menu-bar-test.txt`.

## Version 0.2 — OSD-Ausbau

Die App bildet jetzt 70 Bedienelemente in sieben Bereichen ab: **Bild, Spiel, Ambiglow, Eingang, Audio, System und OLED**. Alle Einträge werden von der live ausgelesenen Funktionsliste des Monitors angekündigt. 68 Werte konnten ausgelesen werden; die übrigen zwei Einträge sind Aktionen. Eine vollständige, nach Teststand getrennte Übersicht steht in [OSD-Abdeckung.md](OSD-Abdeckung.md).

Jeder Regler hat eine eigene Schaltfläche „Anwenden“. Reguläre Änderungen gelten erst nach bestätigtem Rücklesen als erfolgreich. Bei aktiven Modussperren sind betreffende Regler deaktiviert. „Werte neu laden“ liest die aktuelle Seite erneut; „USB neu verbinden“ baut nach einem Quellen- oder Kabelwechsel die Verbindung neu auf. Eingangs-/KVM-Wechsel und Pixel Refresh verlangen eine Bestätigung in der App. Aktionen wie Pixel Refresh werden als gesendeter Befehl gemeldet, nicht als abgeschlossener Vorgang.

Die **eingebauten Ambiglow-Effekte** bleiben nach dem Beenden als Monitoreinstellung erhalten. Die **eigene Farbe vom Mac** wird beim normalen Beenden wieder an die Monitorsteuerung zurückgegeben. Eigene Farben lassen sich mit dem Lichtstärkeregler dimmen.

Tests von Strom-LED, OSD-Transparenz, Lautstärke, nativem Ambiglow-Modus, HDR-Bildmodus und EQ wurden mit Rücklesen und Wiederherstellung durchgeführt. Eingang/KVM, PIP/PBP, USB-Modus und Pixel Refresh wurden nicht automatisch umgeschaltet oder ausgelöst.

Zusätzliche Diagnoseoptionen (App vorher beenden):

```sh
"build/Evnia Control.app/Contents/MacOS/EvniaControl" --protocol-test
"build/Evnia Control.app/Contents/MacOS/EvniaControl" --osd-check
```

`--osd-check` liest die angebotenen Einstellungen und erzeugt JSON auf der Standardausgabe. Beim Equalizer wird nur das auszulesende Band gewählt und der vorherige Selektor wiederhergestellt. Die älteren `--hardware-test`-/`--lighting-test`-Optionen sowie `--osd-test` verändern Einstellungen kurzzeitig und sind für bewusste Gerätetests gedacht. Die Rohberichte im Build-Ordner dienen der Entwicklung.

Native App für den Philips Evnia 49M2C8900 auf Apple Silicon. Keine separat zu installierenden Laufzeitabhängigkeiten und keine Treiberinstallation. Die Monitorsteuerung arbeitet lokal; ausschließlich Update-Abfragen und -Downloads nutzen das Netzwerk. Getestet unter macOS 27.0.1 auf einem M1 Pro; Mindestziel beim Bauen ist macOS 13, ältere Versionen wurden nicht am Gerät geprüft.

## Start und Bedienung

Die für den lokalen Betrieb eingerichtete Kopie liegt unter `~/Applications/Evnia Control.app` (Programme im Benutzerordner). `build/Evnia Control.app` bleibt die Entwicklungskopie. Für einen weiteren Mac das signierte DMG verwenden oder das signierte ZIP außerhalb von iCloud entpacken und die App lokal starten. iCloud fügt dem App-Paket Finder-Metadaten hinzu, die die strenge Signaturprüfung beeinträchtigen können. Nach Änderungen am lokal signierten Prototyp kann macOS eine erneute Zuordnung der Bedienungshilfen-Freigabe verlangen.

`Evnia Control.app` per Doppelklick starten. Die App ist auch über ein Monitorsymbol in der Menüleiste erreichbar. Zum Weitergeben stehen das oben verlinkte notarisierte DMG und `build/Evnia Control.zip` mit der signierten, notarisierten App bereit. Neue Entwicklungsbuilds sind ohne gesetzte Signaturidentität weiterhin lokal signiert.

Der Monitor muss per USB-Upstream mit dem Mac verbunden sein. Eine reine DisplayPort-/HDMI-Verbindung genügt für diesen Prototyp nicht.

- **Helligkeit:** Regler wählen, „Helligkeit anwenden“ drücken. Die App liest den Monitor anschließend erneut aus und bestätigt nur tatsächlich übernommene Werte.
- **HDR:** Dieser Monitor ignoriert Hardware-Helligkeitsänderungen bei aktivem HDR. HDR in den macOS-Displayeinstellungen ausschalten, dann „Werte neu laden“. Bei erkanntem HDR-Bildmodus ist der Regler gesperrt. Die App schaltet HDR nicht selbst um.
- **Ambiglow:** Farbfeld anklicken, Farbe wählen und „Farbe anwenden“ drücken. Alle 44 LEDs erhalten dieselbe Farbe; der Lichtstärkeregler dimmt die eigene Farbe.
- **Zurück zur Monitorsteuerung:** Gibt die LEDs wieder frei. Das geschieht auch beim normalen Beenden. Die App sichert beim Verbinden die ursprünglichen Steuerregister und den LED-Frame, sofern lesbar. Andernfalls verwendet sie die dokumentierte Monitor-Basiskonfiguration.
- **USB neu verbunden oder HDR umgeschaltet:** „Werte neu laden“ drücken.

Die App liest beim Start Einstellungen aus; bei aktivierter Statusanzeige übernimmt sie Ambiglow passend zum erkannten App-Status. Helligkeit wird nur auf Knopfdruck geändert und bleibt nach dem normalen Beenden auf dem gewählten Wert. Ein erzwungener Prozessabbruch kann die LED-Rückgabe verhindern; in diesem Fall die App neu starten und die Rückgabe versuchen oder Ambiglow am Monitor selbst neu wählen. Wenn der Monitor eigene Effekte über die App-Farbe legt, Ambiglow im Bildschirmmenü auf „Static“ stellen.

## Am Gerät geprüft — 20. Oktober 2026

- Modell: Philips Evnia 49M2C8900, Mac: Apple M1 Pro, macOS 27.0.1.
- USB-DDC-Bridge: `2109:8884`, Ambiglow-Controller: `0CF2:B201`.
- Helligkeit bei aktivem HDR True Black: 100 % lesbar; Setzen von 90 % wird vom Monitor ignoriert. Die Oberfläche zeigt die HDR-Sperre an.
- Helligkeit nach vorübergehendem Ausschalten von HDR in macOS: 100 → 90, 90 per DDC bestätigt, anschließend 100 wiederhergestellt und bestätigt.
- Derselbe Helligkeitstest wurde über den Regler und die Schaltfläche der fertigen App wiederholt: erfolgreich.
- Ambiglow: Rot, Grün und Blau an alle 44 LEDs gesendet; jeweils alle 132 RGB-Bytes identisch zurückgelesen. Der Benutzer bestätigte den sichtbaren Farbwechsel am Monitor.
- „Farbe anwenden“ und „Zur Monitorsteuerung“ über die Oberfläche geprüft.
- Am Testende: Hardware-Helligkeit 100 %, HDR in macOS wieder eingeschaltet, Ambiglow unter ursprünglicher Monitorsteuerung.
- Rohprotokolle liegen in `build/hardware-test.txt`, `build/ambiglow-test.txt`, `build/brightness-sdr-test.txt` und `build/hardware-test-sdr.txt`. Die ersten und dritten Dateien dokumentieren die erkannten Einschränkungen, die letzte Datei den erfolgreichen vollständigen Test.

## Entwicklung

Für Signatur, Notarisierung und das Installations-DMG siehe [RELEASE.md](RELEASE.md). `build.sh` unterstützt `SIGNING_IDENTITY` und aktiviert Hardened Runtime. `package-dmg.sh --preview` erzeugt ein lokal prüfbares Vorschau-DMG. `release.sh` erzeugt mit Developer-ID-Zertifikat und einem vorhandenen `notarytool`-Profil den signierten und notarisierten Release einschließlich SHA-256-Prüfsumme. Die App im DMG wird unverändert aus dem außerhalb von iCloud signierten ZIP übernommen.

Mit installiertem Xcode bzw. den Command Line Tools:

```sh
./build.sh
```

Der Build erzeugt die App und ein ZIP in `build/`. Zum Signieren wird zunächst ein temporäres Verzeichnis außerhalb von iCloud verwendet, da iCloud automatisch Finder-Metadaten an App-Pakete hängt.

Diagnose ohne Änderung von Einstellungen:

```sh
"build/Evnia Control.app/Contents/MacOS/EvniaControl" --diagnose
```

**Die folgenden Optionen verändern kurz sichtbar die Hardware und stellen sie anschließend wieder her:**

```sh
"build/Evnia Control.app/Contents/MacOS/EvniaControl" --hardware-test
"build/Evnia Control.app/Contents/MacOS/EvniaControl" --lighting-test
```

Vor CLI-Tests die grafische App beenden, damit keine zwei Prozesse USB-Kommandos senden. Eine Entwicklungs-Sandbox kann IOKit-Zugriffe blockieren; die regulär gestartete App benötigt keine Administratorrechte. Keine Geräteübernahme per USBDeviceOpenSeize, keine Treiber werden abgehängt.

## Quellen und Lizenzhinweise

- Die USB-Implementierung wurde aus [tomasf/evnia](https://github.com/tomasf/evnia) übernommen und angepasst (normales Öffnen statt Seize; variable Längen bei USB-Leseantworten). Auch die LED-Steuerblöcke stammen aus diesem Projekt. MIT-Lizenz, Copyright © 2026 Tomas Franzén: `ThirdParty/evnia-LICENSE`, ebenfalls im App-Paket enthalten.
- [Dokumentation der DDC-Befehle für den 49M2C8900](https://github.com/TimP4w/HaloDaemon-plugins/blob/main/philips_evnia/docs/ddc-ci.md).
- [Unabhängige USB-DDC-Implementierung](https://github.com/SgtConti/EPC4Linux/blob/main/port/src/backend/ddc/transports/via.ts), zum Abgleich des Protokolls herangezogen.

Keine Firmware-Updates, automatische Profilwechsel oder Video-Synchronisation in diesem Prototyp.
