# Menüleiste im Kontrollzentrum-Stil – Design

Stand: 5. Dezember 2026 · Umfang: nur die Menüleisten-Schnellsteuerung, das Hauptfenster bleibt unverändert.

## Warum

Die Menüleiste ist die tägliche Oberfläche von Evnia Control. Das Hauptfenster wird fast nur für PiP/PbP geöffnet. Die heutige Schnellsteuerung ist ein 360 × 730 pt hoher Stapel aus Textzeilen und Knöpfen, in dem Monitorregler und App-Verwaltung (Updates, Einstellungen, Integrationen, Beenden) gleichrangig untereinander stehen.

Ziel: eine schönere, kompaktere Schnellsteuerung im Stil des macOS-Kontrollzentrums, die auch PiP/PbP vollständig abdeckt, sodass das Hauptfenster nur noch für seltene Feineinstellungen nötig ist.

## Ziele

- Look wie das macOS-Kontrollzentrum: abgerundete Kacheln auf Material-Hintergrund, große Regler, runde Farbfelder.
- PiP/PbP in der Menüleiste: Modus, zweite Quelle, Größe, Position und Bilder tauschen.
- App-Verwaltung aus dem Hauptbereich in ein „…“-Menü verschieben.
- Gleiches Verhalten wie heute: Werte werden vom Monitor bestätigt, Regler senden beim Loslassen, Sperren (HDR, PiP aus) bleiben sichtbar.

## Nicht-Ziele

- Kein Umbau des Hauptfensters (eigene, spätere Runde).
- Keine neuen Monitorfunktionen außer den PiP-Steuerungen, die das Hauptfenster schon hat.
- Keine Änderung an USB-Protokoll, Integrationen oder Update-Mechanik.

## Anti-Ziele (wäre ein Fehlschlag, auch wenn es technisch läuft)

- Die Menüleiste wird länger oder unübersichtlicher als heute.
- Ein Klick löst stillschweigend etwas anderes aus als angezeigt (z. B. Farbfeld wirkt ausgewählt, aber die LEDs zeigen etwas anderes).
- Ein Quellen- oder Tauschbefehl unterbricht ohne Vorwarnung die USB-Verbindung.

## Ansätze

1. **SwiftUI im bestehenden `NSPopover` – gewählt.** Inhalt wird per `NSHostingController` in SwiftUI gebaut. Liefert Material-Kacheln, Segment-Schalter, Eckwähler und Animationen mit wenig Code. Die vorhandene Callback-Schnittstelle von `MenuBarController` bleibt, dahinter liegt ein `ObservableObject`-Modell. Nachteil: Mischung aus AppKit und SwiftUI; „Senden beim Loslassen“ muss über `onEditingChanged` umgesetzt werden.
2. **Reines AppKit, neu gestaltet.** Einheitlich mit dem restlichen Code, aber Kacheln, Farbfelder und Eckwähler wären eigene gezeichnete Views; deutlich mehr Code, Look schwerer zu treffen.
3. **Echtes `NSMenu` mit eingebetteten Views.** Ausgeschlossen: keine Kachel-Anordnung möglich, passt nicht zur gewählten Variante A.

Der Benutzer hat Variante A (Kontrollzentrum, siehe Entwurf `menubar-directions.html`) und Ansatz 1 gewählt.

## Aufbau (von oben nach unten)

Breite ca. 320 pt, Höhe ergibt sich aus dem Inhalt (Ziel: deutlich unter heutigen 730 pt).

1. **Kopfzeile:** Statuspunkt (grün = verbunden, grau = getrennt/verbindet, orange = Fehler), „Evnia 49M2C8900“, rechts kurzer Verbindungstext und „…“-Knopf. Während einer Übertragung ein kleiner Fortschrittsindikator.
   - „…“-Menü: Werte aktualisieren · Integrationen … · App-Einstellungen … · Nach Updates suchen … · Trennlinie · Evnia Control beenden.
2. **Regler-Kachel:** Helligkeit (☀︎) und Lautstärke (🔈) als breite Regler in Prozent, Wert sichtbar. Senden beim Loslassen. Stumm als runder Knopf rechts neben der Lautstärke (blau = stumm). Bei HDR ist der Helligkeitsregler deaktiviert mit Hinweis „HDR – Helligkeit gesperrt“.
3. **Zwei halbe Kacheln:**
   - Bildmodus: Auswahlfeld, Optionen wie heute (bei HDR nur HDR-Modi, sonst nur SDR-Modi, gefiltert nach Funktionsliste).
   - Statuslicht: Schalter für die Integrationen (an/aus) und darunter der aktuelle Status (`integrations.summary`), einzeilig gekürzt, voller Text als Tooltip.
4. **Ambiglow-Kachel:**
   - Überschrift „Ambiglow“, rechts der aktuelle Zustand („Video folgen“, „Eigene Farbe vom Mac“, „App-Status vom Mac“).
   - Runde Farbfelder: Warmweiß, Blau, Rot, Grün, Farbrad (eigene Farbe), ⟲ (zurück an Monitorsteuerung).
   - Farbrad öffnet die macOS-Farbauswahl (`NSColorPanel`); Änderungen werden entprellt (~0,4 s nach der letzten Änderung) gesendet und mit dem Farbfeld im Hauptfenster synchronisiert.
   - Auswahlfeld „Effekte“ mit den eingebauten Lichtmodi des Monitors (heutige `ambiMode`-Liste).
   - Markierung: das zuletzt gesendete Farbfeld ist nur markiert, solange die eigene Farbe aktiv ist; ⟲ ist markiert, wenn der Monitor die LEDs steuert; bei aktivem Statuslicht ist kein Farbfeld markiert. Wurde die eigene Farbe im Hauptfenster gesetzt, ist das Farbrad markiert.
   - Farben nutzen wie heute die Lichtstärke aus dem Hauptfenster.
5. **Bild-im-Bild-Kachel:**
   - Überschrift „Bild im Bild“, rechts „Quelle: …“.
   - Segment-Schalter Aus | PiP | PbP (nur die von der Funktionsliste angebotenen Modi).
   - Bei PiP: Eckwähler (stilisierter 32:9-Monitor mit vier anklickbaren Ecken, gewählte Ecke blau), Größe als Vier-Segment-Schalter (Standard · Klein · Mittel · Groß), zweite Quelle als Auswahlfeld.
   - Bei PbP: Eckwähler und Größe ausgeblendet (animiert), zweite Quelle bleibt.
   - „⇄ Bilder tauschen“ nur bei PiP/PbP aktiv.
   - Bei „Aus“ ist nur der Segment-Schalter sichtbar.
6. **Fußzeile:** Meldungszeile (Fortschritt, Bestätigung, Fehler; Fehler orange) und Knopf „App öffnen“.

## Verhalten

- Alle Bedienelemente wenden direkt an, ohne Rückfrage – auch PiP ein/aus, Quelle, Größe, Position.
- Ausnahme „Bilder tauschen“: einmalige Bestätigung per `NSAlert` mit „Nicht mehr fragen“ (Unterdrückungs-Checkbox), gespeichert in `UserDefaults` unter `menubar.swapConfirmed`. Das Popover schließt vor dem Dialog.
- Während `busy` sind die Bedienelemente deaktiviert, die Kacheln bleiben sichtbar.
- Ohne Verbindung: Kacheln deaktiviert, Kopfzeile grau mit dem Verbindungstext aus `AppDelegate`.
- ⌥⌘E und Klick auf das Menüleistensymbol öffnen/schließen wie bisher; beim Öffnen werden die Werte wie heute neu gelesen.
- Hell- und Dunkelmodus werden über System-Materialien und -Farben unterstützt.
- VoiceOver: jedes Bedienelement hat eine Beschriftung (wie heute „Menübar: …“); der Eckwähler ist als Auswahlgruppe mit den vier Positionsnamen zugänglich.

## Technische Eckpunkte (entschieden)

- **Dateien:**
  - `Sources/MenuBarModel.swift` – reines Modell ohne SwiftUI: leitet aus `quickState`, `caps`, `ledReady`, `ownColor`, `statusLight`, `busy`, Verbindungstext und Meldung die Anzeige ab (Prozentwerte, HDR-Sperre, Bildmodus-Optionen, PiP-Modus/Quelle/Größe/Ecke, markiertes Farbfeld, Freigaben). Testbar.
  - `Sources/MenuBarView.swift` – SwiftUI-Views (Kacheln, Farbfelder, Eckwähler).
  - `Sources/MenuBarController.swift` – `NSPopover` mit `NSHostingController`, behält die öffentliche Schnittstelle (`onSet`, `onColor`, `onRelease`, `onRefresh`, `onShowWindow`, `onShowIntegrations`, `onToggleIntegrations`, `onCheckUpdates`, `onShowAppSettings`, `onOpen`, `update(...)`, `setBusy`, `setMessage`, `setIntegrationStatus`, `setUpdateAvailable`, `toggle`, `popover`). `update(...)` bekommt zusätzlich den Verbindungstext.
- **Modell:** `ObservableObject` mit `@Published` (Ziel macOS 13, daher kein `@Observable`).
- **PiP-Werte:** `quickControlCodes` um `0xa5` (Modus), `0xec` (Größe/Position, gepackt) und `0x60` (Eingänge, gepackt) erweitern. Anzeige über die vorhandenen `ControlSpec.extract`; Senden über die vorhandenen IDs `pip`, `pipInput`, `pipSize`, `pipPosition`, `swap` via `onSet` → `applyQuickSetting` → `applySetting` → `Monitor.changeSetting`, das die zusammengehörige PiP-Konfiguration bereits korrekt schreibt und bestätigt.
- **Ecken-Zuordnung:** 1 = oben rechts, 2 = unten rechts, 3 = oben links, 4 = unten links (laut Katalog).
- **Quellen-Optionen:** über `caps.allowedChoices` für `pipInput`, Modi über `allowedChoices` für `pip`.
- **Build:** `build.sh` linkt zusätzlich `-framework SwiftUI`.
- **Vorschau:** Mit `--ui-preview` zeigt die Schnellsteuerung Beispielwerte (verbunden, SDR, PiP oben rechts, mittlere Größe, HDMI 1), damit sich das Layout ohne Monitor prüfen lässt.

## Tests

- Neue Offline-Tests für `MenuBarModel`: HDR-Sperre, Prozent-Umrechnung, Bildmodus-Filter, PiP-Modus/Quelle/Größe/Ecke aus gepackten Werten, Ausblenden bei PbP/Aus, markiertes Farbfeld je Zustand, deaktivierte Bedienung bei `busy` und ohne Verbindung.
- Sichtprüfung im `--ui-preview`-Modus per Screenshot (hell und dunkel).
- Live am Monitor: Helligkeit, Stumm, Bildmodus, Farbfeld + ⟲, PiP ein/aus, Ecke, Größe, Quelle, Tauschen (mit Bestätigung).

## Dem Umsetzenden überlassen

- Genaue Abstände, Schriftgrößen, Kachelradien, Symbole (SF Symbols bevorzugt statt Emoji).
- Genaue Werte der Schnellfarben Rot und Grün (Warmweiß und Blau wie heute).
- Ob der Statuspunkt bei laufender Übertragung pulsiert oder ein Spinner erscheint.
