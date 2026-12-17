import Foundation
import JuiceKit

func one(_ value: Double) -> String { String(format: "%.1f", value) }

func grouped(_ value: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    return f.string(from: NSNumber(value: value)) ?? String(value)
}

func duration(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }

/// Splits text into lines no longer than `width`, at spaces.
func wrap(_ text: String, width: Int) -> [String] {
    var lines: [String] = []
    var current = ""
    for word in text.split(separator: " ") {
        if !current.isEmpty && current.count + 1 + word.count > width {
            lines.append(current)
            current = ""
        }
        current += (current.isEmpty ? "" : " ") + word
    }
    if !current.isEmpty { lines.append(current) }
    return lines
}

enum Format {
    static func state(_ b: Battery) -> String {
        switch b.state {
        case .charging:
            var text = "charging"
            if let w = b.batteryWatts { text += " at \(one(w)) W" }
            if let m = b.minutesLeft { text += ", full in about \(duration(m))" }
            return text
        case .full: return "plugged in and full"
        case .held: return "plugged in, not charging"
        case .discharging:
            var text = "on battery"
            if let m = b.minutesLeft { text += ", about \(duration(m)) left" }
            return text
        }
    }

    static func report(_ b: Battery, limiters: [String] = [], style st: Style) -> String {
        var lines = [st.bold("Battery") + "  " + st.bold("\(b.percent)%") + st.dim(" · " + state(b)), ""]
        func row(_ label: String, _ value: String, _ detail: String, _ level: Level = .info) {
            lines.append("  " + label.padded(13) + st.tint(value.padded(9), level) + st.dim(detail))
        }
        if let health = b.health, let full = b.fullCapacity, let design = b.designCapacity {
            let level: Level = health >= 80 ? .good : (health >= 70 ? .warning : .bad)
            row("Health", one(health) + "%", "holds \(grouped(full)) of the \(grouped(design)) mAh it had when new", level)
        }
        if let cycles = b.cycles {
            var detail = ""
            var level = Level.info
            if let design = b.designCycles {
                detail = "of the \(grouped(design)) Apple designs it for"
                level = cycles < design ? .good : .warning
            }
            row("Cycles", grouped(cycles), detail, level)
        }
        if let c = b.charger {
            var detail = [c.manufacturer == "Apple Inc." ? "Apple" : c.manufacturer, c.name].compactMap { $0 }.joined(separator: " ")
            if let volts = c.volts, let amps = c.amps {
                detail += (detail.isEmpty ? "" : " · ") + "agreed at \(String(format: "%g", volts)) V × \(String(format: "%.2f", amps)) A"
            }
            if c.wireless { detail += " · wireless" }
            row("Charger", c.watts.map { "\($0) W" } ?? "—", detail)
        }
        if let w = b.systemWatts {
            var detail = b.state == .discharging ? "from the battery" : "from the charger"
            if b.state == .charging, let input = b.inputWatts, let into = b.batteryWatts, into > 0 {
                detail = "the charger supplies \(one(input)) W, \(one(into)) W of it into the battery"
            }
            row("Mac draws", one(w) + " W", detail)
        }
        if let t = b.temperature { row("Temperature", one(t) + " °C", "") }

        let notes = b.notes(limiters: limiters)
        if !notes.isEmpty { lines.append("") }
        for note in notes {
            let level: Level = note.level == .warning ? .warning : .info
            for (i, line) in wrap(note.text, width: 92).enumerated() { lines.append("  " + (i == 0 ? st.mark(level) : " ") + " " + line) }
        }
        return lines.joined(separator: "\n")
    }

    static let watchHeader = "time      charge  state        battery      Mac"

    static func watchLine(_ b: Battery, at date: Date) -> String {
        let time = DateFormatter()
        time.dateFormat = "HH:mm:ss"
        let battery = b.batteryWatts.map { String(format: "%+.1f W", $0) } ?? "0.0 W"
        let mac = b.systemWatts.map { one($0) + " W" } ?? "—"
        return time.string(from: date) + "  " + "\(b.percent)%".padded(6) + "  " + b.state.rawValue.padded(11) + "  " + battery.right(9) + "  " + mac.right(8)
    }
}
