import Foundation
import IOKit

/// Reads the battery's entry from the I/O Registry: public IOKit calls, no special permission.
public enum Registry {
    /// The AppleSmartBattery properties, or nil on a Mac without a battery.
    public static func batteryProperties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dictionary = properties?.takeRetainedValue() as? [String: Any] else { return nil }
        return dictionary
    }

    public static func read() -> Battery? {
        batteryProperties().flatMap { Battery(registry: $0) }
    }
}
