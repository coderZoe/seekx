import Combine
import SeekXCore
import SeekXData
import SeekXUI

/// 一次让列表移过去：floor 是要去的那一层，为 nil 时回到最上面；sequence 让连着移到同一处也能触发
struct Jump: Equatable {
    let floor: Int?
    let sequence: Int
}

/// 列表里的一层楼。热评和它在主列表里的那层是两份，hot 用来区分
struct FloorID: Hashable {
    let floor: Int
    let hot: Bool
}

/// 加载失败的原因。gone 表示帖子已经不存在或者没有查看权限，重试也没用
struct LoadError: Equatable {
    let message: String
    let gone: Bool
}

/// 已加载的内容，列表的行由它生成：loaded 是取到过页没有，title 在那之前是打开时已经知道的标题，从链接点进来时为 nil
struct PostContent: Equatable {
    var title: String?
    var loaded = false
    var op: SiteUser?
    var category: String?
    var categoryName: String?
    var views: Int?
    var pageCount = 1
    var firstPage = 1
    var lastPage = 0
    var floorCount: Int?
    var collected = false
    var collectionCount = 0
    var award = false
    var locked = false
    var readLimit: ReadLimit?
    var comments: [Comment] = []
    var hot: [Comment] = []
    var replies: [Int: [ReplyEntry]] = [:]
    var expanded: Set<FloorID> = []
    /// 点开了的折着的楼层（屏蔽的人的），按楼层号；离开帖子就忘了
    var unfolded: Set<Int> = []

    var hasMoreAfter: Bool { lastPage < pageCount }
}

/// 帖子的楼层数据：列表始终是连续的若干页，向上向下按需取，跳得太远时换成目标所在的页
final class PostFeed: ObservableObject {
    private enum Placement { case replace, append, prepend }

    /// 一次加载：取 pages 这几页，按 placement 并进列表，floor 不为 nil 时取完跳到那一层；fresh 为 true 时取过的页也向站点重新取
    private struct Load {
        let pages: [Int]
        let placement: Placement
        var floor: Int?
        var fresh = false
    }

    /// 没取到的一次加载和原因，重试就是重做这一次
    private struct Failure {
        let load: Load
        let reason: LoadError
    }

    @Published private(set) var content: PostContent
    @Published private(set) var loading = false
    /// 用户下拉刷新、第一页还没取回来；后台接着补的页不算
    private var refreshing = false
    @Published private var failure: Failure?
    @Published private var previousFailure: Failure?
    @Published private(set) var jump: Jump?
    /// 正在取目标所在的页时的目标楼层
    @Published private(set) var pendingFloor: Int?
    /// 用户名对应的 uid，由看过的楼层累积，回复标签和引用卡片的头像用它
    @Published private(set) var uids: [String: Int] = [:]

    private let pages: PostPages
    private let listedCount: Int?
    /// 一层楼在不在列表里（屏蔽的人的可能不在），不在的跳不过去
    private let listed: (Comment) -> Bool
    private let notify: (Toast) -> Void
    /// 用户在等的那几页，取到了为 true。取页的任务不抓着这份数据：页面关掉时它随即释放，没取完的页跟着停下
    private var requested: Task<Bool, Never>?
    /// 用户在等的那几页取完后，接着在后台补后面的页
    private var ahead: Task<Void, Never>?
    private var jumpSequence = 0

    init(posts: Posts, postId: Int, title: String?, listedCount: Int?, listed: @escaping (Comment) -> Bool, notify: @escaping (Toast) -> Void) {
        pages = PostPages(posts: posts, postId: postId)
        self.listedCount = listedCount
        self.listed = listed
        self.notify = notify
        content = PostContent(title: title)
    }

    isolated deinit {
        requested?.cancel()
        ahead?.cancel()
    }

    /// 没取到的原因：还没有内容时占满页面，有内容时写在列表末尾。出了错就停下，等用户点重试
    var error: LoadError? { failure?.reason }

    /// 往前取一页没取到的原因，写在列表最上面
    var previousError: LoadError? { previousFailure?.reason }

    /// 打开帖子，floor 是要跳到的楼层
    func open(floor: Int?) {
        start(Load(pages: [floor.map(NodeSeek.pageOfFloor) ?? NodeSeek.firstPage], placement: .replace, floor: floor))
    }

    /// 现在能往后取一页：取到过、后面还有页、没在取、上次没出错、没在跳
    var canLoadNext: Bool { content.loaded && content.hasMoreAfter && idle && failure == nil }

    /// 现在能往前取一页
    var canLoadPrevious: Bool { content.loaded && content.firstPage > 1 && idle && previousFailure == nil }

    private var idle: Bool { !loading && jump == nil }

    func loadNext() {
        if canLoadNext { start(Load(pages: [content.lastPage + 1], placement: .append)) }
    }

    func loadPrevious() {
        if canLoadPrevious { start(Load(pages: [content.firstPage - 1], placement: .prepend)) }
    }

    /// 重做 `error` 说的那一次
    func retry() {
        if let failure { start(failure.load) }
    }

    /// 重做 `previousError` 说的那一次
    func retryPrevious() {
        if let previousFailure { start(previousFailure.load) }
    }

    /// 回到第 1 页的最上面：已经从第 1 页连着取到这里时不用再取，否则换成第 1 页，取过的页不再请求
    func showStart() {
        if content.firstPage > 1 { start(Load(pages: [1], placement: .replace)) }
        jumpSequence += 1
        jump = Jump(floor: nil, sequence: jumpSequence)
    }

    /// 下拉刷新：从头重新取，第一页取回来就返回
    func refresh() async {
        start(Load(pages: [1], placement: .replace, fresh: true), pulled: true)
        _ = await requested?.value
    }

    /// 重新取最后一页，看有没有新回复
    func reloadEnd() {
        start(Load(pages: [content.lastPage], placement: .append, fresh: true))
    }

    /// 主楼：第一页已经取到时直接用，从后面的页打开时先取第一页
    func mainFloor() async throws -> Comment {
        if let main = content.comments.first(where: { $0.floor == 0 }) { return main }
        guard let main = try await pages.page(1).comments.first(where: { $0.floor == 0 }) else { throw DataError.gone("第一页里没有主楼") }
        return main
    }

    /// 重新取楼层所在的页并跳过去，发布和编辑之后用。那一页和列表相连时并入，否则换成那一页
    func reloadFloor(_ floor: Int) {
        let page = NodeSeek.pageOfFloor(floor)
        let connected = page >= content.firstPage && page <= content.lastPage + 1
        start(Load(pages: [page], placement: connected ? .append : .replace, floor: floor, fresh: true))
    }

    /// 改一层楼（表态后的状态和数），取过的页里的那一层一起改
    func updateComment(_ id: Int, _ change: (inout Comment) -> Void) {
        pages.updateComment(id, change)
        content.comments = content.comments.updating(id, change)
        content.hot = content.hot.updating(id, change)
    }

    /// 收藏了没有和收藏数
    func setCollected(_ collected: Bool, count: Int) {
        content.collected = collected
        content.collectionCount = count
    }

    func toggleReplies(_ id: FloorID) {
        if content.expanded.contains(id) { content.expanded.remove(id) } else { content.expanded.insert(id) }
    }

    /// 点开或收起一层折着的楼层
    func toggleFolded(_ floor: Int) {
        if content.unfolded.contains(floor) { content.unfolded.remove(floor) } else { content.unfolded.insert(floor) }
    }

    /// 跳到某层：在已加载的范围里直接跳；不远时把中间的页也取了，保持列表连续；再远就换成目标所在的页
    func jumpTo(_ floor: Int) {
        let first = content.firstPage
        let last = content.lastPage
        let page = min(NodeSeek.pageOfFloor(floor), content.pageCount)
        if (first...max(first, last)).contains(page), last >= first {
            requestJump(floor)
        } else if page > last, page - last <= connectPages {
            start(Load(pages: Array(last + 1...page), placement: .append, floor: floor))
        } else if page < first, first - page <= connectPages {
            start(Load(pages: (page..<first).reversed(), placement: .prepend, floor: floor))
        } else {
            start(Load(pages: [page], placement: .replace, floor: floor))
        }
    }

    func jumpHandled() {
        jump = nil
    }

    private func requestJump(_ floor: Int) {
        pendingFloor = nil
        guard let target = content.comments.first(where: { $0.floor == floor }) else { return notify(.failed("#\(floor) 不存在")) }
        guard listed(target) else { return notify(.hint("这一层已被屏蔽")) }
        jumpSequence += 1
        jump = Jump(floor: floor, sequence: jumpSequence)
    }

    /// 停下还没做完的那次，做 load，pulled 为 true 时是用户下拉刷新；不超过 `eagerPageLimit` 页的帖子，接着在后台把后面的页取完。
    /// 被新的加载顶掉的这次，结果和出错都不算数
    private func start(_ load: Load, pulled: Bool = false) {
        requested?.cancel()
        ahead?.cancel()
        loading = true
        refreshing = pulled
        pendingFloor = load.floor
        if load.placement != .prepend { failure = nil }
        if load.placement != .append { previousFailure = nil }
        let requested = Task { [weak self, pages] in
            do {
                for number in load.pages {
                    let page = try await pages.page(number, fresh: load.fresh)
                    if load.fresh, load.placement == .replace { pages.keepOnly(number) }
                    self?.merge(page, load)
                }
                self?.arrived(load)
                return true
            } catch {
                if !Task.isCancelled { self?.fail(load, error) }
                return false
            }
        }
        self.requested = requested
        ahead = Task { [weak self, pages] in
            guard await requested.value, !Task.isCancelled else { return }
            await SiteWork.run(.prefetch("帖子后面的页")) {
                while let next = self?.eagerNext {
                    do {
                        for number in next.pages { self?.merge(try await pages.page(number), next) }
                    } catch {
                        if !Task.isCancelled { self?.fail(next, error) }
                        return
                    }
                }
            }
            if !Task.isCancelled { self?.loading = false }
        }
    }

    /// 用户在等的页都到了
    private func arrived(_ load: Load) {
        refreshing = false
        if let floor = load.floor { requestJump(floor) }
    }

    /// 后台接着取的下一页：不超过 `eagerPageLimit` 页的帖子取到最后一页，更长的不接着取
    private var eagerNext: Load? {
        content.pageCount <= eagerPageLimit && content.hasMoreAfter ? Load(pages: [content.lastPage + 1], placement: .append) : nil
    }

    /// 已经有内容时，跳楼层和下拉刷新没取到只提示一句，列表还是原来的样子；别的记下来，显示在取的那一头
    private func fail(_ load: Load, _ error: Error) {
        let reason = LoadError(message: error.userMessage, gone: error.isGone)
        if content.loaded, load.floor != nil || refreshing {
            notify(.failed(reason.message))
        } else if load.placement == .prepend {
            previousFailure = Failure(load: load, reason: reason)
        } else {
            failure = Failure(load: load, reason: reason)
        }
        loading = false
        refreshing = false
        pendingFloor = nil
    }

    /// 把 load 取到的一页并进来。热评和置顶回复除了在第 1 页出现，也在各自的页里，主列表只收属于这一页的楼层。
    /// 收藏没收藏每一页都带着，只在第一次取到和重新取时照页面的：接着往后、往前取的页可能是点收藏之前发出去的
    private func merge(_ page: PostPage, _ load: Load) {
        let placement = load.placement
        let floors = page.comments.filter { NodeSeek.pageOfFloor($0.floor) == page.page }.sorted { $0.floor < $1.floor }
        let comments: [Comment] = switch placement {
        case .replace: floors
        case .append: (content.comments.filter { NodeSeek.pageOfFloor($0.floor) != page.page } + floors).sorted { $0.floor < $1.floor }
        case .prepend: floors + content.comments
        }
        for comment in page.comments {
            if let uid = comment.author.user.uid, let name = comment.author.user.name { uids[name] = uid }
        }
        let seen = pages.comments
        let lastPage = switch placement {
        case .replace: page.page
        case .append: max(content.lastPage, page.page)
        case .prepend: content.lastPage
        }
        var next = content
        next.title = page.title
        next.loaded = true
        next.op = page.op ?? content.op
        next.category = page.category
        next.categoryName = page.categoryName
        next.views = page.views
        next.pageCount = page.pageCount
        next.firstPage = placement == .append ? content.firstPage : page.page
        next.lastPage = lastPage
        next.floorCount = floorCount(highest: seen.map(\.floor).max() ?? 0, reachedEnd: lastPage == page.pageCount)
        if !content.loaded || load.fresh {
            next.collected = page.collected
            next.collectionCount = page.collectionCount
        }
        next.award = page.award
        next.locked = page.locked
        next.readLimit = page.readLimit
        next.comments = comments
        if page.page == 1 { next.hot = page.comments.filter { $0.hot || $0.pinned } }
        next.replies = NodeSeek.replies(seen)
        content = next
    }

    /// 总楼层数：页面里没有这个数，来自帖子列表，或者取到最后一页时看到的最高楼层
    private func floorCount(highest: Int, reachedEnd: Bool) -> Int? {
        if let listedCount { return max(listedCount, highest) }
        return reachedEnd ? highest : nil
    }
}

/// 帖子取过的页：再要同一页时直接用，不再请求；楼层改过的跟着改，之后从这里重新排列表时还是改过的样子
private final class PostPages {
    private let posts: Posts
    private let postId: Int
    private var pages: [Int: PostPage] = [:]

    init(posts: Posts, postId: Int) {
        self.posts = posts
        self.postId = postId
    }

    /// 取过的页里的所有楼层
    var comments: [Comment] { pages.values.flatMap(\.comments) }

    /// 第 number 页：取过的直接用，fresh 为 true 时向站点重新取，取到了再换掉旧的。请求回来时这次已经取消了（被新的加载顶掉、页面关了），
    /// 取到的页不留，免得混进新的那次里
    func page(_ number: Int, fresh: Bool = false) async throws -> PostPage {
        if !fresh, let page = pages[number] { return page }
        let page = try await posts.page(postId: postId, page: number)
        try Task.checkCancellation()
        pages[number] = page
        return page
    }

    /// 别的页都不留
    func keepOnly(_ number: Int) {
        pages = pages.filter { $0.key == number }
    }

    func updateComment(_ id: Int, _ change: (inout Comment) -> Void) {
        pages = pages.mapValues { page in
            var page = page
            page.comments = page.comments.updating(id, change)
            return page
        }
    }
}

extension [Comment] {
    /// 把 id 这一层按 change 改过的楼层
    fileprivate func updating(_ id: Int, _ change: (inout Comment) -> Void) -> [Comment] {
        map { comment in
            guard comment.id == id else { return comment }
            var changed = comment
            change(&changed)
            return changed
        }
    }
}
