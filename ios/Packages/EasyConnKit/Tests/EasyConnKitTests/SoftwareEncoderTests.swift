import XCTest
import CryptoKit
import CoreMedia
import CoreVideo
import VideoToolbox
@testable import EasyConnKit

/// The screen-off encoder must match tools/pcm_h264.py bit for bit (that one is verified with ffmpeg),
/// and VideoToolbox's own decoder must accept its stream.
final class SoftwareEncoderTests: XCTestCase {
    private func makeFrame(_ w: Int, _ h: Int, change: Bool = false) -> CVPixelBuffer {
        var pb: CVPixelBuffer?
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, nil, &pb)
        let buf = pb!
        CVPixelBufferLockBaseAddress(buf, [])
        let base = CVPixelBufferGetBaseAddress(buf)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(buf)
        for y in 0..<h {
            for x in 0..<w {
                let o = y * stride + x * 4
                var px: [UInt8] = [UInt8((x * 4) & 255), UInt8((y * 5) & 255), UInt8(((x + y) * 3) & 255), 255]
                if change && (16..<32).contains(x) && (16..<32).contains(y) { px = [0, 0, 255, 255] }
                for k in 0..<4 { base[o + k] = px[k] }
            }
        }
        CVPixelBufferUnlockBaseAddress(buf, [])
        return buf
    }

    private func sha(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

    func testMatchesPythonReferenceBitForBit() throws {
        let enc = try SoftwareH264Encoder(width: 64, height: 48)
        var out = [(Data, Bool)]()
        enc.onAccessUnit = { out.append(($0, $1)) }
        enc.encode(makeFrame(64, 48), pts: .zero)
        enc.encode(makeFrame(64, 48), pts: .zero)
        enc.encode(makeFrame(64, 48, change: true), pts: .zero)
        XCTAssertEqual(out.count, 3)
        XCTAssertTrue(out[0].1); XCTAssertFalse(out[1].1); XCTAssertFalse(out[2].1)
        XCTAssertEqual(out[0].0.count, 4659)
        XCTAssertEqual(sha(out[0].0), "a3b5193fb74bc1e9f49cff0912b52bf83cb3f47e54c62e3ed421b6bac15b4836")
        XCTAssertEqual(out[1].0.map { String(format: "%02x", $0) }.joined(), "00000001419a2286c0")
        XCTAssertEqual(out[2].0.count, 394)
        XCTAssertEqual(sha(out[2].0), "8859b8dddfb7a441335ba27acd1a8f3db87c6661b9df804376ed4ab7c441e958")
    }

    func testSameBufferResubmittedIsAnAllSkipFrame() throws {
        let enc = try SoftwareH264Encoder(width: 64, height: 48)
        var sizes = [Int]()
        enc.onAccessUnit = { d, _ in sizes.append(d.count) }
        let f = makeFrame(64, 48)
        enc.encode(f, pts: .zero)
        enc.encode(f, pts: .zero)
        XCTAssertEqual(sizes, [4659, 9])
    }

    func testVideoToolboxDecodesTheStream() throws {
        let w = 800, h = 416
        let enc = try SoftwareH264Encoder(width: w, height: h)
        var aus = [Data]()
        enc.onAccessUnit = { d, _ in aus.append(d) }
        for i in 0..<6 { enc.encode(makeFrame(w, h, change: i % 2 == 1), pts: .zero) }

        // Split Annex-B into NAL units.
        func nals(_ d: Data) -> [Data] {
            let b = [UInt8](d)
            var starts = [Int]()
            var i = 0
            while i + 4 <= b.count {
                if b[i] == 0 && b[i + 1] == 0 && b[i + 2] == 0 && b[i + 3] == 1 { starts.append(i + 4); i += 4 } else { i += 1 }
            }
            return starts.enumerated().map { idx, s in
                let e = idx + 1 < starts.count ? starts[idx + 1] - 4 : b.count
                return Data(b[s..<e])
            }
        }
        let first = nals(aus[0])
        XCTAssertEqual(first.map { $0[0] & 0x1f }, [7, 8, 5])
        var fmt: CMFormatDescription?
        let sps = [UInt8](first[0]), pps = [UInt8](first[1])
        let st = sps.withUnsafeBufferPointer { s in
            pps.withUnsafeBufferPointer { p in
                let ptrs = [s.baseAddress!, p.baseAddress!]
                let sizes = [sps.count, pps.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: nil, parameterSetCount: 2, parameterSetPointers: ptrs, parameterSetSizes: sizes,
                    nalUnitHeaderLength: 4, formatDescriptionOut: &fmt)
            }
        }
        XCTAssertEqual(st, noErr)
        let dims = CMVideoFormatDescriptionGetDimensions(fmt!)
        XCTAssertEqual(dims.width, Int32(w)); XCTAssertEqual(dims.height, Int32(h))

        var session: VTDecompressionSession?
        XCTAssertEqual(VTDecompressionSessionCreate(allocator: nil, formatDescription: fmt!, decoderSpecification: nil,
                                                    imageBufferAttributes: nil, outputCallback: nil,
                                                    decompressionSessionOut: &session), noErr)
        var decoded = 0
        var errors = [OSStatus]()
        for au in aus {
            var avcc = Data()
            for n in nals(au) where ![7, 8].contains(n[0] & 0x1f) {
                var len = UInt32(n.count).bigEndian
                avcc.append(Data(bytes: &len, count: 4))
                avcc.append(n)
            }
            var block: CMBlockBuffer?
            let bytes = [UInt8](avcc)
            CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes.count,
                                               blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
                                               dataLength: bytes.count, flags: 0, blockBufferOut: &block)
            bytes.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!,
                                                                     offsetIntoDestination: 0, dataLength: bytes.count) }
            var sample: CMSampleBuffer?
            var size = bytes.count
            CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: fmt, sampleCount: 1,
                                      sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1,
                                      sampleSizeArray: &size, sampleBufferOut: &sample)
            let s = VTDecompressionSessionDecodeFrame(session!, sampleBuffer: sample!, flags: [], infoFlagsOut: nil) { status, _, image, _, _ in
                if status == noErr && image != nil { decoded += 1 } else { errors.append(status) }
            }
            if s != noErr { errors.append(s) }
        }
        VTDecompressionSessionWaitForAsynchronousFrames(session!)
        VTDecompressionSessionInvalidate(session!)
        XCTAssertEqual(errors, [])
        XCTAssertEqual(decoded, aus.count)
    }
}
