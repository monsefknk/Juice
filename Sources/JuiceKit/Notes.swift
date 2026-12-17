import Foundation

public struct Note: Sendable, Equatable {
    public enum Level: Sendable { case info, warning }
    public var level: Level
    public var text: String
}

extension Battery {
    /// Things worth knowing about this reading, in plain words. `limiters` names the charge-limit apps
    /// installed on the Mac the reading comes from, if known.
    public func notes(limiters: [String] = []) -> [Note] {
        var notes: [Note] = []
        if state == .held {
            if limiters.isEmpty {
                notes.append(Note(level: .info, text: "macOS pauses charging, usually at 80%, to slow battery ageing (Optimized Battery Charging), and also when the battery is warm."))
            } else {
                let names = limiters.joined(separator: " and ")
                notes.append(Note(level: .info, text: "Charging is paused, probably by \(names): it's installed, and it caps the charge to slow battery ageing. macOS can also pause charging (Optimized Battery Charging, or a warm battery)."))
            }
        }
        if let c = charger, let watts = c.watts {
            if watts < 30 {
                notes.append(Note(level: .warning, text: "A \(watts) W charger is below the smallest one Apple ships with current MacBooks (30 W); under load the battery can drain while plugged in."))
            }
            if let agreed = c.negotiatedWatts, agreed < Double(watts) - 5 {
                let shown = String(format: "%.0f", agreed)
                notes.append(Note(level: .info, text: "The charger offers \(watts) W but agreed to \(shown) W: this Mac's own limit, or a cable rated for 3 A (60 W)."))
            }
        }
        if let health, health < 80 {
            notes.append(Note(level: .warning, text: "Below 80% of its original capacity. Apple designs MacBook batteries to keep 80% at their rated cycle count; consider a service check."))
        }
        return notes
    }
}

extension Registry {
    /// Properties from a saved `ioreg -rn AppleSmartBattery -a` dump (an array of one dictionary) or a plain dictionary.
    public static func properties(dump data: Data) -> [String: Any]? {
        guard let value = try? PropertyListSerialization.propertyList(from: data, format: nil) else { return nil }
        if let list = value as? [[String: Any]] { return list.first }
        return value as? [String: Any]
    }
}
