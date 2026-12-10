import Foundation
import CoreGraphics
import CoreText
import CoreVideo
import UIKit
import EasyConnKit

/// Live values shown on the dashboard. Written on the main thread, read on the encoder queue.
struct DashSnapshot: Equatable {
    var speedKmh = 0
    var hasFix = false
    var heading: Double = -1          // degrees, -1 = unknown
    var tripKm: Double = 0
    var battery = -1                  // percent, -1 = unknown
    var maxKmh = 0
}

/// How the dashboard looks: a value copy of the relevant settings, safe to hand to the encoder queue.
struct DashStyle {
    var background: CGColor
    var text: CGColor
    var secondary: CGColor
    var accent: CGColor
    var alert: CGColor
    var layout: AppSettings.DashLayout
    var font: AppSettings.FontStyle
    var unit: AppSettings.SpeedUnit
    var clock24h: Bool
    var showClock, showHeading, showTrip, showMax, showBattery: Bool
    var speedAlert: Int
    var backgroundImage: CGImage?
    var backgroundOpacity: CGFloat
    var safeBottom: CGFloat
    var language: AppSettings.Language

    init(settings s: AppSettings, image: CGImage?) {
        background = UIColor(hex: s.theme.background).cgColor
        text = UIColor(hex: s.theme.text).cgColor
        secondary = UIColor(hex: s.theme.secondary).cgColor
        accent = UIColor(hex: s.theme.accent).cgColor
        alert = UIColor(hex: s.theme.alert).cgColor
        layout = s.layout
        font = s.fontStyle
        unit = s.unit
        clock24h = s.clock24h
        showClock = s.showClock; showHeading = s.showHeading; showTrip = s.showTrip
        showMax = s.showMax; showBattery = s.showBattery
        speedAlert = s.speedAlert
        backgroundImage = s.hasBackgroundImage ? image : nil
        backgroundOpacity = CGFloat(s.backgroundOpacity)
        safeBottom = CGFloat(min(max(s.safeBottom, 0), 0.4))
        language = s.language
    }
}

/// Draws the dashboard sent to the bike (800x416 on the 125X/150X). It only redraws when something
/// visible changes (speed, minute, heading sector, trip, battery, style); otherwise the session
/// re-sends the previous frame, which keeps both the CPU and the encoder nearly idle.
final class DashboardSource: FrameSource {
    private let lock = NSLock()
    private var snap = DashSnapshot()
    private var style: DashStyle
    private var styleVersion = 0
    private var lastKey = ""

    init(style: DashStyle) { self.style = style }

    func update(_ s: DashSnapshot) {
        lock.lock(); snap = s; lock.unlock()
    }

    func setStyle(_ st: DashStyle) {
        lock.lock(); style = st; styleVersion += 1; lock.unlock()
    }

    private func current() -> (DashSnapshot, DashStyle, Int) {
        lock.lock(); defer { lock.unlock() }
        return (snap, style, styleVersion)
    }

    // MARK: FrameSource

    func needsRender(at time: Date) -> Bool {
        let (s, st, v) = current()
        return key(s, st, v, time) != lastKey
    }

    func render(into pb: CVPixelBuffer, at time: Date) {
        let (s, st, v) = current()
        lastKey = key(s, st, v, time)
        guard let (ctx, _) = makeBGRAContext(pb) else { return }
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        Self.draw(ctx, width: CGFloat(CVPixelBufferGetWidth(pb)), height: CGFloat(CVPixelBufferGetHeight(pb)),
                  snap: s, style: st, time: time)
    }

    /// Still image of the dashboard for the in-app preview (same drawing code as the bike gets).
    static func previewImage(style: DashStyle, snap: DashSnapshot, size: CGSize = CGSize(width: 800, height: 416)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { r in
            let ctx = r.cgContext
            ctx.translateBy(x: 0, y: size.height)       // UIKit is top-left, the dash code is bottom-left
            ctx.scaleBy(x: 1, y: -1)
            draw(ctx, width: size.width, height: size.height, snap: snap, style: style, time: Date())
        }
    }

    private func key(_ s: DashSnapshot, _ st: DashStyle, _ v: Int, _ time: Date) -> String {
        let sector = s.heading < 0 ? -1 : Int((s.heading + 22.5) / 45) % 8
        let minute = Int(time.timeIntervalSince1970 / 60)
        return "\(v)|\(s.speedKmh)|\(s.hasFix)|\(sector)|\(Int(s.tripKm * 10))|\(s.battery)|\(s.maxKmh)|\(minute)"
    }

    // MARK: drawing (CoreGraphics, origin bottom-left)

    private static func draw(_ ctx: CGContext, width w: CGFloat, height h: CGFloat,
                             snap s: DashSnapshot, style st: DashStyle, time: Date) {
        ctx.setFillColor(st.background)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        if let img = st.backgroundImage {
            ctx.saveGState()
            ctx.setAlpha(st.backgroundOpacity)
            ctx.draw(img, in: aspectFill(CGSize(width: img.width, height: img.height), into: CGRect(x: 0, y: 0, width: w, height: h)))
            ctx.restoreGState()
        }

        let bottom = h * st.safeBottom
        let area = CGRect(x: 0, y: bottom, width: w, height: h - bottom)
        let speed = displaySpeed(s.speedKmh, st.unit)
        let over = st.speedAlert > 0 && s.hasFix && speed > st.speedAlert
        let speedColor = over ? st.alert : st.text
        let speedText = s.hasFix ? "\(speed)" : "--"
        let unitText = st.unit == .kmh ? "km/h" : "mph"

        switch st.layout {
        case .classic:
            drawClassic(ctx, area, s, st, time, speedText, unitText, speedColor)
        case .bigSpeed:
            drawBig(ctx, area, s, st, time, speedText, unitText, speedColor)
        case .minimal:
            drawMinimal(ctx, area, st, time, speedText, unitText, speedColor)
        }

        if over {
            ctx.setFillColor(st.alert)
            ctx.fill(CGRect(x: 0, y: h - 8, width: w, height: 8))
            ctx.fill(CGRect(x: 0, y: bottom, width: w, height: 8))
        }
        if !s.hasFix {
            text(ctx, L.dashWaitGPS.text(st.language), size: area.height * 0.07, color: st.accent,
                 x: area.minX + area.width * 0.04, y: area.maxY - area.height * 0.11, font: st.font, weight: .semibold)
        }
    }

    private static func drawClassic(_ ctx: CGContext, _ a: CGRect, _ s: DashSnapshot, _ st: DashStyle, _ time: Date,
                                    _ speed: String, _ unit: String, _ color: CGColor) {
        let h = a.height, w = a.width
        text(ctx, speed, size: h * 0.56, color: color, x: w * 0.05, y: a.minY + h * 0.22, font: st.font, weight: .heavy)
        text(ctx, unit, size: h * 0.10, color: st.secondary, x: w * 0.06, y: a.minY + h * 0.08, font: st.font, weight: .semibold)

        ctx.setFillColor(st.accent.copy(alpha: 0.6) ?? st.accent)
        ctx.fill(CGRect(x: w * 0.56, y: a.minY + h * 0.10, width: 3, height: h * 0.78))

        let col = w * 0.60
        var y = a.minY + h * 0.70
        if st.showClock {
            text(ctx, clock(time, st.clock24h), size: h * 0.22, color: st.text, x: col, y: y, font: st.font, weight: .bold)
            y -= h * 0.20
        }
        if st.showHeading {
            text(ctx, heading(s.heading), size: h * 0.14, color: st.accent, x: col, y: y, font: st.font, weight: .bold)
            y -= h * 0.15
        }
        for line in infoLines(s, st) {
            text(ctx, line.0, size: h * 0.085, color: line.1, x: col, y: y, font: st.font, weight: .semibold)
            y -= h * 0.11
        }
    }

    private static func drawBig(_ ctx: CGContext, _ a: CGRect, _ s: DashSnapshot, _ st: DashStyle, _ time: Date,
                                _ speed: String, _ unit: String, _ color: CGColor) {
        let h = a.height, w = a.width
        let size = h * 0.70
        let sw = textWidth(speed, size: size, font: st.font, weight: .heavy)
        text(ctx, speed, size: size, color: color, x: (w - sw) / 2 - w * 0.04, y: a.minY + h * 0.24, font: st.font, weight: .heavy)
        text(ctx, unit, size: h * 0.09, color: st.secondary, x: (w + sw) / 2 - w * 0.02, y: a.minY + h * 0.26, font: st.font, weight: .semibold)

        // one row along the top
        var parts = [String]()
        if st.showClock { parts.append(clock(time, st.clock24h)) }
        if st.showHeading { parts.append(heading(s.heading)) }
        parts.append(contentsOf: infoLines(s, st).map { $0.0 })
        let row = parts.joined(separator: "   ")
        let rs = h * 0.085
        let rw = textWidth(row, size: rs, font: st.font, weight: .semibold)
        text(ctx, row, size: rs, color: st.text, x: max(w * 0.03, (w - rw) / 2), y: a.maxY - h * 0.13, font: st.font, weight: .semibold)
        ctx.setFillColor(st.accent)
        ctx.fill(CGRect(x: w * 0.30, y: a.minY + h * 0.12, width: w * 0.40, height: 4))
    }

    private static func drawMinimal(_ ctx: CGContext, _ a: CGRect, _ st: DashStyle, _ time: Date,
                                    _ speed: String, _ unit: String, _ color: CGColor) {
        let h = a.height, w = a.width
        let size = h * 0.62
        let sw = textWidth(speed, size: size, font: st.font, weight: .bold)
        text(ctx, speed, size: size, color: color, x: (w - sw) / 2, y: a.minY + h * 0.26, font: st.font, weight: .bold)
        let uw = textWidth(unit, size: h * 0.08, font: st.font, weight: .medium)
        text(ctx, unit, size: h * 0.08, color: st.secondary, x: (w - uw) / 2, y: a.minY + h * 0.12, font: st.font, weight: .medium)
        if st.showClock {
            let c = clock(time, st.clock24h)
            let cw = textWidth(c, size: h * 0.09, font: st.font, weight: .semibold)
            text(ctx, c, size: h * 0.09, color: st.secondary, x: w - cw - w * 0.04, y: a.maxY - h * 0.13, font: st.font, weight: .semibold)
        }
    }

    private static func infoLines(_ s: DashSnapshot, _ st: DashStyle) -> [(String, CGColor)] {
        var out = [(String, CGColor)]()
        let lang = st.language
        if st.showTrip {
            let dist = st.unit == .kmh ? s.tripKm : s.tripKm * 0.621371
            out.append((String(format: "%@ %.1f %@", L.dashTrip.text(lang), dist, st.unit == .kmh ? "km" : "mi"), st.secondary))
        }
        if st.showMax {
            out.append(("\(L.dashMax.text(lang)) \(displaySpeed(s.maxKmh, st.unit))", st.secondary))
        }
        if st.showBattery && s.battery >= 0 {
            out.append(("\(L.dashBattery.text(lang)) \(s.battery)%", s.battery <= 20 ? st.alert : st.secondary))
        }
        return out
    }

    // MARK: helpers

    private static func displaySpeed(_ kmh: Int, _ unit: AppSettings.SpeedUnit) -> Int {
        unit == .kmh ? kmh : Int((Double(kmh) * 0.621371).rounded())
    }

    private static let fmt24: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
    private static let fmt12: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "h:mm"; f.locale = Locale(identifier: "en_US_POSIX"); return f
    }()

    private static func clock(_ t: Date, _ h24: Bool) -> String {
        (h24 ? fmt24 : fmt12).string(from: t)
    }

    private static func heading(_ deg: Double) -> String {
        guard deg >= 0 else { return "—" }
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return "\(names[Int((deg + 22.5) / 45) % 8]) \(Int(deg))°"
    }

    private static func aspectFill(_ src: CGSize, into r: CGRect) -> CGRect {
        guard src.width > 0, src.height > 0 else { return r }
        let scale = max(r.width / src.width, r.height / src.height)
        let size = CGSize(width: src.width * scale, height: src.height * scale)
        return CGRect(x: r.midX - size.width / 2, y: r.midY - size.height / 2, width: size.width, height: size.height)
    }

    static func uiFont(_ style: AppSettings.FontStyle, size: CGFloat, weight: UIFont.Weight) -> UIFont {
        switch style {
        case .standard:
            return UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        case .rounded:
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            guard let d = base.fontDescriptor.withDesign(.rounded) else { return base }
            return UIFont(descriptor: d, size: size)
        case .mono:
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .condensed:
            return UIFont.systemFont(ofSize: size, weight: weight, width: .condensed)
        }
    }

    private static func line(_ s: String, size: CGFloat, color: CGColor, font: AppSettings.FontStyle,
                             weight: UIFont.Weight) -> CTLine {
        let f = uiFont(font, size: size, weight: weight)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: f,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
    }

    private static func textWidth(_ s: String, size: CGFloat, font: AppSettings.FontStyle, weight: UIFont.Weight) -> CGFloat {
        let l = line(s, size: size, color: UIColor.white.cgColor, font: font, weight: weight)
        return CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil))
    }

    private static func text(_ ctx: CGContext, _ s: String, size: CGFloat, color: CGColor, x: CGFloat, y: CGFloat,
                             font: AppSettings.FontStyle, weight: UIFont.Weight) {
        ctx.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(line(s, size: size, color: color, font: font, weight: weight), ctx)
    }
}
