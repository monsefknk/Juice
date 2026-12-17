import Foundation
import JuiceKit

enum Juice { static let version = "0.1.2" }

let usage = """
juice \(Juice.version) · your MacBook's battery and charger, in plain words

USAGE
  juice             Health, cycle count, charge state, the charger and what it agreed to deliver,
                    and how much power the Mac is drawing
  juice --watch     A line every 2 seconds (Ctrl-C to stop)
  juice --json      Everything as JSON
  juice --from FILE Read a saved `ioreg -rn AppleSmartBattery -a` dump instead of this Mac,
                    to look at another Mac's battery

OPTIONS
  --no-color, --version
"""

var rest = Array(CommandLine.arguments.dropFirst())
var dump: String?
if let i = rest.firstIndex(of: "--from") {
    guard i + 1 < rest.count else {
        Terminal.fail("--from needs a file: the output of ioreg -rn AppleSmartBattery -a")
        exit(2)
    }
    dump = rest[i + 1]
    rest.removeSubrange(i...(i + 1))
}
let arguments = Set(rest)
let known: Set = ["--watch", "-w", "--json", "--no-color", "--version", "-v", "--help", "-h"]
if let unknown = arguments.subtracting(known).first {
    Terminal.fail("unknown option \(unknown). Run 'juice --help' for the options.")
    exit(2)
}
if arguments.contains("--version") || arguments.contains("-v") {
    Terminal.say("juice \(Juice.version)")
    exit(0)
}
if arguments.contains("--help") || arguments.contains("-h") {
    Terminal.say(usage)
    exit(0)
}

@MainActor func read() -> Battery? {
    guard let dump else { return Registry.read() }
    guard let data = FileManager.default.contents(atPath: dump) else {
        Terminal.fail("can't read \(dump)")
        exit(2)
    }
    guard let properties = Registry.properties(dump: data) else {
        Terminal.fail("\(dump) isn't an ioreg -a dump")
        exit(2)
    }
    return Battery(registry: properties)
}

guard let battery = read() else {
    Terminal.fail(dump == nil ? "this Mac has no battery" : "no battery in that dump")
    exit(1)
}
let style = Style(on: Terminal.colorEnabled(disabled: arguments.contains("--no-color") || arguments.contains("--json")))

// Charge-limit apps on this Mac; a dump from another Mac says nothing about them.
let limiters = dump == nil ? ChargeLimiter.installed() : []

struct Output: Encodable {
    var battery: Battery
    var health: Double?
    var chargeLimiters: [String]
}

if arguments.contains("--json") {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let data = try? encoder.encode(Output(battery: battery, health: battery.health, chargeLimiters: limiters)) {
        Terminal.say(String(decoding: data, as: UTF8.self))
    }
} else if arguments.contains("--watch") || arguments.contains("-w") {
    setvbuf(stdout, nil, _IOLBF, 0)
    Terminal.say(style.dim(Format.watchHeader))
    while true {
        if let b = read() { Terminal.say(Format.watchLine(b, at: Date())) }
        Thread.sleep(forTimeInterval: 2)
    }
} else {
    Terminal.say(Format.report(battery, limiters: limiters, style: style))
}
