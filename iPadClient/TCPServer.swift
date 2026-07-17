import Foundation
import Darwin

final class TCPServer {
    var onStatus: ((String) -> Void)?
    var onPacket: ((FramePacketType, UInt8, Data) -> Void)?

    private let queue = DispatchQueue(label: "iPadDisplay.server", qos: .userInteractive)
    private var listeningSocket: Int32 = -1
    private var clientSocket: Int32 = -1
    private var running = false

    func start() {
        queue.async { [weak self] in self?.run() }
    }

    func stop() {
        running = false
        closeSocket(&clientSocket)
        closeSocket(&listeningSocket)
    }

    private func run() {
        guard !running else { return }
        running = true
        while running {
            if listeningSocket < 0, !openListener() {
                status("No se pudo abrir el receptor USB")
                Thread.sleep(forTimeInterval: 1)
                continue
            }
            status("Conecta el cable Lightning al Mac")
            var address = sockaddr()
            var length: socklen_t = socklen_t(MemoryLayout<sockaddr>.size)
            let accepted = Darwin.accept(listeningSocket, &address, &length)
            if accepted < 0 { continue }
            clientSocket = accepted
            var one: Int32 = 1
            setsockopt(accepted, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout.size(ofValue: one)))
            status("Recibiendo pantalla por USB")
            readPackets(from: accepted)
            closeSocket(&clientSocket)
            status("Cable desconectado; esperando reconexión…")
        }
    }

    private func openListener() -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return false }
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, socklen_t(MemoryLayout.size(ofValue: one)))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = FrameProtocol.port.bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, listen(fd, 1) == 0 else { Darwin.close(fd); return false }
        listeningSocket = fd
        return true
    }

    private func readPackets(from fd: Int32) {
        while running {
            guard let header = readExactly(FrameProtocol.headerSize, from: fd),
                  header.uint32BE(at: 0) == FrameProtocol.magic,
                  let typeRaw = header.first(at: 4),
                  let type = FramePacketType(rawValue: typeRaw),
                  let flags = header.first(at: 5),
                  let lengthValue = header.uint32BE(at: 8) else { return }
            let length = Int(lengthValue)
            guard length >= 0, length <= 16 * 1024 * 1024,
                  let payload = readExactly(length, from: fd) else { return }
            onPacket?(type, flags, payload)
        }
    }

    private func readExactly(_ count: Int, from fd: Int32) -> Data? {
        if count == 0 { return Data() }
        var data = Data(count: count)
        let success = data.withUnsafeMutableBytes { raw -> Bool in
            guard var cursor = raw.baseAddress else { return false }
            var remaining = count
            while remaining > 0 {
                let n = Darwin.read(fd, cursor, remaining)
                if n <= 0 { return false }
                cursor = cursor.advanced(by: n)
                remaining -= n
            }
            return true
        }
        return success ? data : nil
    }

    private func closeSocket(_ fd: inout Int32) {
        if fd >= 0 { shutdown(fd, SHUT_RDWR); Darwin.close(fd); fd = -1 }
    }

    private func status(_ text: String) {
        DispatchQueue.main.async { [weak self] in self?.onStatus?(text) }
    }
}

private extension Data {
    func first(at index: Int) -> UInt8? {
        guard index >= 0, index < count else { return nil }
        return self[self.startIndex.advanced(by: index)]
    }
}
