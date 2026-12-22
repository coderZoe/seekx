import Foundation

/// 要直连的站点：挂在 Cloudflare 上、在国内被拦的 NodeSeek（帖子里的图片也在它的子域名上）和 NodeImage 图床，连同子域名
nonisolated private let directDomains = ["nodeseek.com", "nodeimage.com"]

/// host 是不是要直连的站点
nonisolated func isDirectHost(_ host: String?) -> Bool {
    guard let host = host?.lowercased() else { return false }
    return directDomains.contains { host == $0 || host.hasSuffix(".\($0)") }
}

/// 免代理直连：要直连的站点不问系统 DNS，连 `node` 这个 Cloudflare 节点，握手用 ECH 把域名加密（Rust 写的连接库，见 `LibraryClient`），
/// 查不到公钥时宁可连不上也不发出明文的域名。请求头照系统网络库补上语言和压缩格式（`LibraryHeaders`）；公钥换了、握手被拒时重查一次再发，
/// 直连出别的错时调 `onTrouble`（自动优选靠它重新测速）。节点由 `Connections` 换
final class DirectConnection {
    let keys: EchKeys
    private let headers: LibraryHeaders
    /// 现在的客户端，建它时用的节点、公钥，和上次用它的时间
    private var current: (node: String, keys: Data, client: LibraryClient, usedAt: ContinuousClock.Instant)?

    /// 直连用的 Cloudflare 节点，不直连时为 nil
    var node: String?

    /// 直连的请求没连上、没握完手时调
    var onTrouble: () -> Void = {}

    init(system: SystemTransport, headers: LibraryHeaders) {
        self.headers = headers
        keys = EchKeys(transport: system)
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let node else { throw URLError(.cannotConnectToHost) }
        do {
            do {
                return try await client(node).send(headers.complete(request))
            } catch is EchRejected {
                _ = try await keys.refresh()
                return try await client(node).send(headers.complete(request))
            }
        } catch let error as URLError where error.code == .cancelled {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch is EchRejected {
            onTrouble()
            throw URLError(.secureConnectionFailed, url: request.url, detail: "ECH 公钥重查后仍被拒")
        } catch let error as EchKeysUnavailable {
            onTrouble()
            throw URLError(.cannotFindHost, url: request.url, detail: "查不到 ECH 公钥：\(error.cause.map { "\($0)" } ?? "没有记录")")
        } catch {
            onTrouble()
            throw error
        }
    }

    /// 手机换了网络：留着的连接还在原来的网络上，之后的请求建新的
    func networkChanged() {
        current = nil
    }

    /// 现在的节点和公钥用的客户端：公钥过期了先重查；节点或公钥换了、连接闲得太久（`directIdleLimit`）时建新的
    private func client(_ node: String) async throws -> LibraryClient {
        let keys = try await keys.current()
        let now = ContinuousClock.now
        if let current, current.node == node, current.keys == keys, now - current.usedAt < directIdleLimit {
            self.current?.usedAt = now
            return current.client
        }
        guard let made = LibraryClient.direct(node: node, keys: keys, timeout: siteRequestTimeout) else {
            throw URLError(.secureConnectionFailed, detail: "节点或公钥用不了")
        }
        current = (node, keys, made, now)
        return made
    }
}
