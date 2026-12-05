import Foundation
import AppKit

if CommandLine.arguments.contains("--restore-hdr") {
    let monitor = Monitor()
    do {
        try monitor.writeRawControl(0xdc,value:48)
        Thread.sleep(forTimeInterval:3)
        guard try monitor.readControl(0xdc).current == 48 else { throw EvniaError.invalid("HDR True Black konnte nicht bestätigt werden.") }
        print("RESTORED HDR True Black, brightness=\(try monitor.brightness().current)")
        exit(0)
    } catch { print("RESTORE ERROR: \(error)"); exit(1) }
}
if CommandLine.arguments.contains("--protocol-test") {
    do {
        let map = try CapabilityMap("(model(49M2C8900)vcp(10 60(11 15 21 35) E2A019(00 07) A5 F7(42) E2A001(00 01 02 03 04) E2A039 EC(00 01 02 03)))")
        guard map.entries[0xe2a019] == [0,7], map.entries[0x60] == [17,21,33,53] else { throw EvniaError.invalid("Capability parser") }
        let specs = controlPages.flatMap(\.controls)
        let primary = specs.first { $0.id == "input" }!, secondary = specs.first { $0.id == "pipInput" }!
        guard primary.merge(17, original:0x2f15) == 0x2f11,
              secondary.merge(53,original:0x2f15) == 0x3515,
              primary.extract(0x2f15) == 21,
              map.allowedChoices(primary).map(\.value) == [17,21],
              map.allowedChoices(specs.first { $0.id == "pip" }!).map(\.value) == [0,256,512] else { throw EvniaError.invalid("Packed input encoding") }
        var response: [UInt8] = [0x6e,0x88,2,0,0x10,0,0,100,0,90]
        response.append(response.reduce(0x50, ^))
        guard try Monitor.parseVCP(response,expected:0x10).current == 90 else { throw EvniaError.invalid("Reply parser") }
        response[10] ^= 1
        var rejected = false
        do { _ = try Monitor.parseVCP(response,expected:0x10) } catch { rejected = true }
        guard rejected else { throw EvniaError.invalid("Bad checksum accepted") }
        print("PASS capabilities, advertised option filtering, packed input preservation, PIP mode options, reply checksum rejection")
        exit(0)
    } catch { print("FAIL: \(error)"); exit(1) }
}
if CommandLine.arguments.contains("--osd-check") {
    let monitor = Monitor()
    do {
        let caps = try CapabilityMap(monitor.capabilities())
        var records: [[String: Any]] = []
        for page in controlPages {
            for spec in page.controls {
                var record: [String: Any] = ["page":page.title,"id":spec.id,"title":spec.title,"code":String(format:"%06X",spec.code),"advertised":caps.supports(spec)]
                record["choices"] = caps.allowedChoices(spec).map { ["value":$0.value,"title":$0.title] as [String:Any] }
                if caps.supports(spec) && !spec.action {
                    do { let read = try monitor.readSetting(spec); record["current"] = spec.extract(read.current); record["maximum"] = read.maximum; record["readOK"] = true }
                    catch { record["readOK"] = false; record["error"] = String(describing:error) }
                }
                records.append(record)
            }
        }
        let report: [String: Any] = ["model":"49M2C8900","capabilities":caps.raw,"controls":records]
        print(String(decoding:try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]),as:UTF8.self))
        exit(0)
    } catch { print("ERROR \(error)"); exit(1) }
}
if CommandLine.arguments.contains("--osd-test") || CommandLine.arguments.contains("--osd-test-hdr") {
    let monitor = Monitor()
    var failed = false
    do {
        let caps = try CapabilityMap(monitor.capabilities())
        let originalMute = try monitor.readControl(0x8d).current
        let testIDs = CommandLine.arguments.contains("--osd-test-hdr") ? ["image"] : ["powerLED","osdAlpha","volume","ambiMode","image","eq0"]
        for id in testIDs {
            let spec = controlPages.flatMap(\.controls).first { $0.id == id }!
            guard caps.supports(spec) else { print("SKIP \(id): not advertised"); continue }
            let original = spec.extract(try monitor.readSetting(spec).current)
            let target: Int
            if id == "ambiMode" { target = original == 7 ? 0 : 7 }
            else if id == "image" { target = original == 48 ? 33 : 48 }
            else { target = original == spec.range.upperBound ? original - 1 : original + 1 }
            print("TEST \(id) original=\(original) target=\(target)"); fflush(stdout)
            do { print(try monitor.changeSetting(spec,to:target,caps:caps)) }
            catch { print("CHANGE FAILED \(id): \(error)"); failed = true }
            do {
                if id == "image" {
                    try monitor.writeRawControl(spec.code,value:original)
                    Thread.sleep(forTimeInterval:3)
                    guard try monitor.readControl(spec.code).current == original else { throw EvniaError.invalid("Bildmodus-Rückgabe nicht bestätigt.") }
                    print("RESTORED image: original=\(original) verified")
                } else { print("RESTORED \(id): " + (try monitor.changeSetting(spec,to:original,caps:caps))) }
            }
            catch { print("RESTORE FAILED \(id): \(error)"); failed = true }
            fflush(stdout)
        }
        // Some firmware unmutes when volume is changed. Restore this dependent state too.
        if try monitor.readControl(0x8d).current != originalMute {
            try monitor.writeRawControl(0x8d,value:originalMute)
            Thread.sleep(forTimeInterval:0.3)
        }
        guard try monitor.readControl(0x8d).current == originalMute else { throw EvniaError.invalid("Stummschaltung konnte nicht zurückgegeben werden.") }
        print("RESTORED mute: original=\(originalMute) verified")
    } catch { print("ERROR: \(error)"); failed = true }
    try? monitor.disconnect()
    exit(failed ? 1 : 0)
}
if CommandLine.arguments.contains("--survey") {
    let monitor = Monitor()
    do { print("CAPABILITIES " + (try monitor.capabilities())) } catch { print("CAPABILITIES ERROR: \(error)") }
    fflush(stdout)
    let standard = [0x10,0x12,0x14,0x16,0x18,0x1a,0x60,0x62,0x72,0x86,0x87,0x8d,0xa5,0xcc,0xda,0xdc,0xe0,0xe9,0xeb,0xec,0xed,0xf2,0xf7]
    let extended = [0,1,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,0x19,0x1a,0x1b,0x1c,0x1d,0x1e,0x20,0x25,0x34,0x35,0x3a,0x3b,0x3d,0x3e,0x3f,0x40,0x43,0x44,0x45,0x4d,0x4e,0x50,0x51,0x54,0x55].map { 0xe2a000 | $0 }
    for code in standard + extended {
        do { let value = try monitor.readControl(code); print(String(format: "%06X current=%d max=%d", code, value.current, value.maximum)) }
        catch { print(String(format: "%06X unavailable: ", code) + String(describing: error)) }
        fflush(stdout)
    }
    exit(0)
}
if CommandLine.arguments.contains("--brightness-test-sdr") {
    let monitor = Monitor()
    var originalMode: Int?
    var originalSDR: Brightness?
    var result: Int32 = 0
    do {
        let mode = try monitor.smartImage()
        guard mode == 0x30 || mode == 0x20 else { throw EvniaError.invalid("Test erwartet HDR True Black oder HDR aus.") }
        originalMode = mode
        print(String(format: "SMARTIMAGE original=%02X", mode)); fflush(stdout)
        try monitor.setSmartImageForTest(0x20)
        print("SMARTIMAGE HDR Off verified"); fflush(stdout)
        let b = try monitor.brightness(); originalSDR = b
        let target = b.current >= b.maximum / 2 ? max(0, b.current - max(1, b.maximum / 10)) : min(b.maximum, b.current + max(1, b.maximum / 10))
        print("BRIGHTNESS SDR original=\(b.current)/\(b.maximum) target=\(target)"); fflush(stdout)
        let checked = try monitor.setBrightness(raw: target, maximum: b.maximum)
        print("BRIGHTNESS SDR VERIFIED readback=\(checked.current)"); fflush(stdout)
        Thread.sleep(forTimeInterval: 3)
    } catch { print("TEST ERROR: \(error)"); result = 1 }
    if let b = originalSDR {
        do { _ = try monitor.setBrightness(raw: b.current, maximum: b.maximum); print("CLEANUP SDR brightness restored=\(b.current)") }
        catch { print("RESTORE ERROR: \(error)"); result = 1 }
    }
    if let mode = originalMode {
        do { try monitor.setSmartImageForTest(mode); print(String(format: "CLEANUP SmartImage restored=%02X", mode)) }
        catch { print("RESTORE ERROR: \(error)"); result = 1 }
    }
    exit(result)
}
if CommandLine.arguments.contains("--diagnose") {
    let monitor = Monitor()
    var failed = false
    do { let b = try monitor.brightness(); print("BRIGHTNESS current=\(b.current) max=\(b.maximum) percent=\(b.percent)") }
    catch { print("BRIGHTNESS ERROR: \(error)"); failed = true }
    do { print("AMBIGLOW: \(try monitor.prepareLighting())") }
    catch { print("AMBIGLOW ERROR: \(error)"); failed = true }
    for code: UInt8 in [0xdc, 0x14, 0x12, 0x62, 0x8d, 0xf2] {
        do { print(String(format: "VCP %02X: ", code) + (try monitor.readStandard(code)).map { String(format: "%02X", $0) }.joined(separator: " ")) }
        catch { print("VCP ERROR: \(error)") }
    }
    for screen in NSScreen.screens { print("SCREEN \(screen.localizedName) EDR current=\(screen.maximumExtendedDynamicRangeColorComponentValue) potential=\(screen.maximumPotentialExtendedDynamicRangeColorComponentValue)") }
    exit(failed ? 1 : 0)
}
if CommandLine.arguments.contains("--lighting-test") {
    let monitor = Monitor()
    var result: Int32 = 0
    do {
        print("AMBIGLOW \(try monitor.prepareLighting())"); fflush(stdout)
        for (name, rgb) in [("red", [UInt8(100),0,0]), ("green", [UInt8(0),100,0]), ("blue", [UInt8(0),0,100])] {
            try monitor.setColor(red: rgb[0], green: rgb[1], blue: rgb[2])
            print("AMBIGLOW \(name) transfer accepted (44 LEDs)"); fflush(stdout)
            if let read = try? monitor.readLEDFrame() {
                print("AMBIGLOW readback \(read == Array(repeating: rgb, count: 44).flatMap { $0 } ? "MATCH" : "DIFFERS")"); fflush(stdout)
            } else { print("AMBIGLOW frame readback unavailable"); fflush(stdout) }
            Thread.sleep(forTimeInterval: 4)
        }
    } catch { print("TEST ERROR: \(error)"); result = 1 }
    do { try monitor.releaseLighting(); print("CLEANUP Ambiglow control restored") }
    catch { print("RESTORE ERROR: \(error)"); result = 1 }
    exit(result)
}
if CommandLine.arguments.contains("--hardware-test") {
    let monitor = Monitor()
    var original: Brightness?
    var result = 0
    do {
        let b = try monitor.brightness(); original = b
        let target = b.current >= b.maximum / 2 ? max(0, b.current - max(1, b.maximum / 10)) : min(b.maximum, b.current + max(1, b.maximum / 10))
        print("BRIGHTNESS original=\(b.current)/\(b.maximum), test=\(target)"); fflush(stdout)
        let changed = try monitor.setBrightness(raw: target, maximum: b.maximum)
        print("BRIGHTNESS VERIFIED readback=\(changed.current)"); fflush(stdout)
        Thread.sleep(forTimeInterval: 2)
        _ = try monitor.setBrightness(raw: b.current, maximum: b.maximum)
        print("BRIGHTNESS RESTORED \(b.current)"); fflush(stdout)
        print("AMBIGLOW \(try monitor.prepareLighting())"); fflush(stdout)
        for (name, rgb) in [("red", [UInt8(100),0,0]), ("green", [UInt8(0),100,0]), ("blue", [UInt8(0),0,100])] {
            try monitor.setColor(red: rgb[0], green: rgb[1], blue: rgb[2])
            print("AMBIGLOW \(name) transfer accepted (44 LEDs)"); fflush(stdout)
            if let read = try? monitor.readLEDFrame() {
                print("AMBIGLOW readback \(read == Array(repeating: rgb, count: 44).flatMap { $0 } ? "MATCH" : "DIFFERS")"); fflush(stdout)
            } else { print("AMBIGLOW frame readback unavailable"); fflush(stdout) }
            Thread.sleep(forTimeInterval: 2)
        }
    } catch { print("TEST ERROR: \(error)"); result = 1 }
    if let b = original {
        do { _ = try monitor.setBrightness(raw: b.current, maximum: b.maximum); print("CLEANUP brightness verified restored=\(b.current)") }
        catch { print("RESTORE ERROR: \(error)"); result = 1 }
    }
    do { try monitor.releaseLighting(); print("CLEANUP Ambiglow control restored") }
    catch { print("RESTORE ERROR: \(error)"); result = 1 }
    exit(Int32(result))
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Start without a Dock entry; manual opening promotes the app after launch-context detection.
app.setActivationPolicy(.accessory)
app.run()
