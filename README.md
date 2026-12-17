# Juice — your MacBook's battery and charger, in plain words

[![CI](https://github.com/monsefknk/Juice/actions/workflows/ci.yml/badge.svg)](https://github.com/monsefknk/Juice/actions/workflows/ci.yml)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

Juice is a tiny command-line tool that answers the battery questions macOS makes you dig for:

- How worn is the battery?
- How many cycles has it done, out of how many?
- Why isn't it charging?
- What did this charger *actually* agree to deliver?
- How much power is the Mac drawing right now?

![juice on a charging MacBook Pro](screenshots/charging.png)

That reading comes from [an example dump](examples/macbook-pro-charging.plist) of a MacBook Pro charging from a 96 W charger. The Mac and the charger agreed on 20 V × 3 A (60 W), so Juice explains why the charger isn't giving all 96 W.

<!-- GIF placeholder: juice --watch while plugging and unplugging a charger -->

## Features

- **Battery health** as macOS measures it: the capacity the battery holds now against the capacity it had when new, in mAh.
- **Cycle count**, next to the cycle count Apple designs the battery for (1,000 on recent MacBooks).
- **Charge state in words:** charging (at how many watts, and full in how long), full, on battery (with the time left), or *plugged in but not charging*. For that last one, Juice says what's likely holding the charge: macOS's Optimized Battery Charging, or a charge-limit app such as AlDente, which it recognises by the helper it installs.
- **The charger:**
  - Its name and its rated watts.
  - The voltage and current it negotiated with the Mac over USB Power Delivery.
  - A note when the two don't match (a 3 A cable, or the Mac's own limit), or when the charger is too weak for a MacBook.
- **What the Mac draws right now**, from the power telemetry of Apple silicon Macs. While charging, Juice also shows how much of the charger's power goes into the battery.
- **`--watch`** prints a line every 2 seconds. Use it to see what an app costs, or whether a charger keeps up.
- **`--from FILE`** reads a saved `ioreg` dump. Someone with a battery problem can send you one line of output, and you can read their battery.
- **`--json`** for scripts and status bars.
- Public IOKit only, and no permissions. Nothing is written anywhere.

## Install

With [Homebrew](https://brew.sh):

```bash
brew install monsefknk/tap/juice
```

Or download `juice-macos-universal.tar.gz` from the [latest release](https://github.com/monsefknk/Juice/releases/latest), then:

```bash
tar -xzf juice-macos-universal.tar.gz
sudo mv juice /usr/local/bin/
```

If macOS refuses to run it (it isn't notarized), clear the download flag:

```bash
xattr -d com.apple.quarantine /usr/local/bin/juice
```

You can also [build from source](#build-from-source).

## Usage

```bash
juice                      # the report
juice --watch              # a line every 2 seconds, Ctrl-C to stop
juice --json               # for scripts
```

To read someone else's battery, ask them to run:

```bash
ioreg -rn AppleSmartBattery -a > battery.plist
```

Then open their file:

```bash
juice --from battery.plist
```

`--watch` looks like this:

```
time      charge  state        battery      Mac
21:04:10  63%     discharging     -7.3 W     7.3 W
21:04:12  63%     discharging    -12.9 W    12.9 W
21:04:14  63%     charging       +24.6 W    13.6 W
```

## How it works

macOS keeps the battery's state in the I/O Registry, under `AppleSmartBattery`, which is what `ioreg` prints. Juice reads that entry with `IOServiceGetMatchingService` and `IORegistryEntryCreateCFProperties`. Both are public and need no permission.

| Reading | Where it comes from |
|---|---|
| Health | `AppleRawMaxCapacity` ÷ `DesignCapacity`. Intel Macs use `MaxCapacity` in mAh |
| Cycles | `CycleCount` and `DesignCycleCount9C` |
| State | `IsCharging`, `ExternalConnected` and `FullyCharged`; minutes from `AvgTimeToFull` and `AvgTimeToEmpty` (65535 means no estimate yet) |
| Battery power | `Voltage` × `InstantAmperage` (positive when charging) |
| Charger | `AdapterDetails`: `Name`, `Watts`, and the negotiated `AdapterVoltage` and `Current` |
| Charge-limit apps | The helper a known one installs in `/Library/PrivilegedHelperTools` (this Mac only, not with `--from`) |
| Mac power | `PowerTelemetryData` on Apple silicon: `SystemLoad` is what the Mac uses, `SystemPowerIn` what the charger supplies (battery charging included) |

`swift test` runs 14 tests against registry fixtures. They cover Apple silicon and Intel layouts, every charge state, chargers that are weak or limited, a worn battery, and parsing an `ioreg` dump. They also include a sanity check on the Mac running them.

## Build from source

```bash
swift build -c release
sudo cp .build/release/juice /usr/local/bin/
```

Needs macOS 13 or later and Xcode 16 or later.

## Roadmap

- [x] A Homebrew tap: `brew install monsefknk/tap/juice`
- [ ] `juice log`: record health and cycles over months, and estimate when the battery reaches 80%
- [ ] A menu bar variant showing live watts
- [ ] Battery temperature on Macs that leave it out of this entry

## Known limitations

- **The registry keys aren't documented API.** They're public to read, but Apple can rename them. Juice skips any reading it can't find rather than guessing.
- **Why charging is paused is a guess.** macOS doesn't say whether Optimized Battery Charging, a charge-limit app or heat is holding the charge, so Juice names the likely causes. Among charge-limit apps it recognises only AlDente so far; pull requests for others are welcome.
- **Temperature only where the Mac reports it.** The Apple silicon MacBook Air Juice was built on leaves the battery temperature out of this entry. Juice shows it when it's there, as on Intel Macs.
- **Desktop Macs** have no battery, and Juice says so.
- **The release binary isn't notarized.** See [Install](#install) for the one-line fix.

## Contributing

Bug reports and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). If Juice misreads your Mac, attach the output of `ioreg -rn AppleSmartBattery -a`. Remove the `Serial` lines first.

## License

MIT © Monsef Kounka
