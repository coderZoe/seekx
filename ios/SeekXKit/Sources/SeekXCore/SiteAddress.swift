/// 要读的站点地址，由地址自己说明是网页还是接口、读的时候要不要带网页那样的请求签名
public enum SiteAddress: Hashable, Sendable {
    /// 站点的网页，内容是 HTML
    case page(String)
    /// 站点的接口，内容是 JSON
    case api(String, signed: Bool = false)

    public var url: String {
        switch self {
        case .page(let url), .api(let url, _): url
        }
    }

    public var signed: Bool {
        if case .api(_, let signed) = self { return signed }
        return false
    }

    /// 打开的是站点的网页
    public var isPage: Bool {
        if case .page = self { return true }
        return false
    }
}

/// 正文里的一个链接指向哪里：站内的帖子（可能带楼层）、和某人的私信、用户主页、开奖，或者站外
public enum SiteLink: Hashable, Sendable {
    case post(postId: Int, floor: Int?)
    case chat(uid: Int)
    case member(uid: Int)
    case lottery(LotteryDraw)
    case outside(String)
}

/// 认站内地址：带不带 www、http 还是 https、相对地址都算站内，各种地址的路径由它的主人认
enum SiteLinks {
    private static let origin = UTF16Regex("^https?://(?:www\\.)?nodeseek\\.com(?=[/?#]|$)", ignoreCase: true)

    /// 站内地址的路径，以 / 开头，带着问号和 # 后面的部分；站外地址为 nil
    static func path(_ url: String) -> String? {
        if url.hasPrefix("/") && !url.hasPrefix("//") { return url }
        guard let origin = origin.firstMatch(in: url) else { return nil }
        let rest = origin.textAfter
        return rest.hasPrefix("/") ? rest : "/" + rest
    }

    static func of(_ url: String) -> SiteLink {
        if let post = Posts.link(url) { return .post(postId: post.postId, floor: post.floor) }
        if let uid = Inbox.chatLink(url) { return .chat(uid: uid) }
        if let uid = Members.spaceLink(url) { return .member(uid: uid) }
        if let draw = Lottery.parse(url) { return .lottery(draw) }
        return .outside(url)
    }
}

func sitePage(_ path: String) -> SiteAddress { .page(NodeSeek.baseUrl + path) }

func siteApi(_ path: String, signed: Bool = false) -> SiteAddress { .api(NodeSeek.baseUrl + path, signed: signed) }

/// 网页的设置页，页面里带着分区和登录信息：自定义首页版块、绑定的邮箱、发验证码前的人机验证都在这一页
let siteSettingPage = sitePage("/setting")

/// 正文里提及一个人的链接，后面接网址编码的名字
let mentionPath = "/member?t="
