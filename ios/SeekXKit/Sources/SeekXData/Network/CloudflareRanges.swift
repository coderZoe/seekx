import Foundation

/// Cloudflare 的 IPv4 地址段，照 Cloudflare 公布的清单（https://www.cloudflare.com/ips-v4，2026-12-02 核对）。
/// 系统 DNS 给 Cloudflare 上的站点的地址不在这些段里，就是被污染了；找更快的节点时从这些段里挑地址测
nonisolated enum CloudflareRanges {
    private static let ranges = [
        "173.245.48.0/20", "103.21.244.0/22", "103.22.200.0/22", "103.31.4.0/22",
        "141.101.64.0/18", "108.162.192.0/18", "190.93.240.0/20", "188.114.96.0/20",
        "197.234.240.0/22", "198.41.128.0/17", "162.158.0.0/15", "104.16.0.0/13",
        "104.24.0.0/14", "172.64.0.0/13", "131.0.72.0/22",
    ].compactMap(Block.init)

    /// 这个地址是不是 Cloudflare 的；不是 IPv4 地址时算不是
    static func contains(_ address: String) -> Bool {
        guard let value = ipv4Value(address) else { return false }
        return ranges.contains { value & $0.mask == $0.base }
    }

    /// 每个段按 `scanBlockBits` 切成一块块，每块随机挑一个地址（不挑块里的第一个），比一块还小的段整段算一块
    static func spread() -> [String] {
        ranges.flatMap { $0.spread(blockBits: scanBlockBits) }
    }

    /// 一个地址段：前 bits 位是 base
    private struct Block {
        let base: UInt32
        let mask: UInt32
        let bits: Int

        init?(_ cidr: String) {
            let parts = cidr.split(separator: "/")
            guard parts.count == 2, let base = ipv4Value(String(parts[0])), let bits = Int(parts[1]), (1...32).contains(bits) else { return nil }
            mask = UInt32.max << (32 - bits)
            self.base = base & mask
            self.bits = bits
        }

        func spread(blockBits: Int) -> [String] {
            let cut = max(bits, blockBits)
            let blockSize = UInt64(1) << (32 - cut)
            return (0..<(1 << (cut - bits))).map { block in
                let offset = UInt64(block) * blockSize + 1 + UInt64.random(in: 0..<(blockSize - 1))
                return ipv4Text(base + UInt32(offset))
            }
        }
    }
}

/// text 是 IPv4 地址时返回它的规整写法（去掉前后空白、每段去掉多余的 0），不是时为 nil
nonisolated func ipv4(_ text: String) -> String? {
    ipv4Value(text.trimmingCharacters(in: .whitespaces)).map(ipv4Text)
}

nonisolated private func ipv4Value(_ text: String) -> UInt32? {
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 4 else { return nil }
    var value: UInt32 = 0
    for part in parts {
        guard (1...3).contains(part.count), part.allSatisfy(\.isASCIIDigit), let octet = UInt32(part), octet <= 255 else { return nil }
        value = value << 8 | octet
    }
    return value
}

nonisolated private func ipv4Text(_ value: UInt32) -> String {
    (0..<4).map { String(value >> (24 - 8 * $0) & 0xFF) }.joined(separator: ".")
}

nonisolated private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
