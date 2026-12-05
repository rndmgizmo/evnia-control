import Foundation

struct Choice { let value: Int; let title: String }
struct ControlSpec {
    let id: String
    let title: String
    let code: Int
    var choices: [Choice] = []
    var range: ClosedRange<Int> = 0...100
    var mask: Int = 0xffff
    var shift: Int = 0
    var hdrLocked = false
    var warning: String? = nil
    var note: String = ""
    var readOnly = false
    var action = false
    var eqBand: Int? = nil
    func extract(_ raw: Int) -> Int { (raw & mask) >> shift }
    func merge(_ value: Int, original: Int) -> Int { (original & (0xffff ^ mask)) | ((value << shift) & mask) }
}
struct ControlPage { let title: String; let symbol: String; let controls: [ControlSpec]; let note: String }

func choices(_ items: [(Int, String)]) -> [Choice] { items.map { Choice(value: $0.0, title: $0.1) } }
let onOff = choices([(0,"Aus"),(1,"Ein")])
let connectionWarning = "Die Änderung kann Bildsignal oder USB-Geräte auf eine andere Quelle umschalten. Falls die Verbindung abbricht, am Monitor wieder USB-C als Eingang und KVM-Quelle wählen."

let controlPages: [ControlPage] = {
    func c(_ id: String, _ title: String, _ code: Int, _ opts: [(Int,String)]) -> ControlSpec {
        ControlSpec(id: id, title: title, code: code, choices: choices(opts))
    }
    func toggle(_ id: String, _ title: String, _ sub: Int) -> ControlSpec {
        ControlSpec(id: id, title: title, code: 0xe2a000 | sub, choices: onOff)
    }
    let input = [(15,"DisplayPort"),(17,"HDMI 1"),(18,"HDMI 2"),(21,"USB-C")]
    return [
        ControlPage(title: "Bild", symbol: "sun.max", controls: [
            c("image","SmartImage / HDR",0xdc,[(0,"Standard"),(1,"FPS"),(3,"Film"),(4,"Spiel 1"),(5,"Spiel 2"),(6,"Rennen"),(7,"RTS"),(8,"Sparmodus"),(11,"LowBlue"),(14,"EasyRead"),(17,"Konsole"),(32,"HDR aus"),(33,"HDR Spiel"),(34,"HDR Film"),(35,"HDR Vivid"),(36,"HDR Persönlich"),(48,"HDR True Black"),(50,"HDR Vivid"),(51,"HDR Spitze")]),
            ControlSpec(id:"brightness",title:"Helligkeit",code:0x10,hdrLocked:true),
            ControlSpec(id:"contrast",title:"Kontrast",code:0x12),
            ControlSpec(id:"sharpness",title:"Schärfe",code:0x87),
            c("temperature","Farbtemperatur",0x14,[(2,"Nativ"),(4,"5000 K"),(5,"6500 K"),(6,"7500 K"),(7,"8200 K"),(8,"9300 K"),(10,"11500 K"),(11,"Benutzer-RGB"),(13,"Voreinstellung")]),
            c("gamut","Farbraum",0xe2a020,[(0,"Standard"),(2,"sRGB"),(3,"Adobe RGB"),(4,"DCI-P3"),(15,"Nativ")]),
            c("gamma","Gamma",0x72,[(80,"1,8"),(100,"2,0"),(120,"2,2"),(140,"2,4"),(160,"2,6")]),
            ControlSpec(id:"red",title:"Rot-Anteil",code:0x16),
            ControlSpec(id:"green",title:"Grün-Anteil",code:0x18),
            ControlSpec(id:"blue",title:"Blau-Anteil",code:0x1a),
            c("light","HDR-Lichtverstärkung",0xe2a03d,[(0,"Aus"),(1,"1"),(2,"2"),(3,"3")]),
            c("colorBoost","HDR-Farbverstärkung",0xe2a03e,[(0,"Aus"),(1,"1"),(2,"2"),(3,"3")])
        ], note:"Die Auswahl folgt der vom Monitor gemeldeten Funktionsliste. HDR setzt ein HDR-Signal von macOS voraus. „HDR Spitze“ ist im fotografierten OSD sichtbar, wird von dieser Firmware aber nicht in der Schnittstelle angeboten."),
        ControlPage(title: "Spiel", symbol: "gamecontroller", controls: [
            toggle("adaptive","Adaptive Sync",0x40),
            c("crosshair","Fadenkreuz",0xe2a004,[(0,"Aus"),(1,"Ein"),(2,"Intelligent")]),
            ControlSpec(id:"shadow",title:"Starke Schattenverstärkung",code:0xe2a044,choices:choices([(0,"Aus"),(1,"1"),(2,"2"),(3,"3")]),hdrLocked:true),
            ControlSpec(id:"sniper",title:"Intelligenter Scharfschütze",code:0xe2a006,choices:choices([(0,"Aus"),(1,"1×"),(2,"1,5×"),(3,"2×")]),hdrLocked:true),
            c("sniperPosition","Scharfschütze: Position",0xe2a025,[(0,"Mitte"),(1,"Oben")]),
            toggle("lag","Low Input Lag",7),
            ControlSpec(id:"frame",title:"SmartFrame",code:0xe2a008,choices:onOff,hdrLocked:true),
            ControlSpec(id:"frameSize",title:"SmartFrame: Größe",code:0xe2a009,range:1...7),
            ControlSpec(id:"frameLight",title:"SmartFrame: Helligkeit",code:0xe2a00a),
            ControlSpec(id:"frameContrast",title:"SmartFrame: Kontrast",code:0xe2a00b),
            ControlSpec(id:"frameX",title:"SmartFrame: Horizontal",code:0xe2a00c,range:1...8),
            ControlSpec(id:"frameY",title:"SmartFrame: Vertikal",code:0xe2a00d,range:1...8)
        ], note:"Einige Spielhilfen sind bei HDR, PIP/PBP oder anderen aktiven Spielhilfen gesperrt. Änderungen werden vom Monitor zurückgelesen."),
        ControlPage(title: "Ambiglow", symbol: "lightbulb", controls: [
            c("ambiMode","Lichtmodus des Monitors",0xe2a019,[(0,"Aus"),(1,"Video folgen"),(2,"Audio folgen"),(3,"Farbwechsel"),(4,"Farbwelle"),(5,"Atmen"),(6,"Sternennacht"),(7,"Statisch")]),
            c("ambiColor","Farbvoreinstellung",0xe2a01a,[(0,"Regenbogen"),(1,"Weiß"),(2,"Rot"),(3,"Rosé"),(4,"Magenta"),(5,"Violett"),(6,"Blau"),(7,"Azur"),(8,"Cyan"),(9,"Aqua"),(10,"Grün"),(11,"Birne"),(12,"Gelb"),(13,"Orange")]),
            c("ambiZone","Lichtbereiche",0xe2a01b,[(0,"Alle Bereiche"),(2,"Mitte"),(4,"Drei Seiten")]),
            c("ambiBrightness","Lichthelligkeit",0xe2a01c,[(0,"Hell"),(1,"Heller"),(2,"Am hellsten")]),
            c("ambiSpeed","Geschwindigkeit",0xe2a01d,[(0,"Langsam"),(1,"Normal"),(2,"Schnell")])
        ], note:"Oben steuerst du die eingebauten Effekte des Monitors. Die freie Farbe darunter wird direkt vom Mac an die LEDs gesendet und beim Beenden zurückgegeben. Effektparameter hängen vom gewählten Lichtmodus ab."),
        ControlPage(title: "Eingang", symbol: "rectangle.connected.to.line.below", controls: [
            ControlSpec(id:"input",title:"Haupteingang",code:0x60,choices:choices(input),mask:0xff,warning:connectionWarning),
            ControlSpec(id:"autoInput",title:"Automatische Eingangswahl",code:0xed,choices:onOff),
            ControlSpec(id:"pip",title:"PIP / PBP",code:0xa5,choices:choices([(0,"Aus"),(256,"Bild im Bild (PIP)"),(512,"Bild neben Bild (PBP)")]),warning:"PIP/PBP kann Auflösung, Bildaufteilung und verfügbare Spielmodi ändern. Die zweite Quelle muss angeschlossen sein."),
            ControlSpec(id:"pipInput",title:"Zweite Bildquelle",code:0x60,choices:choices([(33,"HDMI 1"),(34,"HDMI 2"),(47,"DisplayPort"),(53,"USB-C")]),mask:0xff00,shift:8),
            ControlSpec(id:"pipSize",title:"PIP: Größe",code:0xec,choices:choices([(0,"Standard"),(1,"Klein"),(2,"Mittel"),(3,"Groß")]),mask:0xff),
            ControlSpec(id:"pipPosition",title:"PIP: Position",code:0xec,choices:choices([(1,"Oben rechts"),(2,"Unten rechts"),(3,"Oben links"),(4,"Unten links")]),mask:0xff00,shift:8),
            ControlSpec(id:"swap",title:"Bildquellen tauschen",code:0xf6,warning:connectionWarning,action:true)
        ], note:"Eingang und PIP/PBP werden als zusammengehörige Monitoreinstellungen übertragen. Ein Wechsel auf eine unverbundene Quelle kann das Bild unterbrechen."),
        ControlPage(title: "Audio", symbol: "speaker.wave.2", controls: [
            ControlSpec(id:"volume",title:"Monitorlautstärke",code:0x62),
            c("mute","Stumm",0x8d,[(1,"Ein"),(2,"Aus")]),
            c("audioMode","Audiomodus",0xe2a000,[(64,"Standard"),(65,"Spiel"),(66,"Klassik"),(67,"Rock"),(68,"Live"),(69,"Theater"),(70,"Aus"),(71,"Sport & Rennen"),(72,"RPG & Abenteuer"),(73,"Shooter & Action"),(74,"Film"),(75,"Musik"),(76,"Persönlich")]),
            c("audioInput","Audio-Signalquelle",0xe0,[(1,"HDMI 1"),(2,"HDMI 2"),(3,"DisplayPort"),(5,"USB-C")])
        ] + (0..<5).map { ControlSpec(id:"eq\($0)",title:["EQ · 100 Hz","EQ · 300 Hz","EQ · 1 kHz","EQ · 3 kHz","EQ · 10 kHz"][$0],code:0xe2a039,range:0...16,eqBand:$0) }, note:"Diese Regler steuern die Lautsprecher und Klangverarbeitung des Monitors. Die Audio-Signalquelle lässt sich abhängig von PIP/PBP auswählen. Der Equalizer verwendet den vom Monitor gemeldeten Wertebereich."),
        ControlPage(title: "System", symbol: "gearshape", controls: [
            c("hdmi1","HDMI 1: maximale Bildrate",0xe2a03a,[(0,"120 Hz"),(5,"240 Hz")]),
            c("hdmi2","HDMI 2: maximale Bildrate",0xe2a03b,[(0,"120 Hz"),(5,"240 Hz")]),
            ControlSpec(id:"usbSpeed",title:"USB-C-Modus",code:0xe2a012,choices:choices([(0,"USB 2.0 · hohe Auflösung"),(1,"USB 3.2 · hohe Datenrate")]),warning:connectionWarning),
            toggle("usbStandby","USB im Standby",0x13),
            ControlSpec(id:"kvm",title:"KVM-Quelle",code:0xe2a015,choices:choices([(0,"Automatisch"),(1,"USB Up"),(2,"USB-C")]),warning:connectionWarning,note:"Modellspezifische Zuordnung für den 49M2C8900; der Quellenwechsel wurde nicht automatisch getestet."),
            toggle("smartPower","Smart Power",0x16),
            c("scaling","Intelligente Größe",0x86,[(1,"1:1"),(2,"Vollbild"),(4,"16:9"),(18,"19 Zoll"),(19,"19 Zoll breit"),(20,"22 Zoll breit"),(21,"18,5 Zoll breit"),(22,"19,5 Zoll breit"),(23,"20 Zoll breit"),(24,"21,5 Zoll breit"),(25,"23 Zoll breit"),(26,"24 Zoll breit"),(27,"27 Zoll breit"),(35,"4:3")]),
            c("overscan","Overscan",0xda,[(0,"Aus"),(2,"Ein")]),
            ControlSpec(id:"osdX",title:"OSD: Horizontal",code:0xe2a00e),
            ControlSpec(id:"osdY",title:"OSD: Vertikal",code:0xe2a00f),
            ControlSpec(id:"osdAlpha",title:"OSD: Transparenz",code:0xe2a010,range:0...4),
            c("osdTime","OSD: Anzeigedauer",0xe2a011,[(0,"5 s"),(1,"10 s"),(2,"20 s"),(3,"30 s"),(4,"60 s")]),
            ControlSpec(id:"powerLED",title:"Strom-LED",code:0xf2,range:0...4),
            c("language","OSD-Sprache",0xcc,[(1,"Chinesisch traditionell"),(2,"Englisch"),(3,"Französisch"),(4,"Deutsch"),(5,"Italienisch"),(6,"Japanisch"),(7,"Koreanisch"),(8,"Portugiesisch"),(9,"Russisch"),(10,"Spanisch"),(11,"Schwedisch"),(12,"Türkisch"),(13,"Chinesisch vereinfacht"),(14,"Portugiesisch (Brasilien)"),(18,"Tschechisch"),(20,"Niederländisch"),(22,"Finnisch"),(23,"Griechisch"),(26,"Ungarisch"),(30,"Polnisch"),(36,"Ukrainisch")]),
            c("resolutionNotice","Auflösungshinweis",0xe9,[(0,"Aus"),(2,"Ein")]),
            toggle("cec","HDMI-CEC",0x17)
        ], note:"Die HDMI-Bildrate begrenzt die HDMI-Eingänge. Die aktuelle Bildrate am Mac wird weiterhin in macOS gewählt. USB- und KVM-Änderungen können die Steuerverbindung unterbrechen."),
        ControlPage(title: "OLED", symbol: "sparkles", controls: [
            c("orbit","Pixel Orbiting",0xe2a034,[(0,"Aus"),(2,"Langsam"),(3,"Normal"),(4,"Schnell")]),
            c("saver","Bildschirmschoner",0xe2a035,[(0,"Aus"),(2,"Langsam"),(3,"Schnell")]),
            toggle("autoWarning","Automatische Pflegehinweise",0x43),
            ControlSpec(id:"logo",title:"Logo-Schutz",code:0xe2a048,range:0...2),
            ControlSpec(id:"boundary",title:"Randabdunklung",code:0xe2a049,range:0...3),
            ControlSpec(id:"taskbar",title:"Taskleisten-Abdunklung",code:0xe2a04a,range:0...3),
            toggle("thermal","Temperaturschutz",0x4b),
            ControlSpec(id:"pixelCount",title:"Pixel-Refresh-Zähler",code:0xe2a054,readOnly:true),
            ControlSpec(id:"refresh",title:"Pixel Refresh starten …",code:0xe2a036,warning:"Der Monitor startet seine OLED-Pflege und kann das Bild für mehrere Minuten ausschalten. Nur starten, wenn du den Bildschirm jetzt nicht benötigst.",action:true)
        ], note:"Pflegevorgänge werden niemals automatisch gestartet. OLED-Betriebsstunden und Panel-Refresh-Zähler werden vorerst nicht angezeigt: Die Firmware liefert dafür teils unplausible oder nicht angekündigte Werte.")
    ]
}()
