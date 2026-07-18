import UIKit
import AVFoundation
import CoreMedia

final class H264DisplayDecoder {
    let displayLayer = AVSampleBufferDisplayLayer()
    private var formatDescription: CMVideoFormatDescription?

    init() {
        displayLayer.videoGravity = .resize
        displayLayer.contentsScale = UIScreen.main.scale
        displayLayer.isOpaque = true
        displayLayer.drawsAsynchronously = true
        displayLayer.backgroundColor = UIColor.black.cgColor
    }

    func configure(_ payload: Data) {
        guard let spsLengthValue = payload.uint16BE(at: 4),
              let ppsLengthValue = payload.uint16BE(at: 6) else { return }
        let spsLength = Int(spsLengthValue)
        let ppsLength = Int(ppsLengthValue)
        guard payload.count >= 8 + spsLength + ppsLength else { return }
        let sps = payload.subdata(in: 8..<(8 + spsLength))
        let pps = payload.subdata(in: (8 + spsLength)..<(8 + spsLength + ppsLength))

        sps.withUnsafeBytes { spsRaw in
            pps.withUnsafeBytes { ppsRaw in
                guard let spsBase = spsRaw.bindMemory(to: UInt8.self).baseAddress,
                      let ppsBase = ppsRaw.bindMemory(to: UInt8.self).baseAddress else { return }
                var pointers: [UnsafePointer<UInt8>] = [spsBase, ppsBase]
                var sizes = [spsLength, ppsLength]
                var description: CMFormatDescription?
                let status = CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault, parameterSetCount: 2,
                    parameterSetPointers: &pointers, parameterSetSizes: &sizes,
                    nalUnitHeaderLength: 4, formatDescriptionOut: &description)
                if status == noErr {
                    self.formatDescription = description
                    DispatchQueue.main.async { [weak self] in
                        self?.displayLayer.flushAndRemoveImage()
                    }
                }
            }
        }
    }

    func decode(_ payload: Data, keyFrame: Bool) {
        guard let format = formatDescription else { return }
        var blockBuffer: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault,
            memoryBlock: nil, blockLength: payload.count,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
            offsetToData: 0, dataLength: payload.count, flags: 0,
            blockBufferOut: &blockBuffer) == kCMBlockBufferNoErr,
              let block = blockBuffer else { return }
        let copied = payload.withUnsafeBytes { raw in
            CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: block,
                offsetIntoDestination: 0, dataLength: payload.count)
        }
        guard copied == kCMBlockBufferNoErr else { return }

        var sampleBuffer: CMSampleBuffer?
        var size = payload.count
        guard CMSampleBufferCreateReady(allocator: kCFAllocatorDefault,
            dataBuffer: block, formatDescription: format, sampleCount: 1,
            sampleTimingEntryCount: 0, sampleTimingArray: nil,
            sampleSizeEntryCount: 1, sampleSizeArray: &size,
            sampleBufferOut: &sampleBuffer) == noErr,
              let sample = sampleBuffer else { return }

        if let array = CMSampleBufferGetSampleAttachmentsArray(sample,
            createIfNecessary: true) as? [NSMutableDictionary], let attachment = array.first {
            attachment[kCMSampleAttachmentKey_DisplayImmediately] = true
            if !keyFrame { attachment[kCMSampleAttachmentKey_NotSync] = true }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.displayLayer.status == .failed { self.displayLayer.flush() }
            self.displayLayer.enqueue(sample)
        }
    }

    func flush() { DispatchQueue.main.async { self.displayLayer.flushAndRemoveImage() } }
}
