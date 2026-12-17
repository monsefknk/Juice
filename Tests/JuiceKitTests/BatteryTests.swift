import XCTest
@testable import JuiceKit

/// Registry properties shaped like a recent Apple silicon MacBook's (values made up).
func appleSilicon(_ changes: [String: Any] = [:]) -> [String: Any] {
    var p: [String: Any] = [
        "BatteryInstalled": true, "CurrentCapacity": 80, "MaxCapacity": 100, "CycleCount": 77, "DesignCycleCount9C": 1000,
        "ExternalConnected": true, "IsCharging": false, "FullyCharged": false, "AvgTimeToFull": 65535, "AvgTimeToEmpty": 65535,
        "Voltage": 12419, "Amperage": 0, "InstantAmperage": 0,
        "BatteryData": ["AppleRawMaxCapacity": 4542, "DesignCapacity": 4563, "CycleCount": 77],
        "AdapterDetails": ["Name": "30W USB-C Power Adapter", "Manufacturer": "Apple Inc.", "Watts": 30,
                           "AdapterVoltage": 20000, "Current": 1490, "IsWireless": false, "Description": "pd charger"],
        "PowerTelemetryData": ["SystemPowerIn": 5172, "SystemLoad": 5172, "BatteryPower": 0],
    ]
    p.merge(changes) { $1 }
    return p
}

final class BatteryTests: XCTestCase {
    func testHeldAtEightyPercent() throws {
        let b = try XCTUnwrap(Battery(registry: appleSilicon()))
        XCTAssertEqual(b.state, .held)
        XCTAssertEqual(b.percent, 80)
        XCTAssertEqual(b.cycles, 77)
        XCTAssertEqual(b.designCycles, 1000)
        XCTAssertEqual(try XCTUnwrap(b.health), 99.54, accuracy: 0.01)
        XCTAssertNil(b.minutesLeft, "65535 means no estimate")
        XCTAssertNil(b.batteryWatts, "no current flows while the charge is held")
        XCTAssertEqual(try XCTUnwrap(b.systemWatts), 5.172, accuracy: 1e-9)
        let charger = try XCTUnwrap(b.charger)
        XCTAssertEqual(charger.name, "30W USB-C Power Adapter")
        XCTAssertEqual(charger.watts, 30)
        XCTAssertEqual(try XCTUnwrap(charger.negotiatedWatts), 29.8, accuracy: 1e-9)
    }

    func testCharging() throws {
        let b = try XCTUnwrap(Battery(registry: appleSilicon(["IsCharging": true, "CurrentCapacity": 41, "AvgTimeToFull": 75,
                                                              "InstantAmperage": 2100, "Voltage": 11800,
                                                              "PowerTelemetryData": ["SystemPowerIn": 38000, "SystemLoad": 13100]])))
        XCTAssertEqual(b.state, .charging)
        XCTAssertEqual(b.minutesLeft, 75)
        XCTAssertEqual(try XCTUnwrap(b.batteryWatts), 24.78, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(b.systemWatts), 13.1, accuracy: 1e-9, "the Mac's own use, not the charger's input")
        XCTAssertEqual(try XCTUnwrap(b.inputWatts), 38.0, accuracy: 1e-9)
    }

    /// Without SystemLoad, the Mac's use is the charger's input minus what goes into the battery.
    func testChargingWithoutSystemLoad() throws {
        let b = try XCTUnwrap(Battery(registry: appleSilicon(["IsCharging": true, "InstantAmperage": 2100, "Voltage": 11800,
                                                              "PowerTelemetryData": ["SystemPowerIn": 38000]])))
        XCTAssertEqual(try XCTUnwrap(b.systemWatts), 13.22, accuracy: 1e-9)
    }

    func testOnBattery() throws {
        let b = try XCTUnwrap(Battery(registry: appleSilicon(["ExternalConnected": false, "CurrentCapacity": 63, "AvgTimeToEmpty": 312,
                                                              "InstantAmperage": -610, "Voltage": 11900,
                                                              "PowerTelemetryData": ["SystemPowerIn": 0, "SystemLoad": 7260]])))
        XCTAssertEqual(b.state, .discharging)
        XCTAssertEqual(b.minutesLeft, 312)
        XCTAssertEqual(try XCTUnwrap(b.batteryWatts), -7.259, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(b.systemWatts), 7.26, accuracy: 1e-9)
        XCTAssertNil(b.charger, "no charger details when unplugged")
        XCTAssertNil(b.inputWatts)
    }

    func testFull() throws {
        let b = try XCTUnwrap(Battery(registry: appleSilicon(["CurrentCapacity": 100, "FullyCharged": true])))
        XCTAssertEqual(b.state, .full)
    }

    /// Intel MacBooks report capacities in mAh at the top level and the temperature in hundredths of a degree.
    func testIntelMac() throws {
        let p: [String: Any] = ["BatteryInstalled": true, "CurrentCapacity": 3100, "MaxCapacity": 5200, "DesignCapacity": 6669,
                                "CycleCount": 512, "ExternalConnected": false, "IsCharging": false, "AvgTimeToEmpty": 190,
                                "Temperature": 3050, "Voltage": 12100, "Amperage": -900]
        let b = try XCTUnwrap(Battery(registry: p))
        XCTAssertEqual(b.percent, 60)
        XCTAssertEqual(b.fullCapacity, 5200)
        XCTAssertEqual(try XCTUnwrap(b.health), 77.97, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(b.temperature), 30.5, accuracy: 1e-9)
        XCTAssertNil(b.systemWatts)
    }

    func testNoBattery() {
        XCTAssertNil(Battery(registry: ["BatteryInstalled": false]))
    }

    /// The Mac running the tests: a desktop has no battery, a laptop has a sensible reading.
    func testThisMac() throws {
        guard let b = Registry.read() else { return }
        XCTAssertTrue((0...100).contains(b.percent))
        if let health = b.health { XCTAssertTrue((30...120).contains(health), "\(health)") }
    }
}

final class NoteTests: XCTestCase {
    func testHeldChargeIsExplained() throws {
        let notes = try XCTUnwrap(Battery(registry: appleSilicon())).notes()
        XCTAssertEqual(notes.count, 1)
        XCTAssertTrue(notes[0].text.hasPrefix("macOS pauses charging"))
    }

    func testWeakChargerAndLimitedContract() throws {
        let weak = try XCTUnwrap(Battery(registry: appleSilicon(["IsCharging": true, "AdapterDetails": ["Watts": 20, "AdapterVoltage": 9000, "Current": 2220]])))
        XCTAssertEqual(weak.notes().map(\.level), [.warning])
        let limited = try XCTUnwrap(Battery(registry: appleSilicon(["IsCharging": true, "AdapterDetails": ["Watts": 96, "AdapterVoltage": 20000, "Current": 3000]])))
        XCTAssertEqual(limited.notes().count, 1)
        XCTAssertTrue(limited.notes()[0].text.contains("agreed to 60 W"), limited.notes()[0].text)
    }

    func testHeldByAChargeLimiter() throws {
        let notes = try XCTUnwrap(Battery(registry: appleSilicon())).notes(limiters: ["AlDente Pro"])
        XCTAssertEqual(notes.count, 1)
        XCTAssertTrue(notes[0].text.hasPrefix("Charging is paused, probably by AlDente Pro"), notes[0].text)
    }

    func testFindsChargeLimiterHelpers() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("juice-helpers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertEqual(ChargeLimiter.installed(helperFolder: folder.path), [])
        try Data().write(to: folder.appendingPathComponent("com.apphousekitchen.aldente-pro.helper"))
        XCTAssertEqual(ChargeLimiter.installed(helperFolder: folder.path), ["AlDente Pro"])
    }

    func testWornBattery() throws {
        let worn = try XCTUnwrap(Battery(registry: appleSilicon(["IsCharging": true, "BatteryData": ["AppleRawMaxCapacity": 3400, "DesignCapacity": 4563]])))
        XCTAssertEqual(worn.notes().map(\.level), [.warning])
    }

    func testReadsAnIoregDump() throws {
        let data = try PropertyListSerialization.data(fromPropertyList: [["CurrentCapacity": 55, "MaxCapacity": 100, "IsCharging": true, "ExternalConnected": true]], format: .xml, options: 0)
        let b = try XCTUnwrap(Registry.properties(dump: data).flatMap { Battery(registry: $0) })
        XCTAssertEqual(b.percent, 55)
        XCTAssertEqual(b.state, .charging)
        XCTAssertNil(Registry.properties(dump: Data("nope".utf8)))
    }
}
