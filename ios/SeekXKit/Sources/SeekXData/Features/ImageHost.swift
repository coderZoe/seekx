@_spi(SiteAccess) import SeekXCore
import Combine
import Foundation
import UIKit

private let imageKeys = ImageHostKeys()
/// 识别图片格式要看开头多少个字节
nonisolated private let headBytes = 12
nonisolated private let bytesPerMB = 1024 * 1024
private let jsonAccept = "application/json"

/// NodeImage 核对过授权、却读不到密钥时给用户看的说明
private let keyMissing = "没有取到 NodeImage 的密钥"

/// NodeImage 图床：用 NodeSeek 账号授权登录后取到这个账号的密钥，按 NodeSeek 账号分开存在钥匙串，上传、列出和删除图片时带上；
/// 上传的图片格式图床不收时转成 JPEG，超过大小上限时先压缩
public final class ImageHost: ObservableObject {
    /// 当前 NodeSeek 账号授权过没有：授权成功、密钥用不了、换账号和退出时跟着变
    @Published public private(set) var authorized: Bool

    private let site: SiteClient
    private let sessionStore: SessionStore
    /// 读出来过的密钥，第一次用到时才从钥匙串读
    private var keys: [Int: String] = [:]

    init(site: SiteClient, sessionStore: SessionStore) {
        self.site = site
        self.sessionStore = sessionStore
        authorized = Self.hasKey(sessionStore.identity)
        sessionStore.followIdentity { [weak self] who in self?.authorized = Self.hasKey(who) }
    }

    /// 用户在原生对话框里确认后调，照两站网页的做法：用当前账号向 NodeSeek 要一份给 NodeImage 的授权，交给 NodeImage 核对，核对过 NodeImage 就登录了，
    /// 再取密钥存到这个账号名下。NodeImage 登录的 Cookie 只在这次授权的内存里。没成时抛出的错能直接给用户看
    public func authorize() async throws {
        try await failing("授权") {
            let owner = sessionStore.identity
            let uid = try sessionStore.requireUser("登录后才能上传图片").uid
            let session = site.session
            let grant = try await SiteWork.run(.interactive("图床授权")) {
                try await site.read(NodeSeek.imageGrantUrl, on: session) { try NodeSeek.parseImageGrant($0) }
            }
            let cookies = MemoryCookies()
            try await signIn(grant, cookies)
            guard let key = try await fetchKey(cookies) else { throw DataError.image(keyMissing) }
            keys[uid] = key
            imageKeys.put(uid, key)
            if sessionStore.identity == owner { authorized = true }
        }
    }

    /// 上传一张图片，返回插入正文的 Markdown；load 读出这张图片（从相册里取），读不到时为 nil。登录失效时清掉密钥。
    /// 没传成时给用户看的说明前面带上"图片上传"
    public func upload(_ load: () async throws -> Data?) async throws -> String {
        try await failing("图片上传") {
            guard let bytes = try await load() else { throw DataError.image("读不到这张图片") }
            let (data, type) = try await Self.prepare(bytes)
            let (body, contentType) = NodeSeek.imageUploadForm(data, type: type).multipart()
            var request = URLRequest(url: URL(string: NodeSeek.imageUploadUrl)!)
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
            return try await call(request) { try NodeSeek.parseImageUpload(status: $0, text: $1) }
        }
    }

    /// 当前账号在图床上传过的全部图片，按图床给的顺序
    public func images() async throws -> [HostedImage] {
        try await failing("获取图片列表") {
            try await call(URLRequest(url: URL(string: NodeSeek.imageListUrl)!)) { try NodeSeek.parseImageList(status: $0, text: $1) }
        }
    }

    /// 删除图床上的一张图片，删了就找不回来
    public func delete(_ id: String) async throws {
        try await failing("删除图片") {
            var request = URLRequest(url: URL(string: NodeSeek.imageDeleteUrl(id))!)
            request.httpMethod = "DELETE"
            try await call(request) { try NodeSeek.parseImageDelete(status: $0, text: $1) }
        }
    }

    /// 把授权交给 NodeImage 核对，登录的 Cookie 收在 cookies 里；不让登录时抛出带它原话的错
    private func signIn(_ grant: ImageGrant, _ cookies: MemoryCookies) async throws {
        var request = URLRequest(url: URL(string: NodeSeek.imageVerifyUrl)!)
        request.httpMethod = "POST"
        request.httpBody = Data(NodeSeek.imageVerifyBody(grant).utf8)
        request.setValue(NodeSeek.jsonType, forHTTPHeaderField: "Content-Type")
        request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        let reply = try await site.outside(request, cookies: cookies)
        if let problem = NodeSeek.imageVerifyProblem(status: reply.code, text: reply.text) { throw DataError.image(problem) }
    }

    /// 带着 cookies 里 NodeImage 的登录取密钥，没登录时为 nil
    private func fetchKey(_ cookies: MemoryCookies) async throws -> String? {
        var request = URLRequest(url: URL(string: NodeSeek.imageKeyUrl)!)
        request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        return NodeSeek.parseImageKey(try await site.outside(request, cookies: cookies).text)
    }

    /// 带上当前账号的密钥发给图床，读回答：做成了返回结果；没有能用的密钥或被图床说登录失效时记成没授权，被拒时把图床的原因交给用户
    private func call<T>(_ request: URLRequest, parse: (Int, String) throws -> ImageHostReply<T>) async throws -> T {
        let owner = sessionStore.identity
        guard let key = currentKey(owner) else { throw unauthorized(owner) }
        var request = request
        request.setValue(key, forHTTPHeaderField: NodeSeek.imageKeyHeader)
        request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        let reply = try await site.outside(request)
        switch try parse(reply.code, reply.text) {
        case .done(let value): return value
        case .loginExpired:
            forgetKey(owner)
            throw unauthorized(owner)
        case .refused(let reason): throw DataError.image(reason)
        }
    }

    private func currentKey(_ owner: Identity) -> String? {
        guard let uid = owner.uid else { return nil }
        if let known = keys[uid] { return known }
        let stored = imageKeys.get(uid)
        keys[uid] = stored
        return stored
    }

    /// 图床不认 owner 的密钥了，不再留着
    private func forgetKey(_ owner: Identity) {
        guard let uid = owner.uid else { return }
        keys[uid] = nil
        imageKeys.remove(uid)
    }

    /// owner 没有能用的密钥（没存、这次读不出或被图床拒绝）：记成没授权，下次上传或管理前重新授权
    private func unauthorized(_ owner: Identity) -> DataError {
        if sessionStore.identity == owner { authorized = false }
        return .imageLoginRequired
    }

    /// 这个身份存没存密钥，只看有没有、不读出来
    private static func hasKey(_ who: Identity) -> Bool {
        who.uid.map(imageKeys.has) ?? false
    }

    /// 转成图床接受的格式和大小：认不出的格式（比如相机拍的 HEIC）转成 JPEG；超过上限的压缩，动图压不了时报错
    @concurrent
    private nonisolated static func prepare(_ bytes: Data) async throws -> (Data, ImageType) {
        guard let type = NodeSeek.imageType(bytes.prefix(headBytes)) else { return try reencode(bytes) }
        guard bytes.count > NodeSeek.imageMaxBytes else { return (bytes, type) }
        if type == .gif { throw DataError.image("动图超过 \(NodeSeek.imageMaxBytes / bytesPerMB) MB，无法上传") }
        return try reencode(bytes)
    }

    /// 重新编码成 JPEG：系统不会编码 WebP，超过上限的 WebP、PNG 也转成 JPEG
    private nonisolated static func reencode(_ bytes: Data) throws -> (Data, ImageType) {
        guard let image = UIImage(data: bytes), let jpeg = image.jpegData(compressionQuality: imageCompressQuality) else {
            throw DataError.image("无法识别的图片格式")
        }
        return (jpeg, .jpeg)
    }
}

/// 按 NodeSeek 账号加密存在本机的图床密钥：钥匙串里一组，一个账号的密钥名叫 nodeimage- 加 uid
nonisolated struct ImageHostKeys: Sendable {
    private let secrets = SecretStore(service: "com.coderzoe.seekx.nodeimage")

    /// 存没存 uid 这个账号的密钥，只看有没有、不读出来
    func has(_ uid: Int) -> Bool { secrets.contains(entry(uid)) }

    /// uid 这个账号的密钥，没存或读不出来时为 nil
    func get(_ uid: Int) -> String? { secrets.get(entry(uid)) }

    func put(_ uid: Int, _ key: String) { secrets.put(entry(uid), key) }

    func remove(_ uid: Int) { secrets.remove(entry(uid)) }

    private func entry(_ uid: Int) -> String { "nodeimage-" + String(uid) }
}
