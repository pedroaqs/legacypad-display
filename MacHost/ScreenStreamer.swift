import Foundation
import CoreGraphics
import CoreMedia
import ScreenCaptureKit

enum DisplayMode: Int {
    case nativeRetina
    case moreSpace

    var logicalWidth: Int { self == .nativeRetina ? 1024 : 1366 }
    var logicalHeight: Int { self == .nativeRetina ? 768 : 1024 }
    var scalesToNativePanel: Bool { self == .moreSpace }

    var menuTitle: String {
        switch self {
        case .nativeRetina: return "Máxima nitidez — 1024 × 768 Retina"
        case .moreSpace: return "Más espacio — 1366 × 1024"
        }
    }
}

enum DisplayProfile {
    // Every mode is transmitted at the iPad Air 1 panel's native resolution.
    // Native Retina is pixel-for-pixel; More Space uses macOS downsampling.
    static let streamWidth = 2048
    static let streamHeight = 1536
    static let frameRate: Int32 = 30
    static let averageBitRate = 18_000_000
}

final class ScreenStreamer: NSObject, SCStreamOutput {
    private let displayID: CGDirectDisplayID
    private let displayMode: DisplayMode
    private let encoder = H264Encoder(
        width: Int32(DisplayProfile.streamWidth),
        height: Int32(DisplayProfile.streamHeight),
        frameRate: DisplayProfile.frameRate,
        averageBitRate: DisplayProfile.averageBitRate
    )
    private let transport: USBTransport
    private let captureQueue = DispatchQueue(label: "iPadDisplay.capture", qos: .userInteractive)
    private var stream: SCStream?

    init(displayID: CGDirectDisplayID, displayMode: DisplayMode, transport: USBTransport) {
        self.displayID = displayID
        self.displayMode = displayMode
        self.transport = transport
        super.init()
        encoder.onConfiguration = { [weak transport] data in
            transport?.send(type: .videoConfiguration, payload: data)
        }
        encoder.onFrame = { [weak transport] data, keyFrame in
            transport?.send(type: .videoFrame, flags: keyFrame ? 1 : 0, payload: data)
        }
    }

    func start(completion: @escaping (Error?) -> Void) {
        Task {
            do {
                try await Task.sleep(nanoseconds: 500_000_000)
                let content = try await SCShareableContent.excludingDesktopWindows(false,
                    onScreenWindowsOnly: false)
                guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                    throw StreamError.virtualDisplayMissing
                }
                let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
                let configuration = SCStreamConfiguration()
                configuration.width = DisplayProfile.streamWidth
                configuration.height = DisplayProfile.streamHeight
                configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                configuration.minimumFrameInterval = CMTime(value: 1, timescale: DisplayProfile.frameRate)
                configuration.queueDepth = 2
                configuration.scalesToFit = displayMode.scalesToNativePanel
                configuration.showsCursor = true
                configuration.capturesAudio = false
                let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: captureQueue)
                self.stream = stream
                try await stream.startCapture()
                DispatchQueue.main.async { completion(nil) }
            } catch {
                DispatchQueue.main.async { completion(error) }
            }
        }
    }

    func stop() {
        let current = stream
        stream = nil
        encoder.stop()
        Task { try? await current?.stopCapture() }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of outputType: SCStreamOutputType) {
        guard outputType == .screen,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(
                  sampleBuffer, createIfNecessary: false
              ) as? [[SCStreamFrameInfo: Any]],
              let statusRawValue = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: statusRawValue),
              status == .complete,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        encoder.encode(pixelBuffer)
    }

    enum StreamError: LocalizedError {
        case virtualDisplayMissing
        var errorDescription: String? { "macOS no enumeró la pantalla virtual para capturarla." }
    }
}
