import SwiftUI
import UIKit

extension UIColor {
    /// "#RRGGBB" or "RRGGBB". Anything else gives the fallback.
    convenience init(hex: String, fallback: UIColor = .systemOrange) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else {
            self.init(cgColor: fallback.cgColor)
            return
        }
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255,
                  green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255,
                  alpha: 1)
    }

    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else { return "#000000" }
        let clamp: (CGFloat) -> Int = { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", clamp(r), clamp(g), clamp(b))
    }
}

extension Color {
    init(hex: String) { self.init(uiColor: UIColor(hex: hex)) }
}

/// Two-way binding between a hex string in settings and SwiftUI's ColorPicker.
func hexBinding(_ source: Binding<String>) -> Binding<Color> {
    Binding<Color>(
        get: { Color(hex: source.wrappedValue) },
        set: { source.wrappedValue = UIColor($0).hexString }
    )
}
