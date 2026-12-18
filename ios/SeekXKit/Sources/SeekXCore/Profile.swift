import Foundation

/// 站点令牌：设备令牌（登录时带上，站点靠它认出是同一台设备）和 CSRF 令牌（买邀请码时带上），还没有的为 nil
public struct SiteTokens: Hashable, Sendable, Codable {
    public var security: String?
    public var csrf: String?

    public init(security: String? = nil, csrf: String? = nil) {
        self.security = security
        self.csrf = csrf
    }
}

/// 存在本机账号记录里的格式：每个字段在文件里的名字写死；后来加的字段读不到时用默认值
extension SiteTokens {
    private enum CodingKeys: String, CodingKey {
        case security = "security", csrf = "csrf"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        security = try c.decodeIfPresent(String.self, forKey: .security)
        csrf = try c.decodeIfPresent(String.self, forKey: .csrf)
    }
}

/// 写请求和站点令牌的关系，照网页
public enum TokenUse: Hashable, Sendable {
    case none
    /// 带上 CSRF 令牌：买邀请码
    case csrf
    /// 回复头里有新令牌就换上：改密码
    case renew
    /// 带上设备令牌，回复头里有新令牌就换上：登录（网页还带浏览器指纹 x-integrity-token，app 给不出，不带）
    case signIn
}

/// 站点网页存在本地的两种令牌，app 存在每个账号的记录里：登录、改密码的回复头里给新的，登录时带上设备令牌，买邀请码时带上 CSRF 令牌
enum Tokens {
    private static let securityHeader = "x-security-token"
    private static let csrfHeader = "x-csrf-token"
    /// 没有 CSRF 令牌时网页带的值
    private static let missing = "null"
    /// 网页把两种令牌原样存在本地存储的这两个名字下，每次用时才读（2026-12-18 读站点 tokens 模块核对）
    private static let securityKey = "security_token"
    private static let csrfKey = "csrf_token"

    /// 读出网页本地存储里的两种令牌，结果是 {security, csrf}，没有的为 null
    static let readScript = "({security: localStorage.getItem('\(securityKey)'), csrf: localStorage.getItem('\(csrfKey)')})"

    /// 网页开始加载时执行：是站点的网页时，本地存储里还没有的那种放进 tokens 里的，网页自己存过的不动；tokens 两种都没有时为 nil
    static func seedScript(_ tokens: SiteTokens) -> String? {
        let items = [(securityKey, tokens.security), (csrfKey, tokens.csrf)].compactMap { key, value in
            value.flatMap { value in (try? JSONEncoder().encode(value)).map { (key, String(decoding: $0, as: UTF8.self)) } }
        }
        guard !items.isEmpty else { return nil }
        let puts = items.map { key, literal in "if (localStorage.getItem('\(key)') === null) localStorage.setItem('\(key)', \(literal));" }.joined()
        return "if (location.origin === '\(NodeSeek.baseUrl)') { \(puts) }"
    }

    /// `readScript` 读出的结果（JSON），读不成时当作网页里没有令牌
    static func parse(_ json: String) -> SiteTokens {
        guard let read = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { return SiteTokens() }
        return SiteTokens(security: (read["security"] as? String)?.nonEmpty, csrf: (read["csrf"] as? String)?.nonEmpty)
    }

    static func headers(_ use: TokenUse, _ tokens: SiteTokens) -> [String: String] {
        switch use {
        case .csrf: [csrfHeader: tokens.csrf ?? missing]
        case .signIn: tokens.security.map { [securityHeader: $0] } ?? [:]
        case .none, .renew: [:]
        }
    }

    /// 收到回复之后的令牌：回复头里给了新的就换上，没给的照旧；不用换令牌的请求，或者回复里一个也没给时为 nil
    static func renewed(_ use: TokenUse, _ tokens: SiteTokens, header: (String) -> String?) -> SiteTokens? {
        guard use == .renew || use == .signIn else { return nil }
        let security = header(securityHeader)?.nonEmpty
        let csrf = header(csrfHeader)?.nonEmpty
        guard security != nil || csrf != nil else { return nil }
        return SiteTokens(security: security ?? tokens.security, csrf: csrf ?? tokens.csrf)
    }
}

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

/// 换头像，和网页设置页的头像上传一致：裁成 100×100 的 PNG 按表单上传，检查和提示照搬网页
enum Avatars {
    /// 网页裁出来的头像边长
    static let size = 100

    private static let maxSourceKB = 10240
    private static let uploadPath = "/api/avatar/upload"
    private static let tooSoon = 429
    private static let uploadedStatuses: Set<Int> = [200, 201]

    /// 传好后网页头像组件里的原话
    static let uploadedText = "上传成功"

    /// 选的文件能不能用：type 是文件的类型，bytes 是文件大小
    static func fileProblem(type: String?, bytes: Int) -> String? {
        guard let type, type.contains("image") else { return "仅限图片格式" }
        if Double(bytes) / 1024 > Double(maxSourceKB) { return "单文件大小不能超过 \(maxSourceKB)kb" }
        return nil
    }

    /// 原图够不够大，width、height 是原图的像素
    static func sizeProblem(width: Int, height: Int) -> String? {
        width < size || height < size ? "图片最低像素为（宽*高）：\(size)*\(size)" : nil
    }

    /// 网页的表单：两个固定字段，再是裁好的 PNG，字段名 img
    static func request(png: Data) -> SiteRequest {
        SiteRequest(
            path: uploadPath,
            body: nil,
            headers: [Requests.challengeHeader: Requests.challengeToken],
            form: SiteForm(
                fields: [SiteForm.Field(name: "token", value: "123456798"), SiteForm.Field(name: "name", value: "avatar")],
                file: SiteFile(field: "img", name: "img.png", type: "image/png", bytes: png)
            )
        )
    }

    /// 上传完按状态码判断，网页不看回复内容。没成功时抛出带网页原话的 [SiteRefusal]
    static func checkUploaded(status: Int) throws {
        if uploadedStatuses.contains(status) { return }
        throw SiteRefusal(status == tooSoon ? "上传时间最短间隔为一分钟" : "图片上传失败")
    }
}

/// 网页设置页"联系方式"里的 Telegram：绑定以后有未读消息时站点的 Telegram 机器人会提醒；地址、提示和取授权的做法都照网页
enum TelegramLink {
    static let botIdUrl = siteApi("/api/telegram/botid")
    static let accountUrl = siteApi("/api/account/telegram")
    private static let bindPath = "/api/account/bind-telegram"
    private static let unbindPath = "/api/account/unbind-telegram"
    /// 网页绑定时加载的 Telegram 登录组件
    private static let widgetUrl = "https://telegram.org/js/telegram-widget.js?21"
    /// 网页要的权限：让机器人能给用户发消息
    private static let requestAccess = "write"

    static let bindFailed = "绑定失败"
    static let bound = "绑定成功"
    static let unbound = "解绑成功"
    private static let unbindFailed = "解绑失败"
    private static let accountFailed = "获取绑定的telegram信息失败"

    /// 设置页内嵌的登录信息里绑没绑 Telegram，和网页一样看 telegram_id 有没有值
    static func isBound(_ config: JSONObject) -> Bool { config.object("user")?.truthy("telegram_id") ?? false }

    /// 机器人的编号，原样交给登录组件
    static func botId(_ text: String) throws -> String {
        guard let id = try Responses.accepted(text, refused: bindFailed).text("botId"), !id.isBlank else { throw SiteRefusal(bindFailed) }
        return id
    }

    /// 绑定的 Telegram 账号的名字：名和姓连起来，没有姓时只有名
    static func name(_ text: String) throws -> String {
        guard let detail = try Responses.accepted(text, refused: accountFailed).object("telegramDetail") else { throw UnreadableReply() }
        return [detail.string("first_name"), detail.string("last_name")].compactMap { $0 }.joined(separator: " ").trimmed
    }

    /// 登录组件给的授权数据原样交给站点，authData 是组件回调里那个对象的 JSON
    static func bindRequest(_ authData: String) -> SiteRequest { SiteRequest(path: bindPath, body: authData) }

    static func checkBound(_ text: String) throws {
        try Responses.accepted(text, refused: bindFailed)
    }

    static func unbindRequest() -> SiteRequest { SiteRequest(path: unbindPath, body: nil) }

    static func checkUnbound(_ text: String) throws {
        try Responses.accepted(text, refused: unbindFailed)
    }

    /// 在站点网页里跑：照网页加载 Telegram 登录组件，用机器人 botId 弹出 Telegram 的授权页，
    /// 拿到授权数据时调 bridge.done(授权数据的 JSON)，没拿到（用户没同意、关掉了、组件没加载出来）时调 bridge.failed()
    static func authScript(bridge: String, botId: String) -> String {
        """
        (() => {
            const fail = () => \(bridge).failed();
            const script = document.createElement('script');
            script.src = '\(widgetUrl)';
            script.onerror = fail;
            script.onload = () => {
                try {
                    Telegram.Login.auth({ bot_id: \(JSONWriter.string(botId)), request_access: '\(requestAccess)' }, (data) => data ? \(bridge).done(JSON.stringify(data)) : fail());
                } catch (e) {
                    fail();
                }
            };
            document.body.append(script);
        })();
        """
    }
}

/// 屏蔽名单，和网页设置里的"屏蔽用户"一致：整份取，按名字添加，按 uid 删除
enum Blocks {
    static let listUrl = siteApi("/api/block-list/list")

    static func list(_ text: String) throws -> [SiteUser] {
        try Responses.accepted(text).objects("data").compactMap { item in
            item.int("block_member_id").map { SiteUser(uid: $0, name: item.string("block_member_name")) }
        }
    }

    static func addRequest(_ name: String) -> SiteRequest {
        SiteRequest(path: "/api/block-list/add", body: Requests.json(["block_member_name": name]))
    }

    static func removeRequest(_ uid: Int) -> SiteRequest {
        SiteRequest(path: "/api/block-list/del", body: Requests.json(["block_member_id": uid]))
    }
}

/// 自定义首页版块，和网页设置页的"自定义首页版块"一致，一次改一个分区，提示用网页的原话
enum HomeSections {
    private static let path = "/api/homepage"
    private static let loadFailed = "获取服务器端配置失败"
    private static let saveFailed = "更新服务器端配置失败"

    static let url = siteApi(path)

    /// 能选的分区和现在显不显示：回复里是我选过的分区（站点给的是 1 和 0），没选过的用分区的默认
    static func sections(_ text: String, categories: [Category]) throws -> [HomeSection] {
        let choices = try Responses.accepted(text, refused: loadFailed).objects("data").reduce(into: [String: Bool]()) { choices, item in
            if let category = item.string("category") { choices[category] = item.truthy("showInIndex") }
        }
        return categories.filter(\.customizable).map { HomeSection(category: $0, shown: choices[$0.key] ?? $0.inHome) }
    }

    static func request(category: String, shown: Bool) -> SiteRequest {
        let choice: KeyValuePairs<String, Any?> = ["category": category, "showInIndex": shown]
        return SiteRequest(path: path, body: Requests.json(["data": [choice]]))
    }

    static func checkSaved(_ text: String) throws {
        try Responses.accepted(text, refused: saveFailed)
    }
}
