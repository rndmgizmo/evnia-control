# Status-Integrationen · Prototyp 0.6

Evnia Control kann Ambiglow als Verfügbarkeits-, Anruf- und Mikrofonanzeige verwenden. Die Anbindungen sind Datenmodule; weitere Apps lassen sich ohne Änderung des Monitorcodes ergänzen.

## Einschalten

1. In Evnia Control **Integrationen** öffnen und die gewünschten Quellen auswählen.
2. Für die lokale Teams-/Discord-Erkennung über **Bedienungshilfen freigeben …** die macOS-Einstellung öffnen und Evnia Control selbst freigeben. Die Berechtigung erlaubt grundsätzlich Zugriff auf Oberflächen anderer Apps; dieser Prototyp verwendet nur Metadaten von Anruf-, Mikrofon- und eigenen Profilschaltflächen der ausgewählten Apps. Er zeichnet weder Audio noch Chattexte auf, sendet keine Inhalte ins Netz und betätigt keine Anruftasten.
3. **App-Status mit Ambiglow anzeigen** einschalten.
4. Einen tatsächlichen Anruf prüfen: Mikrofon an, stumm, wieder an und Gespräch beenden. Die Übersicht nennt den erkannten Zustand jeder Quelle.

Die voreingestellten Farben sind Rot für ein offenes Mikrofon und Gelb für stumm, jeweils mit 35 % Lichtstärke. Farben und Lichtstärke sind veränderbar. Der Lichttest prüft die LED-Strecke für fünf Sekunden; er simuliert keinen echten Teams-/Discord-Anruf.

Das Statuslicht sichert die vorherigen LED-Steuerregister und den Frame vor der ersten Übernahme. Statuswechsel behalten diese Sicherung bei. Ohne aktiven Status, beim Ausschalten oder beim Beenden der App wird sie wiederhergestellt. Eine eigene Farbe vom Mac wird dabei ebenfalls berücksichtigt. Eine manuelle Ambiglow-Änderung schaltet die Automatik aus. Eine App mit offenem Mikrofon hat Vorrang gegenüber einem stummgeschalteten Anruf einer anderen App.

## Allgemeiner Teams-Status

**Allgemeinen Teams-Status anzeigen** ist standardmäßig eingeschaltet und wirkt nur zusammen mit der aktivierten Teams-Quelle und dem Hauptschalter. Die eigene zugängliche Profil-Schaltfläche oder die aktuelle Statuszeile im eigenen Konto-Menü liefert die Präsenz, ohne Anmeldung an einem zusätzlichen Dienst.

- Verfügbar / Available → Grün.
- Beschäftigt / Busy oder Nicht stören / Do not disturb → Rot.
- Abwesend / Away oder Bin gleich zurück / Be right back → Gelb.
- Offline, fehlende oder widersprüchliche Angaben → keine Farbübernahme.

Anrufe haben Vorrang: Mikrofon an, dann Mikrofon stumm, dann allgemeine Präsenz. Nach Gesprächsende erscheint wieder die allgemeine Präsenz, wenn sie erkennbar ist. Die drei Präsenzfarben sind fest; die gemeinsame Lichtstärke ist einstellbar. Die Anruffarben bleiben separat anpassbar. Die Menüleiste zeigt den aktiven Status. Vorschauknöpfe testen jede Farbe für fünf Sekunden.

Es zählen ausschließlich vollständige Statusangaben an der eigenen Profil-Schaltfläche oder der aktuellen Statuszeile im eigenen Konto-Menü. Die angebotenen Statusoptionen, Kontaktstatus und Chattexte werden nicht als eigene Präsenz gewertet. Ein unklarer Anruf wird nicht durch eine grüne Verfügbarkeit ersetzt. Das Teams-Fenster muss für macOS zugänglich bleiben; nach App- oder Sprachänderungen können angepasste Regeln nötig sein. Teams steuert die Präsenz selbst, Evnia ändert sie nicht.

## Erkennungsstand und Grenzen

**Teams und Discord: lokale Erkennung, Beta.** Die mitgelieferten deutschen/englischen Regeln werten gemeinsam eine Anruf-Endetaste und eine eindeutige Mikrofontaste aus. Ein Mute-Schalter allein beweist keinen Anruf. Widersprüche, fehlende Steuerelemente, Zeitüberschreitungen und unvollständige Abfragen liefern „nicht eindeutig erkennbar“. Änderungen müssen zweimal hintereinander erkannt werden. Pro App ist die Abfrage auf 1.800 Elemente und ungefähr 0,65 Sekunden begrenzt; einzelne Systemaufrufe können diese Grenze etwas überschreiten. Die Abfrage läuft getrennt vom Monitorzugriff und wird höchstens einmal pro Sekunde angestoßen.

Die Steuerung muss für macOS zugänglich sein. Minimierte, geschlossene, veränderte oder nicht zugängliche Anruffenster können keine verlässlichen Zustände liefern. Dies ist kein garantiertes Busylight und keine Aufnahme- oder Datenschutzkontrolle. Die Anzeige folgt dem gemeldeten Stummzustand, nicht tatsächlichem Audiofluss, Push-to-talk, Server-Stummschaltung oder einer mechanischen Mikrofontaste.

Das Teams-Modul unterstützt die nativen Bundle-IDs und die auf diesem Mac gefundene Teams-PWA in Brave. Andere Browser-/Profil-Installationen können andere Bundle-IDs haben. Ein angepasstes Modul mit derselben ID kann importiert werden; die Quelle muss anschließend erneut aktiviert werden.

Es wird keine nichtöffentliche Teams-API und kein Discord-Benutzertoken verwendet. Die frühere lokale Teams-API wird laut [Elgato](https://help.elgato.com/hc/en-us/articles/26249796361613-How-to-pair-Stream-Deck-plugin-with-Microsoft-Teams) nicht mehr unterstützt. Discord verlangt für `rpc.voice.read` laut [OAuth-Dokumentation](https://discord.com/developers/docs/topics/oauth2) eine eigene Freigabe. Ein späterer offizieller Adapter kann seine Zustände über dieselbe Ereignisschnittstelle liefern.

## Eigene Module

Eine JSON-Datei über **Modul importieren …** auswählen. Höchstens 24 Module, jeweils maximal 32 KB. Neue oder ersetzte Module werden zunächst deaktiviert. Das Format enthält keine Skripte, Shell-Kommandos oder frei wählbaren Monitorbefehle. Nicht bekannte Felder werden abgelehnt. Das Schema steht in `schema.json`.

### Lokale Erkennungsregeln

`teams.json` und `discord.json` sind vollständige Beispiele. Für eine weitere App eine eigene ID und deren Bundle-ID einsetzen. Die Phrasen sind Beschriftungen zugänglicher Schaltflächen, keine Suchbegriffe für Chats.

- `callButtons`: Beschriftungen zum Verlassen/Beenden eines Anrufs.
- `mutedButtons`: Aktion zum **Aufheben** der Stummschaltung; sie zeigt einen aktuell stummen Zustand an.
- `unmutedButtons`: Aktion zum **Stummschalten**; sie zeigt ein aktuell offenes Mikrofon an.
- `muteToggleLabels`: explizite Mute-Schalter, deren zugänglicher Wert `1` stumm und `0` offen bedeutet. Nicht für Apps verwenden, deren Wert stattdessen „Mikrofon eingeschaltet“ bedeutet.

Optional ergänzt `presenceRules` die Felder `profilePrefixes`, `profileMenuNames`, `profileSuffixes`, `available`, `busy`, `away` und `offline` (jeweils Phrasenlisten). Beschriftungen müssen mit einem eigenen Profilpräfix plus Leerzeichen beginnen. Alternativ dürfen Statuszeilen mit einem Profilsuffix enden, wenn sie innerhalb eines exakt benannten eigenen Konto-Menüs (`profileMenuNames`) liegen. Der restliche Status muss vollständig einer Zustandsphrase entsprechen. `teams.json` ist ein vollständiges Beispiel. Alte Module ohne dieses Feld funktionieren unverändert. Insgesamt sind maximal 60 Phrasen pro Modul zulässig.

Phrasen werden ohne Beachtung der Großschreibung verglichen. Nachgestellte Hilfe und Tastenkürzel sind möglich. `Mute` passt nicht auf `Unmute`. Werden offene und stumme Signale gleichzeitig gefunden, gilt der Zustand als unklar. Module anderer Sprachen können eigene Phrasen ergänzen.

### Ereignisadapter

`custom-example.json` ist eine Vorlage mit `kind: "event"`. Ein Adapter kann eine offizielle App-Schnittstelle, ein eigenes Plug-in oder eine andere Statusquelle verwenden und das Ergebnis lokal an Evnia melden. Hierzu sind keine Bedienungshilfen nötig.

1. Eigenes Ereignismodul importieren und aktivieren; das Statuslicht einschalten.
2. Im Integrationen-Bereich die Ereignisquelle auswählen und **Ereignis-Link kopieren** drücken.
3. Im Link den Parameter `state` setzen. Mögliche Werte: `inCall`, `muted`, `available`, `busy`, `away`, `offline`, `idle`.
4. Während des Anrufs den Zustand regelmäßig erneuern, beispielsweise alle fünf Sekunden. `ttl` ist die Lebensdauer in Sekunden: 2 bis 60, Standard 15. Bei ausbleibenden Ereignissen endet die Farbübernahme. `idle` und `offline` geben sie frei, sofern keine andere Quelle einen aktiven Status meldet.

Der kopierte Link enthält einen privaten Schlüssel für diese lokale Installation. Ihn nur an die eigenen Adapter weitergeben. Quellen können keine anderen Modul-IDs und keine eingebauten AX-Module überschreiben. Unbekannte, deaktivierte oder fehlerhafte Quellen lösen keine Übernahme aus; deaktivierte Automatik wird durch Links nicht eingeschaltet.

Beispiel für ein eigenes Skript auf dem Mac (den kopierten Schlüssel einsetzen):

```sh
export EVNIA_STATUS_KEY='SCHLUESSEL_AUS_DEM_KOPIERTEN_LINK'
open -g "evnia-control://status?source=my-app&state=inCall&ttl=15&key=${EVNIA_STATUS_KEY}"
open -g "evnia-control://status?source=my-app&state=muted&ttl=15&key=${EVNIA_STATUS_KEY}"
open -g "evnia-control://status?source=my-app&state=idle&key=${EVNIA_STATUS_KEY}"
```

`open -g` lässt Evnia im Hintergrund. Native macOS-Adapter können den Link mit `NSWorkspace` und einer Open-Konfiguration mit `activates = false` öffnen. Der URL-Handler empfängt ausschließlich Statusereignisse. Es läuft kein HTTP-Server und kein Port wird im Netzwerk geöffnet. Andere lokale Programme müssen ihre Events selbst integrieren; Teams/Discord senden diese Links nicht von allein.

## Prüfungen

- `Tests/Integrations/run.sh`: deutsche/englische Teams-/Discord-Anruf- und Präsenzbeispiele, eigene Profilzuordnung, Mehrdeutigkeit, Anrufpriorität, Entprellung, Ereignisvalidierung, Modulgrenzen, LED-Wiederherstellung und Fehlerbehandlung mit einem simulierten Monitor.
- `Tests/IntegrationHardware/main.swift`: bewusster Hardwaretest, der die Farben kurz ändert und anschließend die Beleuchtung zurückgibt. Grafische App vorher beenden.
- Echte Teams-/Discord-Anrufe sind erst nach macOS-Freigabe und gemeinsamem Live-Test als geprüft anzusehen. Die Beispiele allein belegen keine Erkennung in einer bestimmten App-Version.


## Teams Desktop und PWA (ab 0.7)

Das mitgelieferte Teams-Modul umfasst Teams Desktop (`com.microsoft.teams2`), Teams Classic (`com.microsoft.teams`) und die eingerichtete Brave-PWA. Die App zeigt beim laufenden Status die erkannte Variante an; beim gleichzeitigen Betrieb haben offene Mikrofone Vorrang. Ein unlesbarer Client verhindert eine irreführende reine Präsenzanzeige. Anruftasten und Mikrofonzustand müssen zum selben Fenster gehören. Ein leeres, vollständig auslesbares Nebenfenster blockiert die Präsenzanzeige nicht.

**Teststand:** PWA live getestet. Für die native Teams-App sind Kennungen, deutsche/englische Beschriftungen und die gemeinsame begrenzte Accessibility-Auswertung vorbereitet. Die Desktop-Kompatibilität wurde mit ausdrücklich synthetischen Kontrollbäumen geprüft, einschließlich WebArea, separatem Meetingfenster, leerem Nebenfenster, Profilmenü und Timeouts. Dies ersetzt keinen Live-Test mit installiertem Teams. Die App klickt keine Teams-Steuerungen und liest keine Chattexte oder Fenstertitel. Unerreichbare bzw. widersprüchliche Zustände bleiben unbekannt.

Module können optional `clients` als Liste von Objekten mit `name` und `bundleIdentifiers` enthalten. Die Kennungen müssen Teil der bereits freigegebenen `bundleIdentifiers` des Moduls sein; dadurch wird der Zugriff nicht erweitert. Bestehende Module ohne dieses optionale Feld bleiben kompatibel.
