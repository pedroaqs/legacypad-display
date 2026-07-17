import Foundation
import CoreMedia
import VideoToolbox

final class H264Encoder {
    var onConfiguration: ((Data) -> Void)?
    var onFrame: ((Data, Bool) -> Void)?

    private var session: VTCompressionSession?
    private var frameNumber: Int64 = 0
    private let width: Int32
    private let height: Int32
    private let frameRate: Int32
    private let averageBitRate: Int

    init(width: Int32, height: Int32, frameRate: Int32, averageBitRate: Int) {
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.averageBitRate = averageBitRate
    }

    func encode(_ pixelBuffer: CVPixelBuffer) {
        if session == nil { createSession() }
        guard let session = session else { return }
        let pts = CMTime(value: frameNumber, timescale: frameRate)
        frameNumber += 1
        VTCompressionSessionEncodeFrame(session, imageBuffer: pixelBuffer,
            presentationTimeStamp: pts, duration: CMTime(value: 1, timescale: frameRate),
            frameProperties: nil, sourceFrameRefcon: nil, infoFlagsOut: nil)
    }

    func stop() {
        guard let session = session else { return }
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        VTCompressionSessionInvalidate(session)
        self.session = nil
    }

    private func createSession() {
        var created: VTCompressionSession?
        let context = Unmanaged.passUnretained(self).toOpaque()
        let encoderSpecification = [
            kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder as String: true,
            kVTVideoEncoderSpecification_EnableLowLatencyRateControl as String: true
        ] as CFDictionary
        let status = VTCompressionSessionCreate(allocator: kCFAllocatorDefault,
            width: width, height: height, codecType: kCMVideoCodecType_H264,
            encoderSpecification: encoderSpecification, imageBufferAttributes: nil,
            compressedDataAllocator: nil, outputCallback: encoderCallback,
            refcon: context, compressionSessionOut: &created)
        guard status == noErr, let created = created else { return }
        session = created
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_ProfileLevel,
            value: kVTProfileLevel_H264_ConstrainedHigh_AutoLevel)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_AverageBitRate,
            value: averageBitRate as CFNumber)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_MaxFrameDelayCount,
            value: 0 as CFNumber)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_MaxKeyFrameInterval,
            value: (frameRate * 2) as CFNumber)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_ExpectedFrameRate,
            value: frameRate as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(created)
    }

    fileprivate func consume(_ sampleBuffer: CMSampleBuffer) {
        guard CMSampleBufferDataIsReady(sampleBuffer),
              let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer,
            createIfNecessary: false) as? [[CFString: Any]]
        let isKeyFrame = attachments?.first?[kCMSampleAttachmentKey_NotSync] == nil

        if isKeyFrame, let format = CMSampleBufferGetFormatDescription(sampleBuffer),
           let config = makeConfiguration(format) {
            onConfiguration?(config)
        }

        let length = CMBlockBufferGetDataLength(dataBuffer)
        var bytes = Data(count: length)
        let status = bytes.withUnsafeMutableBytes { raw in
            CMBlockBufferCopyDataBytes(dataBuffer, atOffset: 0, dataLength: length,
                destination: raw.baseAddress!)
        }
        if status == kCMBlockBufferNoErr { onFrame?(bytes, isKeyFrame) }
    }

    private func makeConfiguration(_ format: CMFormatDescription) -> Data? {
        var spsPointer: UnsafePointer<UInt8>?
        var spsSize = 0
        var count = 0
        var headerLength: Int32 = 0
        guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format,
            parameterSetIndex: 0, parameterSetPointerOut: &spsPointer,
            parameterSetSizeOut: &spsSize, parameterSetCountOut: &count,
            nalUnitHeaderLengthOut: &headerLength) == noErr else { return nil }
        var ppsPointer: UnsafePointer<UInt8>?
        var ppsSize = 0
        guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format,
            parameterSetIndex: 1, parameterSetPointerOut: &ppsPointer,
            parameterSetSizeOut: &ppsSize, parameterSetCountOut: nil,
            nalUnitHeaderLengthOut: nil) == noErr,
              let sps = spsPointer, let pps = ppsPointer,
              spsSize <= Int(UInt16.max), ppsSize <= Int(UInt16.max) else { return nil }

        var data = Data()
        data.appendUInt16BE(UInt16(width))
        data.appendUInt16BE(UInt16(height))
        data.appendUInt16BE(UInt16(spsSize))
        data.appendUInt16BE(UInt16(ppsSize))
        data.append(sps, count: spsSize)
        data.append(pps, count: ppsSize)
        return data
    }
}

private let encoderCallback: VTCompressionOutputCallback = { refcon, _, status, _, sampleBuffer in
    guard status == noErr, let refcon = refcon, let sampleBuffer = sampleBuffer else { return }
    Unmanaged<H264Encoder>.fromOpaque(refcon).takeUnretainedValue().consume(sampleBuffer)
}
