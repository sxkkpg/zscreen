import Foundation
import EasyConnKit

/// Settings shared by the app and the broadcast extension. Uses the App Group when the signing kept it,
/// else each side falls back to its own defaults (mirror then runs with the default values).
enum SharedSettings {
    static let appGroup = "group.com.motolink.app"

    static var store: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
    static var groupAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil
    }

    enum Key {
        static let dashFps = "dashFps", dashKbps = "dashKbps"
        static let mirrorFps = "mirrorFps", mirrorKbps = "mirrorKbps"
        static let keyInterval = "keyInterval", fit = "fit", flipRotation = "flipRotation"
        static let bikeHost = "bikeHost"
    }

    static func int(_ key: String, _ def: Int) -> Int {
        let v = store.integer(forKey: key)
        return v == 0 ? def : v
    }

    static var dashFps: Int { int(Key.dashFps, 10) }
    static var dashKbps: Int { int(Key.dashKbps, 800) }
    static var mirrorFps: Int { int(Key.mirrorFps, 15) }
    static var mirrorKbps: Int { int(Key.mirrorKbps, 1500) }
    static var keyInterval: Double { Double(int(Key.keyInterval, 2)) }
    static var fit: PixelScaler.Fit { PixelScaler.Fit(rawValue: store.string(forKey: Key.fit) ?? "") ?? .fit }
    static var flipRotation: Bool { store.bool(forKey: Key.flipRotation) }
    static var bikeHost: String? {
        let h = store.string(forKey: Key.bikeHost)?.trimmingCharacters(in: .whitespaces) ?? ""
        return h.isEmpty ? nil : h
    }

    static func sessionConfig(fps: Int, kbps: Int) -> SessionConfig {
        var cfg = SessionConfig()
        cfg.fps = fps
        cfg.bitrate = kbps * 1000
        cfg.keyIntervalSec = keyInterval
        cfg.bikeHost = bikeHost
        cfg.identity.bluetoothName = "ZScreen"
        return cfg
    }

    // MARK: broadcast log (extension -> app), only when the App Group exists
    static var logURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("broadcast.log")
    }

    static func appendBroadcastLog(_ line: String) {
        guard let url = logURL else { return }
        let stamp = ISO8601DateFormatter().string(from: Date()).suffix(9)
        let data = Data("[\(stamp)] \(line)\n".utf8)
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
