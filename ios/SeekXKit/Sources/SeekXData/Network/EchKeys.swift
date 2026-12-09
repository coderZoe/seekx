import Foundation

/// Cloudflare 所有网站共用的 ECH 公钥挂在这个域名的 HTTPS 记录里
private let echHost = "cloudflare-ech.com"

/// 查 ECH 公钥用的加密 DNS，按这个顺序问，前一家查不到再问下一家；都在国内，只查这一条记录
public enum DohServer: CaseIterable, Sendable {
    case aliDns, dnsPod

    var url: URL {
        switch self {
        case .aliDns: URL(string: "https://dns.alidns.com/dns-query")!
        case .dnsPod: URL(string: "https://doh.pub/dns-query")!
        }
    }
}

/// 查到的 ECH 公钥（ECHConfigList），和是哪家加密 DNS 给的
struct EchKeySet {
    let keys: Data
    let server: DohServer
}

/// 几家加密 DNS 都没查到 ECH 公钥；cause 是最后一家没查到的原因
nonisolated struct EchKeysUnavailable: Error {
    let cause: Error?
}

/// Cloudflare 共用的 ECH 公钥：向国内的加密 DNS 查 cloudflare-ech.com 的 HTTPS 记录，按记录的有效期留着（至少 `echKeysMinTTL`）；
/// Cloudflare 换了公钥、握手被拒时调 `refresh` 重查。查的请求照系统网络发；同时有几处要查时只查一次
final class EchKeys {
    private let transport: SystemTransport
    private var keys: Data?
    private var expiresAt = ContinuousClock.Instant.now
    private var querying: Task<EchKeySet, Error>?

    init(transport: SystemTransport) {
        self.transport = transport
    }

    /// 还在有效期里的公钥，过期了或者还没有时去查；都查不到时抛出 `EchKeysUnavailable`
    func current() async throws -> Data {
        if let keys, ContinuousClock.now < expiresAt { return keys }
        return try await refresh().keys
    }

    /// 重新查一次；正在查时等那一次的结果
    func refresh() async throws -> EchKeySet {
        if let querying { return try await querying.value }
        let query = Task { try await self.ask() }
        querying = query
        defer { querying = nil }
        return try await query.value
    }

    /// 按顺序问每家，第一家给出公钥的就用它
    private func ask() async throws -> EchKeySet {
        var failure: Error?
        for server in DohServer.allCases {
            do {
                guard let record = try await ask(server) else { continue }
                keys = record.keys
                expiresAt = .now + .seconds(max(record.ttl, echKeysMinTTL))
                return EchKeySet(keys: record.keys, server: server)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                failure = error
            }
        }
        throw EchKeysUnavailable(cause: failure)
    }

    /// 向 server 查一次（RFC 8484 的 GET），回答里没有公钥时为 nil
    private func ask(_ server: DohServer) async throws -> EchRecord? {
        var parts = URLComponents(url: server.url, resolvingAgainstBaseURL: false)!
        let query = DnsMessages.httpsQuery(echHost).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        parts.queryItems = [URLQueryItem(name: "dns", value: query)]
        var request = URLRequest(url: parts.url!, timeoutInterval: echKeysTimeout)
        request.setValue(DnsMessages.mediaType, forHTTPHeaderField: "Accept")
        let (data, response) = try await transport.send(request)
        guard (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
        return try DnsMessages.echRecord(data)
    }
}
