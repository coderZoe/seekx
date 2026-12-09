@_spi(SiteAccess) import SeekXCore
import Foundation
import Observation
import UIKit

/// 钥匙串里放图床密钥的那一组，一个账号的密钥的名字是 `keyEntryPrefix` 加上 uid
private let imageKeys = SecretStore(service: "com.coderzoe.seekx.nodeimage")
private let keyEntryPrefix = "nodeimage-"
/// 识别图片格式要看开头多少个字节
nonisolated private let headBytes = 12
nonisolated private let bytesPerMB = 1024 * 1024
private let jsonAccept = "application/json"

/// NodeImage 核对过授权、却读不到密钥时给用户看的说明
private let keyMissing = "没有取到 NodeImage 的密钥"

/// NodeImage 图床：用 NodeSeek 账号授权登录后取到这个账号的密钥，按 NodeSeek 账号分开存在钥匙串，上传、列出和删除图片时带上；
/// 上传的图片格式图床不收时转成 JPEG，超过大小上限时先压缩
@Observable
public final class ImageHost {
    /// 当前 NodeSeek 账号授权过没有：授权成功、密钥用不了、换账号和退出时跟着变
    public private(set) var authorized: Bool

    @ObservationIgnored private let site: SiteClient
    @ObservationIgnored private let sessionStore: SessionStore
    /// 第一次用到时才从钥匙串读出来；值为 nil 表示这个账号还没授权
    @ObservationIgnored private var keys: [Int: String?] = [:]

    init(site: SiteClient, sessionStore: SessionStore) {
        self.site = site
        self.sessionStore = sessionStore
        authorized = Self.hasKey(sessionStore.identity)
        sessionStore.followIdentity { [weak self] who in self?.authorized = Self.hasKey(who) }
    }

    /// 用户在原生对话框里确认后调，照两站网页的做法：向 NodeSeek 要一份给 NodeImage 的授权，交给 NodeImage 核对，核对过 NodeImage 就登录了，
    /// 再取这个账号的密钥存下。没成时抛出的错能直接给用户看
    public func authorize() async throws {
        try await failing("授权") {
            let owner = sessionStore.identity
            let uid = try sessionStore.requireUser("登录后才能上传图片").uid
            let grant = try await SiteWork.run(.interactive("图床授权")) {
                try await site.read(NodeSeek.imageGrantUrl) { try NodeSeek.parseImageGrant($0) }
            }
            try await signIn(grant)
            guard let key = try await fetchKey() else { throw DataError.image(keyMissing) }
            keys[uid] = key
            imageKeys.put(Self.entry(uid), key)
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

    /// 把授权交给 NodeImage 核对，登录的 Cookie 存进当前账号那套网页数据；不让登录时抛出带它原话的错
    private func signIn(_ grant: ImageGrant) async throws {
        var request = URLRequest(url: URL(string: NodeSeek.imageVerifyUrl)!)
        request.httpMethod = "POST"
        request.httpBody = Data(NodeSeek.imageVerifyBody(grant).utf8)
        request.setValue(NodeSeek.jsonType, forHTTPHeaderField: "Content-Type")
        request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        let reply = try await site.outside(request, sendsCookies: true)
        if let problem = NodeSeek.imageVerifyProblem(status: reply.code, text: reply.text) { throw DataError.image(problem) }
    }

    /// NodeImage 登录着时这个账号的密钥，没登录时为 nil
    private func fetchKey() async throws -> String? {
        var request = URLRequest(url: URL(string: NodeSeek.imageKeyUrl)!)
        request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        return NodeSeek.parseImageKey(try await site.outside(request, sendsCookies: true).text)
    }

    /// 带上当前账号的密钥发给图床，读回答：做成了返回结果；没有能用的密钥或被图床说登录失效时记成没授权，被拒时把图床的原因交给用户
    private func call<T>(_ request: URLRequest, parse: (Int, String) throws -> ImageHostReply<T>) async throws -> T {
        guard let key = currentKey() else { throw unauthorized() }
        var request = request
        request.setValue(key, forHTTPHeaderField: NodeSeek.imageKeyHeader)
        request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        let reply = try await site.outside(request, sendsCookies: true)
        switch try parse(reply.code, reply.text) {
        case .done(let value): return value
        case .loginExpired: throw unauthorized()
        case .refused(let reason): throw DataError.image(reason)
        }
    }

    private func currentKey() -> String? {
        guard let uid = sessionStore.identity.uid else { return nil }
        if let known = keys[uid] { return known }
        let stored = imageKeys.get(Self.entry(uid))
        keys[uid] = stored
        return stored
    }

    /// 当前账号没有能用的密钥（没存、读不出或被图床拒绝）：清掉它、记成没授权，下次上传或管理前重新授权
    private func unauthorized() -> DataError {
        if let uid = sessionStore.identity.uid {
            keys[uid] = .some(nil)
            imageKeys.remove(Self.entry(uid))
        }
        authorized = false
        return .imageLoginRequired
    }

    private static func entry(_ uid: Int) -> String { keyEntryPrefix + String(uid) }

    /// 这个身份存没存密钥，只看有没有、不读出来
    private static func hasKey(_ who: Identity) -> Bool {
        who.uid.map { imageKeys.contains(entry($0)) } ?? false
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
