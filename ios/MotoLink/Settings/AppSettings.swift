import Foundation
import SwiftUI

/// Everything the rider can change, stored as one JSON blob. Unknown or missing keys fall back to
/// defaults, so older saved settings keep working after an update.
struct AppSettings: Codable, Equatable {
    enum Appearance: String, Codable, CaseIterable { case system, dark, light }
    enum Language: String, Codable, CaseIterable { case system, th, en }
    enum SpeedUnit: String, Codable, CaseIterable { case kmh, mph }
    enum DashLayout: String, Codable, CaseIterable { case classic, bigSpeed, minimal }
    enum FontStyle: String, Codable, CaseIterable { case standard, rounded, mono, condensed }

    // App
    var appearance: Appearance = .system
    var language: Language = .system
    var appAccentHex = "#F7931E"

    // Dash look
    var theme = DashTheme.presets[0]
    var layout: DashLayout = .classic
    var fontStyle: FontStyle = .rounded
    var unit: SpeedUnit = .kmh
    var clock24h = true
    var showClock = true
    var showHeading = true
    var showTrip = true
    var showMax = true
    var showBattery = true
    var speedAlert = 0                 // 0 = off, else km/h or mph depending on `unit`
    var backgroundOpacity = 0.35       // how much of the background photo shows through
    var hasBackgroundImage = false
    var safeBottom = 0.14              // part of the panel hidden by the bike's own status strip

    // Behaviour
    var autoConnect = true
    var keepScreenOn = false
    var dashWhenMirrorStops = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        appearance = (try? c.decode(Appearance.self, forKey: .appearance)) ?? d.appearance
        language = (try? c.decode(Language.self, forKey: .language)) ?? d.language
        appAccentHex = (try? c.decode(String.self, forKey: .appAccentHex)) ?? d.appAccentHex
        theme = (try? c.decode(DashTheme.self, forKey: .theme)) ?? d.theme
        layout = (try? c.decode(DashLayout.self, forKey: .layout)) ?? d.layout
        fontStyle = (try? c.decode(FontStyle.self, forKey: .fontStyle)) ?? d.fontStyle
        unit = (try? c.decode(SpeedUnit.self, forKey: .unit)) ?? d.unit
        clock24h = (try? c.decode(Bool.self, forKey: .clock24h)) ?? d.clock24h
        showClock = (try? c.decode(Bool.self, forKey: .showClock)) ?? d.showClock
        showHeading = (try? c.decode(Bool.self, forKey: .showHeading)) ?? d.showHeading
        showTrip = (try? c.decode(Bool.self, forKey: .showTrip)) ?? d.showTrip
        showMax = (try? c.decode(Bool.self, forKey: .showMax)) ?? d.showMax
        showBattery = (try? c.decode(Bool.self, forKey: .showBattery)) ?? d.showBattery
        speedAlert = (try? c.decode(Int.self, forKey: .speedAlert)) ?? d.speedAlert
        backgroundOpacity = (try? c.decode(Double.self, forKey: .backgroundOpacity)) ?? d.backgroundOpacity
        hasBackgroundImage = (try? c.decode(Bool.self, forKey: .hasBackgroundImage)) ?? d.hasBackgroundImage
        safeBottom = (try? c.decode(Double.self, forKey: .safeBottom)) ?? d.safeBottom
        autoConnect = (try? c.decode(Bool.self, forKey: .autoConnect)) ?? d.autoConnect
        keepScreenOn = (try? c.decode(Bool.self, forKey: .keepScreenOn)) ?? d.keepScreenOn
        dashWhenMirrorStops = (try? c.decode(Bool.self, forKey: .dashWhenMirrorStops)) ?? d.dashWhenMirrorStops
    }

    static func load() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: "settings.v1"),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: "settings.v1") }
    }

    var colorScheme: ColorScheme? {
        switch appearance {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

/// Colours of the picture sent to the bike.
struct DashTheme: Codable, Equatable, Identifiable {
    var id: String
    var background: String
    var text: String
    var secondary: String
    var accent: String
    var alert: String

    static let presets: [DashTheme] = [
        DashTheme(id: "amber", background: "#0A0C0F", text: "#FFFFFF", secondary: "#9AA1AC", accent: "#F7931E", alert: "#FF4D3D"),
        DashTheme(id: "ocean", background: "#06121C", text: "#F2F8FF", secondary: "#8FA7BD", accent: "#2FA8FF", alert: "#FF5A4F"),
        DashTheme(id: "lime", background: "#0B0F08", text: "#F4FFE8", secondary: "#97A58A", accent: "#A6E22E", alert: "#FF5544"),
        DashTheme(id: "racing", background: "#100607", text: "#FFFFFF", secondary: "#B39A9C", accent: "#FF2D3B", alert: "#FFD400"),
        DashTheme(id: "mono", background: "#000000", text: "#FFFFFF", secondary: "#8C8C8C", accent: "#FFFFFF", alert: "#FF453A"),
        DashTheme(id: "day", background: "#F3F4F6", text: "#0B0D10", secondary: "#5B6270", accent: "#D9480F", alert: "#D7263D"),
    ]
}
