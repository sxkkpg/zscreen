import SwiftUI
import AVFoundation
import CoreMedia

/// Shows, on the phone, exactly the H.264 the dash receives (decoded by AVSampleBufferDisplayLayer).
final class DashPreviewRenderer {
    let layer = AVSampleBufferDisplayLayer()
    private var format: CMVideoFormatDescription?
    private var waitingForKey = true
    var enabled = true

    init() {
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = UIColor.black.cgColor
    }

    func reset() {
        DispatchQueue.main.async {
            self.layer.flushAndRemoveImage()
            self.format = nil
            self.waitingForKey = true
        }
    }

    /// Annex-B access unit from the session (any thread).
    func enqueue(_ au: Data, isKey: Bool) {
        guard enabled else { return }
        DispatchQueue.main.async { self.enqueueOnMain(au, isKey: isKey) }
    }

    private func enqueueOnMain(_ au: Data, isKey: Bool) {
        let units = Self.nalUnits(au)
        if isKey {
            let sps = units.first { $0.first.map { $0 & 0x1f == 7 } ?? false }
            let pps = units.first { $0.first.map { $0 & 0x1f == 8 } ?? false }
            if let sps, let pps { format = Self.makeFormat(sps: sps, pps: pps) ?? format }
            waitingForKey = false
        }
        guard !waitingForKey, let format else { return }
        if layer.status == .failed { layer.flush(); waitingForKey = true; return }

        var avcc = [UInt8]()
        for n in units where n.first.map({ ![7, 8].contains($0 & 0x1f) }) ?? false {
            let len = UInt32(n.count)
            avcc += [UInt8(len >> 24), UInt8((len >> 16) & 0xff), UInt8((len >> 8) & 0xff), UInt8(len & 0xff)]
            avcc += n
        }
        guard !avcc.isEmpty else { return }
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: avcc.count,
                                                 blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
                                                 dataLength: avcc.count, flags: 0, blockBufferOut: &block) == noErr,
              let block else { return }
        avcc.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block,
                                                                offsetIntoDestination: 0, dataLength: avcc.count) }
        var sample: CMSampleBuffer?
        var size = avcc.count
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1,
                                        sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1,
                                        sampleSizeArray: &size, sampleBufferOut: &sample) == noErr,
              let sample else { return }
        if let atts = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary],
           let first = atts.first {
            first[kCMSampleAttachmentKey_DisplayImmediately] = true
        }
        layer.enqueue(sample)
    }

    static func nalUnits(_ d: Data) -> [[UInt8]] {
        let b = [UInt8](d)
        var starts = [Int]()
        var i = 0
        while i + 3 < b.count {
            if b[i] == 0 && b[i + 1] == 0 && b[i + 2] == 0 && b[i + 3] == 1 { starts.append(i + 4); i += 4 } else { i += 1 }
        }
        return starts.enumerated().map { idx, s in
            Array(b[s..<(idx + 1 < starts.count ? starts[idx + 1] - 4 : b.count)])
        }
    }

    static func makeFormat(sps: [UInt8], pps: [UInt8]) -> CMVideoFormatDescription? {
        var fmt: CMVideoFormatDescription?
        let st = sps.withUnsafeBufferPointer { s in
            pps.withUnsafeBufferPointer { p in
                CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: nil, parameterSetCount: 2, parameterSetPointers: [s.baseAddress!, p.baseAddress!],
                    parameterSetSizes: [sps.count, pps.count], nalUnitHeaderLength: 4, formatDescriptionOut: &fmt)
            }
        }
        return st == noErr ? fmt : nil
    }
}

struct DashPreviewView: UIViewRepresentable {
    let renderer: DashPreviewRenderer

    func makeUIView(context: Context) -> LayerHost {
        let v = LayerHost()
        v.hosted = renderer.layer
        v.layer.addSublayer(renderer.layer)
        return v
    }

    func updateUIView(_ v: LayerHost, context: Context) {}

    final class LayerHost: UIView {
        var hosted: CALayer?
        override func layoutSubviews() {
            super.layoutSubviews()
            hosted?.frame = bounds
        }
    }
}
