import Foundation

/// 我的资料里能改的三项，和网页设置页"个人信息"的三个框一致：一句话介绍、签名（Markdown 原文）、个人说明（Markdown）
public struct Introduction: Hashable, Sendable {
    public var bio: String
    public var signature: String
    public var readme: String

    public init(bio: String, signature: String, readme: String) {
        self.bio = bio
        self.signature = signature
        self.readme = readme
    }
}

/// 网页设置页的"个人信息"：取和存 Bio、签名、Readme，存时三项一起交，交之前照网页检查签名，提示都是网页的原话
enum Introductions {
    private static let savePath = "/api/account/introduction"
    private static let loadFailed = "获取readme失败"
    private static let saveFailed = "更新失败"
    static let saved = "更新成功"

    private static let noQuote = "签名不允许使用引用"
    private static let noImage = "签名不允许使用图片"
    private static let onlyBasicUnicode = "签名只支持Unicode 1.1，不支持扩展emoji："

    /// 网页的取法多要了手机号，app 用不到，不要
    static func url(_ uid: Int) -> SiteAddress { siteApi("/api/account/getInfo/\(uid)?readme=1&signature=1") }

    static func parse(_ text: String) throws -> Introduction {
        guard let detail = try Responses.accepted(text, refused: loadFailed).object("detail") else { throw UnreadableReply() }
        return Introduction(bio: detail.string("bio") ?? "", signature: detail.string("signature_markdown") ?? "", readme: detail.string("readme") ?? "")
    }

    static func request(_ introduction: Introduction) -> SiteRequest {
        SiteRequest(path: savePath, body: Requests.json(["bio": introduction.bio, "signature": introduction.signature, "readme": introduction.readme]))
    }

    static func checkSaved(_ text: String) throws {
        try Responses.accepted(text, refused: saveFailed)
    }

    /// 照网页交之前检查签名：转成网页后有引用、图片，或者有基本平面以外的字（扩展的表情这些）时不行，提示后面列出这些字；没问题时为 nil
    static func signatureProblem(_ signature: String) -> String? {
        let html = Markdown.html(signature)
        if html.contains("<blockquote>") { return noQuote }
        if html.contains("<img") { return noImage }
        let extended = signature.unicodeScalars.filter { $0.value > 0xFFFF }
        return extended.isEmpty ? nil : onlyBasicUnicode + String(String.UnicodeScalarView(extended))
    }
}
