import Observation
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
@Observable
final class PostFeed {
    private enum Placement { case replace, append, prepend }

    private(set) var content: PostContent
    private(set) var loading = false
    /// 用户下拉刷新、第一页还没取回来；后台接着补的页不算
    private(set) var refreshing = false
    private(set) var error: LoadError?
    private(set) var jump: Jump?
    /// 正在取目标所在的页时的目标楼层
    private(set) var pendingFloor: Int?
    /// 用户名对应的 uid，由看过的楼层累积，回复标签和引用卡片的头像用它
    private(set) var uids: [String: Int] = [:]

    @ObservationIgnored private let pages: PostPages
    @ObservationIgnored private let listedCount: Int?
    @ObservationIgnored private let notify: (Toast) -> Void
    /// 用户在等的那几页，取到了为 true。取页的任务不抓着这份数据：页面关掉时它随即释放，没取完的页跟着停下
    @ObservationIgnored private var requested: Task<Bool, Never>?
    /// 用户在等的那几页取完后，接着在后台补后面的页
    @ObservationIgnored private var ahead: Task<Void, Never>?
    @ObservationIgnored private var jumpSequence = 0

    init(posts: Posts, postId: Int, title: String?, listedCount: Int?, notify: @escaping (Toast) -> Void) {
        pages = PostPages(posts: posts, postId: postId)
        self.listedCount = listedCount
        self.notify = notify
        content = PostContent(title: title)
    }

    isolated deinit {
        requested?.cancel()
        ahead?.cancel()
    }

    /// 打开帖子，floor 是要跳到的楼层
    func open(floor: Int?) {
        if let floor {
            let page = NodeSeek.pageOfFloor(floor)
            loadForJump([page], .replace, floor: floor)
        } else {
            load([1], .replace)
        }
    }

    /// 现在能往后取一页：取到过、后面还有页、没在取、没出错、没在跳
    var canLoadNext: Bool { content.loaded && content.hasMoreAfter && idle }

    /// 现在能往前取一页
    var canLoadPrevious: Bool { content.loaded && content.firstPage > 1 && idle }

    private var idle: Bool { !loading && error == nil && jump == nil }

    func loadNext() {
        guard canLoadNext else { return }
        load([content.lastPage + 1], .append)
    }

    func loadPrevious() {
        guard canLoadPrevious else { return }
        load([content.firstPage - 1], .prepend)
    }

    func retry() {
        error = nil
        if content.comments.isEmpty { load([1], .replace) } else { loadNext() }
    }

    /// 回到第 1 页的最上面：已经从第 1 页连着取到这里时不用再取，否则换成第 1 页，取过的页不再请求
    func showStart() {
        if content.firstPage > 1 { load([1], .replace) }
        jumpSequence += 1
        jump = Jump(floor: nil, sequence: jumpSequence)
    }

    /// 下拉刷新：从头重新取，第一页取回来就返回
    func refresh() async {
        pages.forgetAll()
        refreshing = true
        load([1], .replace)
        _ = await requested?.value
    }

    /// 重新取最后一页，看有没有新回复
    func reloadEnd() {
        let last = content.lastPage
        pages.forget(last)
        load([last], .append)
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
        pages.forget(page)
        let connected = page >= content.firstPage && page <= content.lastPage + 1
        loadForJump([page], connected ? .append : .replace, floor: floor)
    }

    /// 改一层楼（表态后的状态和数），取过的页里的那一层一起改
    func updateComment(_ id: Int, _ change: (inout Comment) -> Void) {
        pages.updateComment(id, change)
        content.comments = content.comments.updating(id, change)
        content.hot = content.hot.updating(id, change)
    }

    /// 收藏了没有和收藏数，取过的页一起改
    func setCollected(_ collected: Bool, count: Int) {
        pages.setCollected(collected, count: count)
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
            loadForJump(Array(last + 1...page), .append, floor: floor)
        } else if page < first, first - page <= connectPages {
            loadForJump(Array((page..<first).reversed()), .prepend, floor: floor)
        } else {
            loadForJump([page], .replace, floor: floor)
        }
    }

    func jumpHandled() {
        jump = nil
    }

    private func loadForJump(_ numbers: [Int], _ placement: Placement, floor: Int) {
        pendingFloor = floor
        load(numbers, placement, jumpFloor: floor)
    }

    private func requestJump(_ floor: Int) {
        pendingFloor = nil
        if content.comments.contains(where: { $0.floor == floor }) {
            jumpSequence += 1
            jump = Jump(floor: floor, sequence: jumpSequence)
        } else {
            notify(.failed("#\(floor) 不存在"))
        }
    }

    /// 取用户要看的 numbers 这几页；不超过 `eagerPageLimit` 页的帖子，接着在后台把后面的页取完。
    /// 为跳楼层取的页没取到时只提示一句，列表还是原来的样子；别的没取到时列表末尾显示原因。被新的加载顶掉的这次，结果和出错都不算数
    private func load(_ numbers: [Int], _ placement: Placement, jumpFloor: Int? = nil) {
        requested?.cancel()
        ahead?.cancel()
        loading = true
        error = nil
        let jumping = jumpFloor != nil
        let requested = Task { [weak self, pages] in
            do {
                for number in numbers {
                    let page = try await pages.page(number)
                    try Task.checkCancellation()
                    self?.merge(page, placement)
                }
                self?.arrived(jumpingTo: jumpFloor)
                return true
            } catch {
                if !Task.isCancelled { self?.fail(error, jumping: jumping) }
                return false
            }
        }
        self.requested = requested
        ahead = Task { [weak self, pages] in
            guard await requested.value, !Task.isCancelled else { return }
            do {
                try await SiteWork.run(.prefetch("帖子后面的页")) {
                    while let number = self?.eagerNext {
                        let page = try await pages.page(number)
                        try Task.checkCancellation()
                        self?.merge(page, .append)
                    }
                }
                self?.loading = false
            } catch {
                if !Task.isCancelled { self?.fail(error, jumping: jumping) }
            }
        }
    }

    /// 用户在等的页都到了
    private func arrived(jumpingTo floor: Int?) {
        refreshing = false
        if let floor { requestJump(floor) }
    }

    /// 后台接着取的下一页：不超过 `eagerPageLimit` 页的帖子取到最后一页，更长的不接着取
    private var eagerNext: Int? {
        content.pageCount <= eagerPageLimit && content.hasMoreAfter ? content.lastPage + 1 : nil
    }

    private func fail(_ error: Error, jumping: Bool) {
        loading = false
        refreshing = false
        pendingFloor = nil
        if jumping {
            notify(.failed(error.userMessage))
        } else {
            self.error = LoadError(message: error.userMessage, gone: error.isGone)
        }
    }

    /// 并入一页。热评和置顶回复除了在第 1 页出现，也在各自的页里，主列表只收属于这一页的楼层
    private func merge(_ page: PostPage, _ placement: Placement) {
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
        next.collected = page.collected
        next.collectionCount = page.collectionCount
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

/// 帖子取过的页：再要同一页时直接用，不再请求；楼层和收藏改过的跟着改，之后从这里重新排列表时还是改过的样子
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

    /// 第 number 页：取过的直接用。请求回来时这次已经取消了（被新的加载顶掉、页面关了），取到的页不留，免得混进新的那次里
    func page(_ number: Int) async throws -> PostPage {
        if let page = pages[number] { return page }
        let page = try await posts.page(postId: postId, page: number)
        try Task.checkCancellation()
        pages[number] = page
        return page
    }

    func forget(_ number: Int) {
        pages[number] = nil
    }

    func forgetAll() {
        pages.removeAll()
    }

    func updateComment(_ id: Int, _ change: (inout Comment) -> Void) {
        pages = pages.mapValues { page in
            var page = page
            page.comments = page.comments.updating(id, change)
            return page
        }
    }

    func setCollected(_ collected: Bool, count: Int) {
        pages = pages.mapValues { page in
            var page = page
            page.collected = collected
            page.collectionCount = count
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
