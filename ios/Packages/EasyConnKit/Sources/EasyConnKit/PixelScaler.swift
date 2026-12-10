import Foundation
import VideoToolbox
import CoreVideo

/// Turns a full-size screen buffer (ReplayKit: portrait, 1170x2532 and up) into a dash-sized frame on the
/// GPU/scaler hardware: optional 90° rotation, then fit (letterbox) or fill (crop) into width x height.
/// Small and allocation-free per frame, so it stays far inside a broadcast extension's ~50 MB budget.
public final class PixelScaler {
    public enum Fit: String, CaseIterable, Sendable { case fit, fill }
    public enum Rotation: Sendable { case none, cw90, ccw90 }

    public let width: Int
    public let height: Int
    public var fit: Fit
    private var transfer: VTPixelTransferSession?
    private var rotation: VTPixelRotationSession?
    private var outPool: CVPixelBufferPool?
    private var rotPool: CVPixelBufferPool?
    private var rotSize = (w: 0, h: 0)

    public init?(width: Int, height: Int, fit: Fit) {
        self.width = width
        self.height = height
        self.fit = fit
        var t: VTPixelTransferSession?
        guard VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &t) == noErr, let t else { return nil }
        transfer = t
        applyFit()
        outPool = EasyConnSession.makePool(width: width, height: height,
                                           format: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
    }

    deinit {
        if let t = transfer { VTPixelTransferSessionInvalidate(t) }
        if let r = rotation { VTPixelRotationSessionInvalidate(r) }
    }

    public func setFit(_ f: Fit) {
        fit = f
        applyFit()
    }

    private func applyFit() {
        guard let t = transfer else { return }
        let mode = fit == .fit ? kVTScalingMode_Letterbox : kVTScalingMode_Trim
        VTSessionSetProperty(t, key: kVTPixelTransferPropertyKey_ScalingMode, value: mode)
    }

    public func scale(_ src: CVPixelBuffer, rotate: Rotation = .none) -> CVPixelBuffer? {
        guard let transfer, let outPool else { return nil }
        var input = src
        if rotate != .none, let rotated = self.rotate(src, rotate) { input = rotated }
        var out: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, outPool, &out) == kCVReturnSuccess, let out else { return nil }
        guard VTPixelTransferSessionTransferImage(transfer, from: input, to: out) == noErr else { return nil }
        return out
    }

    private func rotate(_ src: CVPixelBuffer, _ r: Rotation) -> CVPixelBuffer? {
        if rotation == nil {
            var s: VTPixelRotationSession?
            guard VTPixelRotationSessionCreate(nil, &s) == noErr, let s else { return nil }
            rotation = s
        }
        guard let rotation else { return nil }
        VTSessionSetProperty(rotation, key: kVTPixelRotationPropertyKey_Rotation,
                             value: r == .cw90 ? kVTRotation_CW90 : kVTRotation_CCW90)
        // Rotated buffer keeps the source format, with width/height swapped.
        let w = CVPixelBufferGetHeight(src), h = CVPixelBufferGetWidth(src)
        if rotPool == nil || rotSize.w != w || rotSize.h != h {
            rotPool = EasyConnSession.makePool(width: w, height: h, format: CVPixelBufferGetPixelFormatType(src))
            rotSize = (w, h)
        }
        guard let rotPool else { return nil }
        var out: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, rotPool, &out) == kCVReturnSuccess, let out,
              VTPixelRotationSessionRotateImage(rotation, src, out) == noErr else { return nil }
        return out
    }
}
