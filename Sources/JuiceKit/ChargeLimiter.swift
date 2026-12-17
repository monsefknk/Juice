import Foundation

/// Apps that cap the charge below 100%, recognised by the privileged helper they install.
public enum ChargeLimiter {
    static let helpers: [(name: String, file: String)] = [
        ("AlDente Pro", "com.apphousekitchen.aldente-pro.helper"),
        ("AlDente", "com.davidwernhart.Helper"),
    ]

    /// The charge-limit apps installed on this Mac.
    public static func installed(helperFolder: String = "/Library/PrivilegedHelperTools") -> [String] {
        helpers.filter { FileManager.default.fileExists(atPath: helperFolder + "/" + $0.file) }.map(\.name)
    }
}
