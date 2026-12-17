import Foundation

/// What the battery, the charger and the Mac are doing, read from the AppleSmartBattery entry of
/// the I/O Registry (the same data `ioreg -rn AppleSmartBattery` prints).
public struct Battery: Codable, Sendable, Equatable {
    public enum State: String, Codable, Sendable {
        /// Taking charge from the charger.
        case charging
        /// Plugged in and full.
        case full
        /// Plugged in but not charging, below full: macOS is holding the charge.
        case held
        /// Running on the battery.
        case discharging
    }

    /// Charge, percent.
    public var percent: Int
    public var state: State
    public var cycles: Int?
    /// The cycle count Apple designs this battery for (1000 on recent MacBooks).
    public var designCycles: Int?
    /// What the battery holds now when full, mAh.
    public var fullCapacity: Int?
    /// What it held when new, mAh.
    public var designCapacity: Int?
    /// Minutes to empty or to full, when macOS has an estimate.
    public var minutesLeft: Int?
    /// Power into (positive) or out of (negative) the battery, watts.
    public var batteryWatts: Double?
    /// What the Mac itself uses, watts (Apple silicon only).
    public var systemWatts: Double?
    /// What the charger supplies, watts: the Mac's own use plus what goes into the battery (Apple silicon only).
    public var inputWatts: Double?
    /// Battery temperature, °C, when the Mac reports it.
    public var temperature: Double?
    public var charger: Charger?

    /// Full capacity as a share of design capacity, percent.
    public var health: Double? {
        guard let full = fullCapacity, let design = designCapacity, design > 0 else { return nil }
        return Double(full) / Double(design) * 100
    }
}

public struct Charger: Codable, Sendable, Equatable {
    public var name: String?
    public var manufacturer: String?
    /// What the charger is rated for, watts.
    public var watts: Int?
    /// The voltage and current it agreed on with the Mac (USB Power Delivery), volts and amps.
    public var volts: Double?
    public var amps: Double?
    public var wireless: Bool

    /// The power it agreed to deliver, watts.
    public var negotiatedWatts: Double? {
        guard let volts, let amps else { return nil }
        return volts * amps
    }
}

extension Battery {
    /// Builds a reading from the registry properties. Returns nil when there's no battery (a desktop Mac).
    public init?(registry p: [String: Any]) {
        if let installed = p["BatteryInstalled"] as? Bool, !installed { return nil }
        let data = p["BatteryData"] as? [String: Any] ?? [:]
        func int(_ key: String) -> Int? {
            if let v = p[key] as? Int { return v }
            return data[key] as? Int
        }

        let maxCapacity = int("MaxCapacity") ?? 100
        let current = int("CurrentCapacity") ?? 0
        // Apple silicon reports a percentage (MaxCapacity 100); Intel Macs report mAh in both.
        if maxCapacity > 100 {
            percent = Int((Double(current) / Double(maxCapacity) * 100).rounded())
            fullCapacity = maxCapacity
        } else {
            percent = current
            fullCapacity = int("AppleRawMaxCapacity") ?? int("FullChargeCapacity")
        }
        designCapacity = int("DesignCapacity")
        cycles = int("CycleCount")
        designCycles = int("DesignCycleCount9C")

        let plugged = p["ExternalConnected"] as? Bool ?? false
        let charging = p["IsCharging"] as? Bool ?? false
        let full = p["FullyCharged"] as? Bool ?? false
        if charging {
            state = .charging
        } else if plugged {
            state = full || percent >= 100 ? .full : .held
        } else {
            state = .discharging
        }

        // 65535 means "no estimate yet".
        let minutes = state == .charging ? int("AvgTimeToFull") : int("AvgTimeToEmpty")
        if let minutes, minutes > 0, minutes < 65535, state == .charging || state == .discharging { minutesLeft = minutes }

        if let volts = int("Voltage"), let amps = int("InstantAmperage") ?? int("Amperage"), amps != 0 {
            batteryWatts = Double(volts) * Double(amps) / 1_000_000
        }
        if let telemetry = p["PowerTelemetryData"] as? [String: Any] {
            func watts(_ key: String) -> Double? {
                guard let milliwatts = telemetry[key] as? Int, milliwatts > 0 else { return nil }
                return Double(milliwatts) / 1000
            }
            // SystemLoad is what the Mac itself uses. SystemPowerIn is what the charger supplies, which also
            // covers charging the battery, so it only stands in (minus the charging) when SystemLoad is missing.
            if plugged { inputWatts = watts("SystemPowerIn") }
            let intoBattery = max(batteryWatts ?? 0, 0)
            systemWatts = watts("SystemLoad") ?? inputWatts.map { max($0 - intoBattery, 0) }
        }
        if let raw = int("Temperature"), raw > 0 { temperature = Double(raw) / 100 }

        if plugged, let adapter = p["AdapterDetails"] as? [String: Any] {
            var c = Charger(wireless: adapter["IsWireless"] as? Bool ?? false)
            c.name = (adapter["Name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (adapter["Description"] as? String)
            c.manufacturer = adapter["Manufacturer"] as? String
            c.watts = adapter["Watts"] as? Int
            if let mv = adapter["AdapterVoltage"] as? Int, mv > 0 { c.volts = Double(mv) / 1000 }
            if let ma = adapter["Current"] as? Int, ma > 0 { c.amps = Double(ma) / 1000 }
            charger = c
        }
    }
}
