import Foundation
import Network

/// 系统网络库发 HTTPS 请求时带的压缩格式（2026-12-14 在模拟器上看过，和浏览器一样），连接库三种都解得开
nonisolated private let acceptEncoding = "gzip, deflate, br"

/// 经连接库（Rust）发的请求要照样带上的两个头，系统网络库平时自己加：语言和压缩格式。
/// 语言照系统的：在本机回环地址上开一个端口，让系统网络库往那里发一个请求，读它带的语言（不出手机）。系统语言一换 app 就会被结束重开，
/// 量到一次就一直用，没量到时下一个请求再量。压缩格式用系统发 HTTPS 时带的那几种：回环上是明文 HTTP，系统不带 br，不从那里取
final class LibraryHeaders {
    private var language: String?
    private var measuring: Task<String?, Never>?

    /// 补上请求自己没写的这两个头
    func complete(_ request: URLRequest) async -> URLRequest {
        var request = request
        if request.value(forHTTPHeaderField: "Accept-Encoding") == nil {
            request.setValue(acceptEncoding, forHTTPHeaderField: "Accept-Encoding")
        }
        if request.value(forHTTPHeaderField: "Accept-Language") == nil, let language = await acceptLanguage() {
            request.setValue(language, forHTTPHeaderField: "Accept-Language")
        }
        return request
    }

    private func acceptLanguage() async -> String? {
        if let language { return language }
        if let measuring { return await measuring.value }
        let task = Task { await LoopbackRequest.acceptLanguage(timeout: systemHeadersTimeout) }
        measuring = task
        let measured = await task.value
        measuring = nil
        language = measured
        return measured
    }
}

/// 在本机回环地址上收系统网络库发来的一个请求
nonisolated private enum LoopbackRequest {
    /// 系统网络库往请求里加的 Accept-Language；开不了端口、timeout 内没收到时为 nil
    static func acceptLanguage(timeout: TimeInterval) async -> String? {
        do {
            let head = try await withThrowingTaskGroup(of: String.self) { group in
                group.addTask { try await receiveHead() }
                group.addTask {
                    try await Task.sleep(for: .seconds(timeout))
                    throw URLError(.timedOut, detail: "本机端口没收到请求")
                }
                defer { group.cancelAll() }
                guard let head = try await group.next() else { throw CancellationError() }
                return head
            }
            return head.components(separatedBy: "\r\n").lazy
                .compactMap { line -> String? in
                    let parts = line.split(separator: ":", maxSplits: 1)
                    guard parts.count == 2, parts[0].caseInsensitiveCompare("Accept-Language") == .orderedSame else { return nil }
                    return parts[1].trimmingCharacters(in: .whitespaces)
                }
                .first
        } catch {
            Diagnostics.failed("量系统加的请求头", error)
            return nil
        }
    }

    /// 在本机开一个端口，让系统网络库往那里发一个请求，返回收到的请求头
    private static func receiveHead() async throws -> String {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        defer { listener.cancel() }
        let queue = DispatchQueue(label: "seekx.loopback-request")
        let (ready, readySink) = AsyncStream.makeStream(of: Bool.self)
        let (heads, headSink) = AsyncStream.makeStream(of: String.self)
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: readySink.yield(true)
            case .failed, .cancelled: readySink.yield(false)
            default: break
            }
        }
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            readHead(connection, Data()) { head in
                headSink.yield(head)
                let reply = Data("HTTP/1.1 204 No Content\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
                connection.send(content: reply, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: queue)
        guard await ready.first(where: { _ in true }) == true, let port = listener.port, let url = URL(string: "http://127.0.0.1:\(port.rawValue)/") else {
            throw URLError(.cannotConnectToHost, detail: "本机端口没开起来")
        }

        // 手机设了代理时也不经过它
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let sending = Task { _ = try? await session.data(from: url) }
        defer { sending.cancel() }
        guard let head = await heads.first(where: { _ in true }) else { throw CancellationError() }
        return head
    }

    /// 读到请求头结束（空行）或者读够上限就交给 done
    private static func readHead(_ connection: NWConnection, _ read: Data, done: @escaping @Sendable (String) -> Void) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: requestHeadLimit) { data, _, finished, error in
            let all = read + (data ?? Data())
            if all.range(of: Data("\r\n\r\n".utf8)) != nil || all.count >= requestHeadLimit || finished || error != nil {
                done(String(decoding: all, as: UTF8.self))
            } else {
                readHead(connection, all, done: done)
            }
        }
    }
}

/// 收请求头最多收多少字节：系统网络库发的请求头只有几百字节
nonisolated private let requestHeadLimit = 16 * 1024
