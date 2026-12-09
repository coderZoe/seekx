import Foundation

/// 一条 HTTPS 记录里的 ECH 公钥（ECHConfigList）和记录的有效期（秒）
nonisolated struct EchRecord: Sendable {
    let keys: Data
    let ttl: Int
}

/// DNS 回答读到一半就没了
nonisolated struct DnsMessageTruncated: Error {}

/// 加密 DNS（RFC 8484）的报文：只拼查一个域名 HTTPS 记录的问题，只读回答里 HTTPS 记录（RFC 9460）的 ech 参数
nonisolated enum DnsMessages {
    static let mediaType = "application/dns-message"

    private static let typeHTTPS: UInt16 = 65
    private static let classIN: UInt16 = 1
    private static let recursionDesired: UInt16 = 0x0100
    private static let rcodeMask: UInt16 = 0x000F
    private static let pointer: UInt8 = 0xC0
    private static let echParameter: UInt16 = 5

    /// 查 host 的 HTTPS 记录的问题：编号 0（照 RFC 8484 便于缓存）、要求递归
    static func httpsQuery(_ host: String) -> Data {
        var message = Data()
        for value: UInt16 in [0, recursionDesired, 1, 0, 0, 0] { message.appendShort(value) }
        for label in host.split(separator: ".") {
            let bytes = Array(label.utf8)
            message.append(UInt8(bytes.count))
            message.append(contentsOf: bytes)
        }
        message.append(UInt8(0))
        message.appendShort(typeHTTPS)
        message.appendShort(classIN)
        return message
    }

    /// 回答里第一条带 ech 参数的 HTTPS 记录；DNS 报错或者没有这样的记录时为 nil，报文读不通时抛出 `DnsMessageTruncated`
    static func echRecord(_ message: Data) throws -> EchRecord? {
        var reader = Reader(message)
        _ = try reader.u16()
        guard try reader.u16() & rcodeMask == 0 else { return nil }
        let questions = try reader.u16()
        let answers = try reader.u16()
        try reader.skip(4)
        for _ in 0..<questions {
            try reader.skipName()
            try reader.skip(4)
        }
        for _ in 0..<answers {
            try reader.skipName()
            let type = try reader.u16()
            _ = try reader.u16()
            let ttl = try reader.u32()
            let data = try reader.bytes(Int(try reader.u16()))
            if type == typeHTTPS, let keys = try echParameter(data) { return EchRecord(keys: keys, ttl: Int(ttl)) }
        }
        return nil
    }

    /// HTTPS 记录的内容：优先级、目标名（不压缩）、一串参数（键、长度、值）
    private static func echParameter(_ data: Data) throws -> Data? {
        var reader = Reader(data)
        _ = try reader.u16()
        try reader.skipName()
        while !reader.atEnd {
            let key = try reader.u16()
            let value = try reader.bytes(Int(try reader.u16()))
            if key == echParameter { return value }
        }
        return nil
    }

    /// 按网络字节序往后读，读过头时抛出 `DnsMessageTruncated`
    private struct Reader {
        private let bytes: [UInt8]
        private var offset = 0

        init(_ data: Data) {
            bytes = Array(data)
        }

        var atEnd: Bool { offset >= bytes.count }

        mutating func u8() throws -> UInt8 {
            guard offset < bytes.count else { throw DnsMessageTruncated() }
            defer { offset += 1 }
            return bytes[offset]
        }

        mutating func u16() throws -> UInt16 {
            UInt16(try u8()) << 8 | UInt16(try u8())
        }

        mutating func u32() throws -> UInt32 {
            UInt32(try u16()) << 16 | UInt32(try u16())
        }

        mutating func bytes(_ count: Int) throws -> Data {
            guard count >= 0, count <= bytes.count - offset else { throw DnsMessageTruncated() }
            defer { offset += count }
            return Data(bytes[offset..<offset + count])
        }

        mutating func skip(_ count: Int) throws {
            _ = try bytes(count)
        }

        /// 跳过一个域名：一节节的标签以 0 结尾，或者在某处换成指向前面的指针
        mutating func skipName() throws {
            while true {
                let length = try u8()
                if length == 0 { return }
                if length & DnsMessages.pointer == DnsMessages.pointer {
                    _ = try u8()
                    return
                }
                try skip(Int(length))
            }
        }
    }
}

nonisolated private extension Data {
    /// 按网络字节序写两个字节
    mutating func appendShort(_ value: UInt16) {
        append(contentsOf: [UInt8(value >> 8), UInt8(value & 0xFF)])
    }
}
