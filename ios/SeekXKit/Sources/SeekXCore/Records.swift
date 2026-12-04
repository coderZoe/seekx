import Foundation

/// 管理记录关联的帖子：floor 为 0 时是主帖，否则是那一层的评论
public struct RulingFloor: Hashable, Sendable {
    public let postId: Int
    public let floor: Int
}

/// 管理记录的一条，照网页管理记录页的一行：target 是被管的人，floor 是关联的帖子或评论（只管人时为 nil），actions 是"动作"那几行，admin 是管理员
public struct Ruling: Hashable, Sendable {
    public let id: Int
    public let target: SiteUser
    public let floor: RulingFloor?
    public let actions: [String]
    public let admin: SiteUser
    public let time: Date?
}

/// 网页的管理记录页（/ruling）：从新到旧一页页取，"动作"照网页的 formatAction 拼
enum Rulings {
    /// 每页的条数
    private static let perPage = 20
    /// 网页最多翻到第 100 页
    private static let maxPages = 100
    /// 没有关联帖子时 post_id 是这个数
    private static let noPost = -1

    static func url(_ page: Int) -> SiteAddress { siteApi("/api/admin/ruling/page-\(page)") }

    /// 第 page 页，取不到时的原因用站点的原话，站点没说时照网页写"获取失败"；版块名从 categories 里找
    static func page(_ text: String, page: Int, categories: [Category]) throws -> ItemsPage<Ruling, Int> {
        let json = try Responses.accepted(text, refused: "获取失败")
        let records = json.objects("data").compactMap { ruling($0, categories) }
        let total = json.int("total") ?? 0
        return numberedPage(records, page: page, pages: min(maxPages, (total + perPage - 1) / perPage))
    }

    private static func ruling(_ item: JSONObject, _ categories: [Category]) -> Ruling? {
        guard let id = item.int("id") else { return nil }
        let request = item.string("request").flatMap { JSONObject(text: $0) } ?? JSONObject([:])
        return Ruling(
            id: id,
            target: SiteUser(uid: item.int("target_member_id"), name: item.string("target_member_name")),
            floor: item.int("post_id").flatMap { $0 == noPost ? nil : RulingFloor(postId: $0, floor: item.int("floor_index") ?? 0) },
            actions: actions(request, categories),
            admin: SiteUser(uid: item.int("admin_member_id"), name: item.string("admin_member_name")),
            time: item.date("created_at")
        )
    }

    /// 管理员这次做了什么，一件一行，先后和字照网页
    private static func actions(_ request: JSONObject, _ categories: [Category]) -> [String] {
        var actions: [String] = []
        if let coin = request.object("coin") {
            actions.append("因“\(jsText(coin.values["reason"]))”被\(signed(coin.values["coin_diff"]))鸡腿")
        }
        if let stardust = request.object("stardust") {
            actions.append("\(signed(stardust.values["stardust_diff"]))星辰币")
        }
        if let summary = request.object("postSummary") {
            if summary.truthy("title") { actions.append("标题被改为\(jsText(summary.values["title"]))") }
            if summary.truthy("category") {
                let key = jsText(summary.values["category"])
                actions.append("移动到 \(categories.first { $0.key == key }?.name ?? key) 版块")
            }
            if summary.values.keys.contains("rank") { actions.append("阅读权限被改为\(jsText(summary.values["rank"]))") }
            if summary.values.keys.contains("locked") { actions.append(summary.truthy("locked") ? "锁定修改" : "解锁修改") }
            if summary.values.keys.contains("award") { actions.append(summary.truthy("award") ? "设为推荐阅读" : "取消设为推荐阅读") }
        }
        if let hide = request.object("hideComment") {
            let wholeUser = request.object("target")?.truthy("uid") == true
            let scope = wholeUser ? "全部" : ""
            let prefix = wholeUser ? "用户被" : ""
            actions.append(prefix + (hide.truthy("status") ? "隐藏\(scope)内容" : "取消隐藏\(scope)内容"))
        }
        if let pin = request.object("pinComment") {
            actions.append(pin.truthy("status") ? "置顶评论" : "取消置顶评论")
        }
        if let suspend = request.object("suspend") {
            actions.append("用户被" + (suspend.truthy("status") ? "禁言\(jsText(suspend.values["value"]))天" : "取消禁言"))
        }
        return actions
    }

    /// 值拼进网页的字里时的样子：字符串是它本身，数和真假照写，null 写 null，没有写 undefined
    private static func jsText(_ value: Any?) -> String {
        switch value {
        case nil: return "undefined"
        case is NSNull: return "null"
        default:
            if let text = JSONValue.text(value) { return text }
            guard let data = try? JSONSerialization.data(withJSONObject: value!) else { return "undefined" }
            return String(decoding: data, as: UTF8.self)
        }
    }

    /// 网页在不小于 0 的数前面补"+"，负数自带减号
    private static func signed(_ value: Any?) -> String {
        let negative = JSONValue.text(value).flatMap { Double($0) }.map { $0 < 0 } ?? false
        return (negative ? "" : "+") + jsText(value)
    }
}

/// 鸡腿流水的一条：变动、变动后的余额、站点写的原因（原样显示）、时间
public struct CoinRecord: Hashable, Sendable {
    public let change: Int
    public let balance: Int
    public let reason: String
    public let time: Date?
}

/// 星辰流水的类型，名字和网页一致；rawValue 是站点给的类型
public enum StardustKind: String, Hashable, Sendable {
    case system, admin, transfer, upvote, buyCode

    public var label: String {
        switch self {
        case .system: "系统"
        case .admin: "管理"
        case .transfer: "转账"
        case .upvote: "点赞"
        case .buyCode: "购买邀请码"
        }
    }
}

/// 星辰流水的一条：peer 是对方的 uid，kind 为 nil 时是网页也不认识的类型，typeName 是显示的类型名，change 为负是转出
public struct StardustRecord: Hashable, Sendable {
    public let id: Int
    public let peer: Int?
    public let kind: StardustKind?
    public let typeName: String
    public let change: Int
    public let balance: Int
    public let time: Date?
}

/// 鸡腿流水和星辰流水，和网页的账簿页、星辰记录页一致
enum Ledgers {
    /// 鸡腿流水每页的条数
    private static let coinsPerPage = 20
    /// 网页的账簿页最多翻到第 100 页
    private static let maxCoinPages = 100
    /// 网页的星辰记录页每次取 10 条
    private static let stardustPerPage = 10

    static func coinsUrl(_ page: Int) -> SiteAddress { siteApi("/api/account/credit/page-\(page)") }

    /// 第 page 页，每行是 [变动, 余额, 原因, …, 时间]，时间总在最后，和网页取法一致
    static func coins(_ text: String, page: Int) throws -> ItemsPage<CoinRecord, Int> {
        let json = try Responses.accepted(text)
        let records = (json.array("data") ?? []).compactMap { $0 as? [Any] }.compactMap { row -> CoinRecord? in
            guard let change = JSONValue.int(row[safe: 0]), let balance = JSONValue.int(row[safe: 1]) else { return nil }
            return CoinRecord(change: change, balance: balance, reason: row[safe: 2] as? String ?? "", time: (row.last as? String).flatMap(parseSiteDate))
        }
        let total = json.int("total") ?? 0
        return numberedPage(records, page: page, pages: min(maxCoinPages, (total + coinsPerPage - 1) / coinsPerPage))
    }

    /// uid 的星辰流水，before 是上一页给的游标，第一页为 nil
    static func stardustUrl(_ uid: Int, before: Int?) -> SiteAddress {
        siteApi("/api/stardust/list?count=\(stardustPerPage)&member_id=\(uid)" + (before.map { "&before_id=\($0)" } ?? ""))
    }

    /// 下一页要带的游标是这一页的 cursor
    static func stardust(_ text: String) throws -> ItemsPage<StardustRecord, Int> {
        let json = try Responses.accepted(text)
        let records = json.objects("records").compactMap { item -> StardustRecord? in
            guard let id = item.int("id"), let change = item.int("diff") else { return nil }
            let type = item.string("type") ?? ""
            let kind = StardustKind(rawValue: type)
            return StardustRecord(
                id: id,
                peer: item.int("peer_id").flatMap { $0 > 0 ? $0 : nil },
                kind: kind,
                typeName: kind?.label ?? type,
                change: change,
                balance: item.int("result") ?? 0,
                time: item.date("created_at")
            )
        }
        return ItemsPage(items: records, next: json.bool("exist_more") == true ? json.int("cursor") : nil)
    }
}

/// 星辰转账，和网页一致：先向站点确认收款人，用户确认后再转出，两个接口都带请求签名；给一个人转账照个人主页的转账框，按收款码付款照付款页
enum Stardust {
    private static let preparePath = "/api/stardust/payment-prepare"
    private static let sendPath = "/api/stardust/send"
    /// 网页转账表单里 Ref ID 的默认值
    private static let refId = 100

    static func prepareRequest(_ uid: Int) -> SiteRequest {
        SiteRequest(path: preparePath, body: Requests.json(["receiver_id": uid, "origin": NodeSeek.baseUrl]), signed: true)
    }

    /// 确认收款人的回复里收款人的名字。站点拒绝或没给名字时抛出 [SiteRefusal]，说法照网页的转账框，不用站点的原话
    static func receiver(_ text: String) throws -> String {
        guard let json = JSONObject(text: text), json.bool("success") == true, let name = json.string("receiver_name")?.nonEmpty else {
            throw SiteRefusal("获取转账基本信息失败")
        }
        return name
    }

    /// 数额和网页一样以文字发出：网页的数额来自输入框
    static func sendRequest(_ uid: Int, amount: Int) -> SiteRequest {
        SiteRequest(path: sendPath, body: Requests.json(["member_id": uid, "diff": String(amount), "ref_id": refId]), signed: true)
    }

    /// 转出的回复，站点不接受时抛出 [SiteRefusal]，没给原因时照网页的转账框写"发送失败"
    static func checkSent(_ text: String) throws {
        try Responses.accepted(text, refused: "发送失败")
    }

    /// 付款页确认收款人的回复里收款人的名字，站点没给时为 nil。说法照付款页：站点没给原因时"获取支付基础信息失败"，站点不认这个来源时"调用支付的网站未被授权"
    static func paymentReceiver(_ text: String) throws -> String? {
        let json = try Responses.accepted(text, refused: "获取支付基础信息失败")
        guard json.bool("allowedOrigin") == true else { throw SiteRefusal("调用支付的网站未被授权") }
        return json.string("receiver_name")
    }

    /// 按收款码付款，内容和付款页一样：数额、编号是数字，带上是不是一次性
    static func payRequest(_ code: ReceiveCode) -> SiteRequest {
        SiteRequest(
            path: sendPath,
            body: Requests.json(["member_id": code.memberId, "diff": code.amount, "ref_id": code.refId, "onetime": code.onetime]),
            signed: true
        )
    }

    /// 付款的回复，站点不接受时抛出 [SiteRefusal]，没给原因时照付款页写"转账失败"
    static func checkPaid(_ text: String) throws {
        try Responses.accepted(text, refused: "转账失败")
    }
}

/// 合作商家：名字（网页写在链接的提示里）、商家在站点上的 uid，logo 是标志图片的地址
public struct Provider: Hashable, Sendable {
    public let name: String
    public let uid: Int
    public let logo: String?
}

/// 合作商家页：商家按网页的顺序，note 是下面写申请方式的那段
public struct ProvidersPage: Hashable, Sendable {
    public let providers: [Provider]
    public let note: [Inline]
}

/// 友站：名字、网址，avatar 是头像图片的地址
public struct FriendSite: Hashable, Sendable {
    public let name: String
    public let url: String
    public let avatar: String?

    /// 列表里写的网址：去掉开头的 http(s):// 和最后的斜杠
    public var address: String {
        var address = Substring(url)
        if address.hasPrefix("https://") { address = address.dropFirst(8) } else if address.hasPrefix("http://") { address = address.dropFirst(7) }
        while address.hasSuffix("/") { address = address.dropLast() }
        return String(address)
    }
}

/// 友站链接页：友站按网页的顺序，note 是下面写交换友链方式的那段
public struct FriendsPage: Hashable, Sendable {
    public let sites: [FriendSite]
    public let note: [Inline]
}

/// 网页的合作商家页（/providers）和友站链接页（/friends）
enum Partners {
    static let providersPage = sitePage("/providers")
    static let friendsPage = sitePage("/friends")

    /// 每格是一个指向商家主页的标志
    static func providers(_ html: String) throws -> ProvidersPage {
        let box = try container(html, ".nsk-providers")
        let providers = box.all(".provider a").compactMap { link in
            Members.spaceLink(link.attribute("href")).map { Provider(name: link.attribute("title"), uid: $0, logo: image(link)) }
        }
        return ProvidersPage(providers: providers, note: note(box))
    }

    /// 每格是指向友站的头像和名字
    static func friends(_ html: String) throws -> FriendsPage {
        let box = try container(html, ".nsk-friends")
        let sites = box.all(".friends-container a").map { link in
            FriendSite(name: link.first("p")?.plainText ?? link.attribute("title"), url: link.absoluteUrl("href"), avatar: image(link))
        }
        return FriendsPage(sites: sites, note: note(box))
    }

    /// 放内容的那一块，没有时是页面变了
    private static func container(_ html: String, _ selector: String) throws -> HtmlElement {
        guard let box = Html.parse(html)?.first(selector) else { throw UnreadableReply() }
        return box
    }

    private static func image(_ link: HtmlElement) -> String? { link.first("img")?.absoluteUrl("src").nonEmpty }

    /// 内容块下面的说明段落，带着里面的链接
    private static func note(_ box: HtmlElement) -> [Inline] {
        box.childElements.filter { $0.tagName() == "p" }.flatMap { ContentParser(postId: nil).parseBlocks($0) }.flatInlines()
    }
}

/// 站点对自己的介绍和官方的联系方式，照网页页脚的"站内导航""其他平台""联系我们"（2026-12-03 核对）
public enum SiteIntro {
    /// 站点的图标：透明底上的黑色圆脸，两边各两道灰弧
    public static let iconUrl = "https://\(NodeSeek.host)/static/image/favicon/android-chrome-192x192.png"

    /// 官网的地址和给人看的写法
    public static let website = "https://\(NodeSeek.host)"
    public static let websiteName = "nodeseek.com"

    /// "关于本站"跳到的帖子：站长写的介绍
    public static let aboutPost = 68
    /// "隐私协议"跳到的帖子：隐私协议和服务条款，里面有用户行为规范
    public static let termsPost = 1
    /// "商家申请规则"那篇帖子
    public static let providerRulesPost = 6797

    /// 电报频道和群组的用户名，地址是 t.me/用户名
    public static let telegramChannel = "nodeseekc"
    public static let telegramGroup = "nodeseekg"

    /// "联系我们"里的电报和邮箱，都是站长 Lloyd 本人的
    public static let contactTelegram = "nodeseek"
    public static let contactEmail = "Lloyd@nodeseek.com"

    /// 用户名在网页上的地址，和在电报 app 里打开它的链接
    public static func telegramUrl(_ name: String) -> String { "https://t.me/\(name)" }
    public static func telegramAppUrl(_ name: String) -> String { "tg://resolve?domain=\(name)" }
}
