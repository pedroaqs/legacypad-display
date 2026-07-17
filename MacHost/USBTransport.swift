import Foundation
import Darwin

final class USBTransport {
    var onStatus: ((String) -> Void)?

    private let queue = DispatchQueue(label: "iPadDisplay.usb")
    private var descriptor: Int32 = -1
    private var reconnectTimer: DispatchSourceTimer?

    var isConnected: Bool { queue.sync { descriptor >= 0 } }

    func start() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now(), repeating: 1.0)
            timer.setEventHandler { [weak self] in self?.connectIfNeeded() }
            self.reconnectTimer = timer
            timer.resume()
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.reconnectTimer?.cancel()
            self?.reconnectTimer = nil
            self?.disconnect()
        }
    }

    func send(type: FramePacketType, flags: UInt8 = 0, payload: Data) {
        let packet = FrameProtocol.packet(type: type, flags: flags, payload: payload)
        queue.async { [weak self] in self?.write(packet) }
    }

    private func connectIfNeeded() {
        guard descriptor < 0 else { return }
        var message = [CChar](repeating: 0, count: 256)
        let fd = IPDUSBMuxConnect(FrameProtocol.port, &message, message.count)
        guard fd >= 0 else {
            let text = String(cString: message)
            status(text.isEmpty ? "Esperando el iPad por USB…" : text)
            return
        }
        descriptor = fd
        status("iPad conectado por USB")
    }

    private func write(_ data: Data) {
        guard descriptor >= 0 else { return }
        let success = data.withUnsafeBytes { raw -> Bool in
            guard var cursor = raw.baseAddress else { return true }
            var remaining = raw.count
            while remaining > 0 {
                let count = Darwin.write(descriptor, cursor, remaining)
                if count <= 0 { return false }
                remaining -= count
                cursor = cursor.advanced(by: count)
            }
            return true
        }
        if !success {
            disconnect()
            status("Se perdió la conexión USB; reconectando…")
        }
    }

    private func disconnect() {
        if descriptor >= 0 { Darwin.close(descriptor) }
        descriptor = -1
    }

    private func status(_ value: String) {
        DispatchQueue.main.async { [weak self] in self?.onStatus?(value) }
    }
}
