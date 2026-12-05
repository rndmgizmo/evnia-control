# OSD-Abdeckung — Evnia Control 0.2

Abgleich der sechs OSD-Fotos des Benutzers mit der live ausgelesenen Funktionsliste des Philips Evnia 49M2C8900 am 20. Oktober 2026.

**70 Bedienelemente in sieben Bereichen:** 68 Werte wurden erfolgreich ausgelesen; zwei weitere Einträge sind Aktionen. Angekündigte Lesbarkeit bedeutet noch nicht, dass jede Änderung in jedem Bildmodus funktioniert. Die App prüft reguläre Änderungen durch erneutes Auslesen.

| OSD-Bereich | In der App | Praktisch geprüft |
|---|---|---|
| SmartImage / Bild | SDR- und HDR-Presets, Helligkeit, Kontrast, Schärfe, Farbtemperatur, Farbraum, Gamma, RGB-Anteile, HDR-Licht/Farbverstärkung | Alle aktuellen Werte gelesen; Helligkeit in SDR und HDR-Moduswechsel geschrieben/zurückgelesen/zurückgesetzt |
| Spielmodus | Adaptive Sync, Fadenkreuz, Schattenverstärkung, Scharfschütze, Low Input Lag, SmartFrame mit Größe, Helligkeit, Kontrast und Position | Alle aktuellen Werte gelesen; keine automatischen Modusänderungen |
| Ambiglow | Monitor-Effekte, Farbvoreinstellung, Lichtbereiche, Helligkeit, Geschwindigkeit, eigene RGB-Farbe mit Lichtstärke | Eigene Farben und 132-Byte-Rücklesen bestätigt; sichtbarer Farbwechsel vom Benutzer bestätigt; nativer Lichtmodus ebenfalls geschrieben/zurückgelesen/zurückgesetzt |
| Eingang | Haupteingang, automatische Wahl, PIP/PBP, zweite Quelle, PIP-Größe/-Position, Bildtausch | Werte gelesen; Quellenwechsel bewusst nicht automatisch ausgelöst |
| Audio | Lautstärke, Stumm, Audiomodus, Quelle, 5-Band-EQ | Werte aller fünf Bänder gelesen; Lautstärke und 100-Hz-Band geschrieben/zurückgelesen/zurückgesetzt |
| System / Einrichtung | HDMI-Maximalrate, USB-C-Modus, USB-Standby, KVM, Smart Power, intelligente Größe, Overscan, OSD-Position/-Transparenz/-Zeit, Strom-LED, Sprache, Auflösungshinweis, CEC | Alle aktuellen Werte gelesen; Strom-LED und OSD-Transparenz geschrieben/zurückgelesen/zurückgesetzt |
| OLED-Pflege | Pixel Orbiting, Bildschirmschoner, Pflegehinweise, Logo-/Rand-/Taskleisten-Schutz, Temperaturschutz, Refresh-Zähler, Pixel Refresh | Werte gelesen; Pflegevorgang nicht gestartet |

## Grenzen und offene Punkte

- **HDR Spitze:** Auf dem Foto vorhanden. Die vom Monitor gelieferte SmartImage-Werteliste enthält jedoch kein `0x33`. Daher aktuell keine schreibbare Auswahl in der App.
- **OLED-Betriebsstunden:** Einige Timerwörter ergeben unplausible Werte, etwa `9` für High- und Low-Wort. Keine erfundenen Stundenangaben; vorerst ausgeblendet.
- **Panel Refresh:** Der dafür dokumentierte Code `E2A037` wird von diesem Gerät nicht angekündigt. Kein Button in der App. Der Pixel-Refresh-Zähler `E2A054` wird nur lesend angezeigt.
- **HDR im Betriebssystem:** HDR-Presets im Monitor und das HDR-Ausgangssignal von macOS sind verschiedene Einstellungen. Die App wechselt nicht eigenständig das macOS-HDR-Signal. Hardware-Helligkeit wurde in SDR bestätigt und wird im aktiven HDR-Modus als gesperrt angezeigt.
- **KVM:** Es gibt widersprüchliche Belegungen in geräteübergreifenden Quellen. Für diesen 49M2C8900 verwendet die App die modellbezogene Belegung Auto=0, USB Up=1, USB-C=2 aus HaloDaemon. Ein physischer Quellenwechsel wurde nicht getestet.
- **Aktive Abhängigkeiten:** HDR, PIP/PBP, SmartFrame, Scharfschütze und Ambiglow-Effekte können andere Regler sperren. Die App bildet bekannte Einschränkungen ab und erkennt ignorierte Änderungen beim Rücklesen.
- **Quellenwechsel / USB-Modus:** Können Bild oder USB trennen. Die App fragt vor dem Anwenden nach. Nach dem Zurückschalten hilft „USB neu verbinden“.
- **Firmware, Werksreset und Standby:** Nicht Bestandteil dieses Ausbaus. Firmware-Updates erfordern ein separates, zuverlässiges Verfahren.

## Menüleisten-Schnellsteuerung (Version 0.3)

Helligkeit, Lautstärke, Stumm, Bildmodus, Ambiglow-Modus, Schnellfarben und Rückgabe an die Monitorsteuerung sind auch direkt am Menüleisten-Symbol verfügbar. Die Werte werden beim Öffnen vom Monitor geladen, HDR-Sperren werden übernommen. Das Hauptfenster darf geschlossen sein; „Beenden“ beendet die App ausdrücklich.

## Prüfungen

- Neue Oberfläche geprüft: Audio mit fünf EQ-Bändern; Stumm-Schalter mit Rücklesebestätigung; Ambiglow samt freier, gedimmter Farbe an allen 44 LEDs zurückgelesen; Rückgabe an Monitorsteuerung; scrollbare Einstellungsseiten und HDR-Sperren.

- Beim Lautstärketest hat die Firmware die Stummschaltung aufgehoben. Der ursprüngliche Stummzustand wurde anschließend über die App wiederhergestellt und zurückgelesen. Der CLI-Test sichert diese abhängige Einstellung künftig ebenfalls.

- `build/osd-capabilities.json`: strukturierter Bericht aller 70 Einträge und ihrer tatsächlich gelesenen Werte.
- `build/osd-write-tests.txt`: erste Schreibtests; dokumentiert auch den zunächst zu frühen Rückleseversuch nach dem HDR-Moduswechsel.
- `build/osd-hdr-retest.txt`: erfolgreicher gezielter Wiederholungstest mit längerer Umschaltpause und Wiederholungen. HDR True Black anschließend bestätigt wiederhergestellt.
- `--protocol-test`: prüft unter anderem das Filtern angekündigter Auswahlwerte, das Erhalten beider gepackter Quellenbytes und das Abweisen fehlerhafter Prüfsummen.

## Vollständige Eintragsliste

| Bereich | Einstellung | Lesen am Gerät | Schreiben getestet |
|---|---|---|---|
| Bild | SmartImage / HDR | Ja | Ja, mit Rückgabe |
| Bild | Helligkeit | Ja | Ja, mit Rückgabe |
| Bild | Kontrast | Ja | Noch nicht |
| Bild | Schärfe | Ja | Noch nicht |
| Bild | Farbtemperatur | Ja | Noch nicht |
| Bild | Farbraum | Ja | Noch nicht |
| Bild | Gamma | Ja | Noch nicht |
| Bild | Rot-Anteil | Ja | Noch nicht |
| Bild | Grün-Anteil | Ja | Noch nicht |
| Bild | Blau-Anteil | Ja | Noch nicht |
| Bild | HDR-Lichtverstärkung | Ja | Noch nicht |
| Bild | HDR-Farbverstärkung | Ja | Noch nicht |
| Spiel | Adaptive Sync | Ja | Noch nicht |
| Spiel | Fadenkreuz | Ja | Noch nicht |
| Spiel | Starke Schattenverstärkung | Ja | Noch nicht |
| Spiel | Intelligenter Scharfschütze | Ja | Noch nicht |
| Spiel | Scharfschütze: Position | Ja | Noch nicht |
| Spiel | Low Input Lag | Ja | Noch nicht |
| Spiel | SmartFrame | Ja | Noch nicht |
| Spiel | SmartFrame: Größe | Ja | Noch nicht |
| Spiel | SmartFrame: Helligkeit | Ja | Noch nicht |
| Spiel | SmartFrame: Kontrast | Ja | Noch nicht |
| Spiel | SmartFrame: Horizontal | Ja | Noch nicht |
| Spiel | SmartFrame: Vertikal | Ja | Noch nicht |
| Ambiglow | Lichtmodus des Monitors | Ja | Ja, mit Rückgabe |
| Ambiglow | Farbvoreinstellung | Ja | Noch nicht |
| Ambiglow | Lichtbereiche | Ja | Noch nicht |
| Ambiglow | Lichthelligkeit | Ja | Noch nicht |
| Ambiglow | Geschwindigkeit | Ja | Noch nicht |
| Eingang | Haupteingang | Ja | Noch nicht |
| Eingang | Automatische Eingangswahl | Ja | Noch nicht |
| Eingang | PIP / PBP | Ja | Noch nicht |
| Eingang | Zweite Bildquelle | Ja | Noch nicht |
| Eingang | PIP: Größe | Ja | Noch nicht |
| Eingang | PIP: Position | Ja | Noch nicht |
| Eingang | Bildquellen tauschen | Aktion (angekündigt) | Noch nicht |
| Audio | Monitorlautstärke | Ja | Ja, mit Rückgabe |
| Audio | Stumm | Ja | Ja, über die Oberfläche |
| Audio | Audiomodus | Ja | Noch nicht |
| Audio | Audio-Signalquelle | Ja | Noch nicht |
| Audio | EQ · 100 Hz | Ja | Ja, mit Rückgabe |
| Audio | EQ · 300 Hz | Ja | Noch nicht |
| Audio | EQ · 1 kHz | Ja | Noch nicht |
| Audio | EQ · 3 kHz | Ja | Noch nicht |
| Audio | EQ · 10 kHz | Ja | Noch nicht |
| System | HDMI 1: maximale Bildrate | Ja | Noch nicht |
| System | HDMI 2: maximale Bildrate | Ja | Noch nicht |
| System | USB-C-Modus | Ja | Noch nicht |
| System | USB im Standby | Ja | Noch nicht |
| System | KVM-Quelle | Ja | Noch nicht |
| System | Smart Power | Ja | Noch nicht |
| System | Intelligente Größe | Ja | Noch nicht |
| System | Overscan | Ja | Noch nicht |
| System | OSD: Horizontal | Ja | Noch nicht |
| System | OSD: Vertikal | Ja | Noch nicht |
| System | OSD: Transparenz | Ja | Ja, mit Rückgabe |
| System | OSD: Anzeigedauer | Ja | Noch nicht |
| System | Strom-LED | Ja | Ja, mit Rückgabe |
| System | OSD-Sprache | Ja | Noch nicht |
| System | Auflösungshinweis | Ja | Noch nicht |
| System | HDMI-CEC | Ja | Noch nicht |
| OLED | Pixel Orbiting | Ja | Noch nicht |
| OLED | Bildschirmschoner | Ja | Noch nicht |
| OLED | Automatische Pflegehinweise | Ja | Noch nicht |
| OLED | Logo-Schutz | Ja | Noch nicht |
| OLED | Randabdunklung | Ja | Noch nicht |
| OLED | Taskleisten-Abdunklung | Ja | Noch nicht |
| OLED | Temperaturschutz | Ja | Noch nicht |
| OLED | Pixel-Refresh-Zähler | Ja | Noch nicht |
| OLED | Pixel Refresh starten … | Aktion (angekündigt) | Noch nicht |

## Protokollquellen

- [Modellbezogene DDC-Dokumentation](https://github.com/TimP4w/HaloDaemon-plugins/blob/main/philips_evnia/docs/ddc-ci.md).
- [Zusammengesetzte Einstellungen: EQ, Eingang und PIP/PBP](https://github.com/SgtConti/EPC4Linux/blob/main/docs/re/06-monitor-features-vcp.md).
- [Ambiglow-USB-Bibliothek](https://github.com/tomasf/evnia), MIT-Lizenz im Projekt enthalten.
