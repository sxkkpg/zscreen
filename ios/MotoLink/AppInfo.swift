import Foundation

enum AppInfo {
    /// Name shown to the rider. Targets and the bundle id keep the original "MotoLink" so that
    /// updating over an older install keeps its settings and does not use another App ID.
    static let name = "ZScreen"
    static let repository = URL(string: "https://github.com/sxkkpg/zscreen")!

    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
        return "\(v) (\(b))"
    }
}
