import Foundation

/// 图床接受的图片格式，按文件开头的几个字节识别
public enum ImageType: Hashable, Sendable {
    case jpeg, png, gif, bmp, webp

    public var fileExtension: String {
        switch self {
        case .jpeg: "jpg"
        case .png: "png"
        case .gif: "gif"
        case .bmp: "bmp"
        case .webp: "webp"
        }
    }

    public var mime: String { "image/\(self == .jpeg ? "jpeg" : fileExtension)" }
}

/// 图床对一次请求的回答：做成了（带结果）、登录失效要重新授权、被拒（带图床给的原因）
public enum ImageHostReply<Value: Sendable>: Sendable {
    case done(Value)
    case loginExpired
    case refused(String)
}

/// 图床上我传过的一张图：图床给的编号、文件名、大小（字节，图床没给时为 nil），url 是原图地址
public struct HostedImage: Hashable, Sendable {
    public let id: String
    public let filename: String
    public let size: Int?
    public let url: String

    private static let thumbName = UTF16Regex("/([^/]+)\\.\\w+$")

    /// 缩略图的地址，照图片上传助手：原图地址的 /i/ 换成 /thumb/，文件名去掉扩展名接上 _thumb_medium.webp
    public var thumbnail: String {
        let thumbPath = url.range(of: "/i/").map { url.replacingCharacters(in: $0, with: "/thumb/") } ?? url
        return Self.thumbName.replacing(in: thumbPath) { "/\($0.group(1) ?? "")_thumb_medium.webp" }
    }
}

/// NodeSeek 给 NodeImage 的一份授权：data、wtf、sign 三项，原样（站点写的 JSON 原文）交给 NodeImage
public struct ImageGrant: Hashable, Sendable {
    let data: String
    let wtf: String
    let sign: String
}

/// NodeImage 图床，用 NodeSeek 账号授权登录，凭登录状态取的密钥上传；接口和做法参考 NodeImage 图片上传助手（MIT）
enum NodeImage {
    /// 向 NodeSeek 要一份给 NodeImage 的授权，NodeSeek 的授权页点 Connect 时就是这样要的（2026-11-26 读两站脚本）
    static let grantUrl = siteApi("/api/cAuth?target=NodeImage")
    private static let grantRefused = "连接失败"

    static let apiHost = "api.nodeimage.com"
    static let cdnHost = "cdn.nodeimage.com"

    /// 把授权交给 NodeImage 核对，核对过就登录了，NodeImage 首页收到授权后就是这样交的
    static let verifyUrl = "https://\(apiHost)/api/auth/verify"
    private static let verifyRefused = "认证失败"

    static let apiKeyUrl = "https://\(apiHost)/api/user/api-key"
    static let uploadUrl = "https://\(apiHost)/api/upload"
    /// 我传过的全部图片，一次给全
    static let listUrl = "https://\(apiHost)/api/v1/list"
    static let keyHeader = "X-API-Key"
    private static let fileField = "image"

    /// 超过这个大小的图片先压缩再上传，和插件一致
    static let maxBytes = 30 * 1024 * 1024

    private static let loginExpired = UTF16Regex("unauthorized|invalid api key|未授权|无效的api密钥", ignoreCase: true)
    /// 密钥不对时图床回答的状态码
    private static let loginExpiredStatuses: Set<Int> = [401, 403]

    /// 已登录时返回密钥
    static func parseKey(_ text: String) -> String? { JSONObject(text: text)?.string("api_key")?.nonEmpty }

    /// NodeSeek 给的授权，不给时抛出带它原话的 `SiteRefusal`
    static func parseGrant(_ text: String) throws -> ImageGrant {
        try Responses.accepted(text, refused: grantRefused)
        let raw = RawJSON.topLevelValues(text)
        guard let data = raw["data"], let wtf = raw["wtf"], let sign = raw["sign"] else { throw UnreadableReply() }
        return ImageGrant(data: data, wtf: wtf, sign: sign)
    }

    static func verifyBody(_ grant: ImageGrant) -> String {
        "{\"data\":\(grant.data),\"wtf\":\(grant.wtf),\"sign\":\(grant.sign)}"
    }

    /// NodeImage 核对授权的回答：照它的网页，状态码是 2xx 就是登录了，返回 nil；否则是它给的原因，没给时是网页的说法
    static func verifyProblem(status: Int, text: String) -> String? {
        (200...299).contains(status) ? nil : JSONObject(text: text)?.string("error") ?? verifyRefused
    }

    /// 删除一张图片的地址
    static func deleteUrl(_ id: String) -> String { "https://\(apiHost)/api/v1/delete/\(MarkdownUrl.encodeComponent(id))" }

    /// 上传的回答，做成了是插入正文的 Markdown；status 是回复的状态码
    static func parseUpload(status: Int, text: String) throws -> ImageHostReply<String> {
        try reply(status, text, refused: "上传失败") { $0.object("links")?.string("markdown") }
    }

    /// 我传过的图片，按图床给的顺序；没有原图地址的跳过
    static func parseList(status: Int, text: String) throws -> ImageHostReply<[HostedImage]> {
        try reply(status, text, refused: "获取图片列表失败") { json in
            guard json.array("images") != nil else { return nil }
            return json.objects("images").compactMap { item in
                guard let id = item.text("image_id"), let url = item.object("links")?.string("direct") else { return nil }
                return HostedImage(id: id, filename: item.string("filename") ?? "", size: item.int("size"), url: url)
            }.uniqued(by: \.id)
        }
    }

    static func parseDelete(status: Int, text: String) throws -> ImageHostReply<Void> {
        try reply(status, text, refused: "删除失败") { _ in () }
    }

    /// 图床的回答：状态码或原因说明密钥不对时是登录失效，success 为真且 value 读得出结果时是做成了，否则是被拒，原因用图床的原话，没说时用 refused
    private static func reply<Value>(_ status: Int, _ text: String, refused: String, _ value: (JSONObject) -> Value?) throws -> ImageHostReply<Value> {
        if loginExpiredStatuses.contains(status) { return .loginExpired }
        guard let json = JSONObject(text: text) else { throw UnreadableReply() }
        if json.bool("success") == true, let found = value(json) { return .done(found) }
        let reason = json.string("error") ?? refused
        return loginExpired.contains(in: reason) ? .loginExpired : .refused(reason)
    }

    /// 按开头的字节识别图片格式，认不出时为 nil
    static func imageType(_ head: Data) -> ImageType? {
        let bytes = [UInt8](head.prefix(12))
        func starts(_ prefix: [UInt8]) -> Bool { bytes.starts(with: prefix) }
        if starts([0xFF, 0xD8, 0xFF]) { return .jpeg }
        if starts([0x89, 0x50, 0x4E, 0x47]) { return .png }
        if starts([0x47, 0x49, 0x46, 0x38]) { return .gif }
        if starts([0x42, 0x4D]) { return .bmp }
        if bytes.count >= 12 && bytes[0..<4].elementsEqual("RIFF".utf8) && bytes[8..<12].elementsEqual("WEBP".utf8) { return .webp }
        return nil
    }

    /// 上传的图片插入正文的写法：单独占一行，和插件一致
    static func imageSnippet(_ markdown: String) -> String { "\n\(markdown)\n" }

    /// 上传一张图片的表单：只有图片这一个文件，文件名照扩展名起
    static func uploadForm(_ bytes: Data, _ type: ImageType) -> SiteForm {
        SiteForm(fields: [], file: SiteFile(field: fileField, name: "image.\(type.fileExtension)", type: type.mime, bytes: bytes))
    }
}

/// 读出 JSON 对象最外层每个键对应的值的原文，原样转交时用（键的顺序、数字的写法都不变）
enum RawJSON {
    static func topLevelValues(_ text: String) -> [String: String] {
        let bytes = Array(text.utf8)
        var index = 0
        var result: [String: String] = [:]

        func skipSpace() {
            while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        }

        /// 跳过一个字符串，index 停在结束的引号后面
        func skipString() -> Bool {
            guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { return false }
            index += 1
            while index < bytes.count {
                switch bytes[index] {
                case UInt8(ascii: "\\"): index += 2
                case UInt8(ascii: "\""):
                    index += 1
                    return true
                default: index += 1
                }
            }
            return false
        }

        /// 跳过一个值，套着的对象和数组整个跳过
        func skipValue() -> Bool {
            skipSpace()
            guard index < bytes.count else { return false }
            if bytes[index] == UInt8(ascii: "\"") { return skipString() }
            if bytes[index] == UInt8(ascii: "{") || bytes[index] == UInt8(ascii: "[") {
                var depth = 0
                while index < bytes.count {
                    switch bytes[index] {
                    case UInt8(ascii: "\""):
                        if !skipString() { return false }
                        continue
                    case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1
                    case UInt8(ascii: "}"), UInt8(ascii: "]"):
                        depth -= 1
                        if depth == 0 {
                            index += 1
                            return true
                        }
                    default: break
                    }
                    index += 1
                }
                return false
            }
            while index < bytes.count, ![UInt8(ascii: ","), UInt8(ascii: "}"), UInt8(ascii: "]")].contains(bytes[index]) { index += 1 }
            return true
        }

        skipSpace()
        guard index < bytes.count, bytes[index] == UInt8(ascii: "{") else { return [:] }
        index += 1
        while true {
            skipSpace()
            let keyStart = index
            guard skipString() else { return result }
            let keyText = String(decoding: bytes[keyStart..<index], as: UTF8.self)
            guard let key = (try? JSONSerialization.jsonObject(with: Data(keyText.utf8), options: .fragmentsAllowed)) as? String else { return result }
            skipSpace()
            guard index < bytes.count, bytes[index] == UInt8(ascii: ":") else { return result }
            index += 1
            skipSpace()
            let valueStart = index
            guard skipValue() else { return result }
            result[key] = String(decoding: bytes[valueStart..<index], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            skipSpace()
            guard index < bytes.count, bytes[index] == UInt8(ascii: ",") else { return result }
            index += 1
        }
    }
}
