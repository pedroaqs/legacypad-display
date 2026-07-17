import Foundation

enum FramePacketType: UInt8 {
    case videoConfiguration = 1
    case videoFrame = 2
}

enum FrameProtocol {
    static let magic: UInt32 = 0x4950_4453 // "IPDS"
    static let headerSize = 12
    static let port: UInt16 = 49_152

    static func packet(type: FramePacketType, flags: UInt8 = 0, payload: Data) -> Data {
        var result = Data(capacity: headerSize + payload.count)
        result.appendUInt32BE(magic)
        result.append(type.rawValue)
        result.append(flags)
        result.appendUInt16BE(0)
        result.appendUInt32BE(UInt32(payload.count))
        result.append(payload)
        return result
    }
}

extension Data {
    mutating func appendUInt16BE(_ value: UInt16) {
        var big = value.bigEndian
        Swift.withUnsafeBytes(of: &big) { append(contentsOf: $0) }
    }

    mutating func appendUInt32BE(_ value: UInt32) {
        var big = value.bigEndian
        Swift.withUnsafeBytes(of: &big) { append(contentsOf: $0) }
    }

    func uint16BE(at offset: Int) -> UInt16? {
        guard offset >= 0, count >= offset + 2 else { return nil }
        return withUnsafeBytes { raw in
            let p = raw.baseAddress!.advanced(by: offset)
            return UInt16(bigEndian: p.loadUnaligned(as: UInt16.self))
        }
    }

    func uint32BE(at offset: Int) -> UInt32? {
        guard offset >= 0, count >= offset + 4 else { return nil }
        return withUnsafeBytes { raw in
            let p = raw.baseAddress!.advanced(by: offset)
            return UInt32(bigEndian: p.loadUnaligned(as: UInt32.self))
        }
    }
}
