internal import SwiftSoup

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
