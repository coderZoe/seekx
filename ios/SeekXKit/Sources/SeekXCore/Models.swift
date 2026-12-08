import Foundation

public enum Sort: Sendable, CaseIterable {
    case replyTime
    case postTime

    var param: String {
        switch self {
        case .replyTime: "replyTime"
        case .postTime: "postTime"
        }
    }
}

/// 站点的分区，照页面配置里的分区列表：adminOnly 是只有管理员能发帖；inHome 是配置里在不在首页"全部"里显示，
/// 能自己选的分区（customizable）这一项是它的默认
public struct Category: Hashable, Sendable {
    public let key: String
    public let name: String
    public let adminOnly: Bool
    public let inHome: Bool
    public let customizable: Bool

    public init(key: String, name: String, adminOnly: Bool, inHome: Bool, customizable: Bool) {
        self.key = key
        self.name = name
        self.adminOnly = adminOnly
        self.inHome = inHome
        self.customizable = customizable
    }
}

/// 自定义首页版块里的一项：分区和现在在首页"全部"里显不显示
public struct HomeSection: Hashable, Sendable {
    public let category: Category
    public let shown: Bool

    public init(category: Category, shown: Bool) {
        self.category = category
        self.shown = shown
    }
}

/// 网页做某件事之前弹出的确认：标题、说明、取消和确定按钮上的字
public struct Confirmation: Hashable, Sendable {
    public let title: String
    public let message: String
    public let cancel: String
    public let confirm: String
}

/// 登录的账号：uid、名字（站点没给时为 nil）和等级；admin 是站点管理员，网页只对管理员放开只读帖子里的回复和编辑
public struct CurrentUser: Hashable, Sendable {
    public let uid: Int
    public let name: String?
    public let level: Int
    public let admin: Bool

    public init(uid: Int, name: String?, level: Int, admin: Bool) {
        self.uid = uid
        self.name = name
        self.level = level
        self.admin = admin
    }
}

/// 我的鸡腿和星辰
public struct Balance: Hashable, Sendable {
    public let coin: Int
    public let stardust: Int

    public init(coin: Int, stardust: Int) {
        self.coin = coin
        self.stardust = stardust
    }

    /// 这种付法对应的余额
    public subscript(payment: InvitePayment) -> Int {
        switch payment {
        case .coin: coin
        case .stardust: stardust
        }
    }

    /// 这种付法的余额换成 amount
    public func with(_ payment: InvitePayment, _ amount: Int) -> Balance {
        switch payment {
        case .coin: Balance(coin: amount, stardust: stardust)
        case .stardust: Balance(coin: coin, stardust: amount)
        }
    }
}

/// 站点页面里的登录信息：登录的是谁，和这个账号现在的余额、收藏的帖子数、没看过的私信和通知数
public struct MyAccount: Hashable, Sendable {
    public let user: CurrentUser
    public let balance: Balance
    public let collections: Int
    public let unread: UnreadCounts

    public init(user: CurrentUser, balance: Balance, collections: Int, unread: UnreadCounts) {
        self.user = user
        self.balance = balance
        self.collections = collections
        self.unread = unread
    }
}

public struct PageInfo: Hashable, Sendable {
    public let account: MyAccount?
    public let categories: [Category]
}

/// 列表里的一个帖子。award 是精品（网页上的"推荐阅读"），locked 是只读、不能回复，readLimit 是要多少级才能看
public struct PostSummary: Hashable, Sendable {
    public let id: Int
    public let title: String
    public let authorName: String?
    public let authorUid: Int?
    public let views: Int?
    public let comments: Int?
    public let lastActive: Date?
    public let categoryName: String?
    public let pinned: Bool
    public let award: Bool
    public let locked: Bool
    public let readLimit: ReadLimit?
}

/// 帖子的阅读权限，所有人都能看的帖子没有这一项
public enum ReadLimit: Hashable, Sendable {
    /// 要求的最低等级
    case level(Int)
    /// 只有作者自己能看
    case `private`

    private static let publicRank = 0
    private static let privateRank = 255

    /// 站点的阅读等级数：0 是所有人能看（没有限制，为 nil），255 是只有作者能看，其余是要求的最低等级
    @_spi(SiteAccess)
    public static func of(_ rank: Int) -> ReadLimit? {
        switch rank {
        case publicRank: nil
        case privateRank: .private
        default: .level(rank)
        }
    }

    /// 帖子要求的阅读等级比 level 高，只有作者能看的按 255 算
    static func above(_ limit: ReadLimit?, _ level: Int) -> Bool { rankOf(limit) > level }

    /// 换回站点的阅读等级数，[of] 反过来
    @_spi(SiteAccess)
    public static func rankOf(_ limit: ReadLimit?) -> Int {
        switch limit {
        case nil: publicRank
        case .private: privateRank
        case .level(let level): level
        }
    }
}

/// 一页页取的内容里的一页：这一页的条目，和取下一页要带的 next，没有下一页时为 nil
public protocol Paged {
    associatedtype Item
    associatedtype Key
    var items: [Item] { get }
    var next: Key? { get }
}

/// 只有条目和下一页的一页
public struct ItemsPage<Item, Key>: Paged {
    public let items: [Item]
    public let next: Key?
}

extension ItemsPage: Equatable where Item: Equatable, Key: Equatable {}
extension ItemsPage: Sendable where Item: Sendable, Key: Sendable {}

/// 按页码取的第 page 页，一共 pages 页
func numberedPage<T>(_ items: [T], page: Int, pages: Int) -> ItemsPage<T, Int> {
    ItemsPage(items: items, next: !items.isEmpty && page + 1 <= pages ? page + 1 : nil)
}

/// 按页码取、站点不说一共几页的第 page 页：取到空的一页就是没有了
func openEndedPage<T>(_ items: [T], page: Int) -> ItemsPage<T, Int> {
    ItemsPage(items: items, next: items.isEmpty ? nil : page + 1)
}

/// 帖子列表的一页。rotating 是网页最上面轮流显示的那几个置顶帖，只在首页和分区的第一页有
public struct PostListPage: Paged, Hashable, Sendable {
    public let items: [PostSummary]
    public let next: Int?
    public let rotating: [PostSummary]
}

/// 站点上的一个人：uid 和名字，站点没给的为 nil
public struct SiteUser: Hashable, Sendable {
    public let uid: Int?
    public let name: String?

    public init(uid: Int?, name: String?) {
        self.uid = uid
        self.name = name
    }
}

/// 帖子的一页。op 是楼主，每一页的页面配置里都有，不只第 1 页
public struct PostPage: Hashable, Sendable {
    public let id: Int
    public let title: String
    public let op: SiteUser?
    /// 分区的代号
    public let category: String?
    public let categoryName: String?
    public let views: Int?
    public let page: Int
    public let pageCount: Int
    public var collectionCount: Int
    public var collected: Bool
    public let award: Bool
    public let locked: Bool
    public let readLimit: ReadLimit?
    public var comments: [Comment]
}

/// 一层楼的作者：isOp 表示是楼主，roles 是站点给的身份称号
public struct Author: Hashable, Sendable {
    public let user: SiteUser
    public let isOp: Bool
    public let roles: [Role]
}

public struct Comment: Hashable, Sendable {
    public let id: Int
    public let floor: Int
    public let hot: Bool
    public let pinned: Bool
    public let author: Author
    public let createdAt: Date?
    public let editedAt: Date?
    public let markdown: String
    public var upvoted: Bool
    public var liked: Bool
    public var disliked: Bool
    public var upvoteCount: Int
    public var likeCount: Int
    public var dislikeCount: Int
    public let body: CommentBody
    /// 签名：作者在网站设置里填的，站点渲染好随楼层一起给，段落之间换行；只有登录后的页面才有，没有时为空
    public let signature: [Inline]
}
