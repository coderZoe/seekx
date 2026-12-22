import SeekXCore
import SwiftUI

/// 一页页取的列表，离末尾还剩几项的行出现在屏幕上时去取下一页。首页一屏大约 8 张帖子卡片，剩 10 项时还有一屏多，
/// 正常滑动速度下滑到底之前下一页已经到了；一页只有十几条的列表（主页的评论）第一屏就露出了这几项，打开时就接着取第二页
let pagedListPreload = 10

/// 一页页往下取的列表：fetch 的参数是上一页给的 next，第一页为 nil；id 认出两页里重复的条目，只留先到的；errorText 把出的错写成给用户看的话。同一时间只取一页。
/// 取页的任务不抓着列表，列表跟着页面没了时，还没取回来的那页跟着停下
public final class PagedList<Item, Key>: ObservableObject {
    @Published public private(set) var items: [Item] = []
    @Published public private(set) var loading = false
    @Published public private(set) var ended = false
    @Published public private(set) var error: String?

    /// 正在下拉刷新
    @Published public private(set) var refreshing = false

    /// 已经开始取过
    @Published public private(set) var started = false

    private let id: (Item) -> AnyHashable
    private let errorText: (Error) -> String
    private let fetch: (Key?) async throws -> (items: [Item], next: Key?)
    private var next: Key?
    private var task: Task<Void, Never>?
    private var round = 0

    public init<ID: Hashable>(id: @escaping (Item) -> ID, errorText: @escaping (Error) -> String, fetch: @escaping (Key?) async throws -> (items: [Item], next: Key?)) {
        self.id = { AnyHashable(id($0)) }
        self.errorText = errorText
        self.fetch = fetch
    }

    /// 不写成 isolated：Xcode 26 的编译器在最低支持 iOS 16 时，优化泛型类的 isolated deinit 会崩溃，正式版编不出来；停掉任务在哪个线程上都行
    deinit {
        task?.cancel()
    }

    /// 第一页还没到：没开始取，或者正在取、也没出错
    public var waitingFirst: Bool { items.isEmpty && error == nil && (loading || !started) }

    /// 能自己接着往下取：没在取、还有下一页、上次没出错，出错后等用户点重试
    var canLoadMore: Bool { !loading && !ended && error == nil }

    /// 取下一页，还没取过时取第一页，出错后的重试也是它
    public func loadMore() {
        guard !loading, !ended else { return }
        load(after: next, replacing: false)
    }

    /// 下拉刷新：重新取第一页，等取完再返回；还没取过的列表不用刷新。已经有内容时没取到，内容不动，在 toasts 里提示一句
    public func refresh(toasts: ToastState) async {
        guard started else { return }
        task?.cancel()
        refreshing = true
        load(after: nil, replacing: true, toasts: toasts)
        await task?.value
    }

    /// 重新取第一页，取到后换掉现有内容，取的时候现有内容留着
    public func reload() {
        task?.cancel()
        load(after: nil, replacing: true)
    }

    /// 清掉现有内容，回到还没取过的样子
    public func restart() {
        task?.cancel()
        round += 1
        items = []
        next = nil
        loading = false
        ended = false
        error = nil
        refreshing = false
        started = false
    }

    private func merged(_ shown: [Item], _ page: [Item]) -> [Item] {
        var seen = Set(shown.map(id))
        return shown + page.filter { seen.insert(id($0)).inserted }
    }

    /// 取 after 后面的那一页，接在现有内容后面；replacing 时换掉现有内容；没取到时原因记在 error 里，已经有内容又给了 toasts 时只在那里提示
    private func load(after: Key?, replacing: Bool, toasts: ToastState? = nil) {
        round += 1
        let current = round
        loading = true
        started = true
        error = nil
        task = Task { [weak self, fetch] in
            let page: Result<(items: [Item], next: Key?), Error>
            do {
                page = .success(try await fetch(after))
            } catch {
                page = .failure(error)
            }
            self?.receive(page, round: current, replacing: replacing, toasts: toasts)
        }
    }

    /// 第 current 轮取的页回来了；后来又开始了新的一轮时不算数
    private func receive(_ page: Result<(items: [Item], next: Key?), Error>, round current: Int, replacing: Bool, toasts: ToastState?) {
        guard current == round else { return }
        switch page {
        case .success(let page):
            items = merged(replacing ? [] : items, page.items)
            next = page.next
            ended = page.next == nil
        case .failure(let error):
            if error is CancellationError {
                break
            } else if let toasts, !items.isEmpty {
                toasts.show(.failed(errorText(error)))
            } else {
                self.error = errorText(error)
            }
        }
        loading = false
        refreshing = false
    }
}

extension View {
    /// 这一块在屏幕上时，list 能接着取就取下一页：第一页的占位、列表最后的状态行用它。页面的数据建好时不取，取第一页的就是占位
    public func loadsMoreWhenShown<Item, Key>(_ list: PagedList<Item, Key>) -> some View {
        modifier(LoadMoreWhenShown(list: list))
    }

    /// 这一行在 list 的第 index 项（一共 count 项）：离末尾不到 `pagedListPreload` 项时，出现在屏幕上就取下一页
    public func loadsMore<Item, Key>(_ list: PagedList<Item, Key>, at index: Int, of count: Int) -> some View {
        modifier(LoadMoreNearEnd(list: list, near: index >= count - pagedListPreload))
    }
}

private struct LoadMoreWhenShown<Item, Key>: ViewModifier {
    @ObservedObject var list: PagedList<Item, Key>

    func body(content: Content) -> some View {
        content.task(id: list.canLoadMore) {
            if list.canLoadMore { list.loadMore() }
        }
    }
}

private struct LoadMoreNearEnd<Item, Key>: ViewModifier {
    @ObservedObject var list: PagedList<Item, Key>
    let near: Bool

    func body(content: Content) -> some View {
        content.task(id: near && list.canLoadMore) {
            if near, list.canLoadMore { list.loadMore() }
        }
    }
}

/// list 的最后一行，居中：正在取时是加载圈，出错时写原因（还有下一页时能重试），取完了显示 ended；它在屏幕上时取下一页
public struct PagingStatus<Item, Key, Ended: View>: View {
    @ObservedObject private var list: PagedList<Item, Key>
    private let ended: Ended

    public init(_ list: PagedList<Item, Key>, @ViewBuilder ended: () -> Ended) {
        self.list = list
        self.ended = ended()
    }

    public var body: some View {
        Group {
            if let error = list.error {
                ListNote(error, action: list.ended ? nil : "重试", perform: list.loadMore)
            } else if list.loading, !list.refreshing {
                ListLoading()
            } else if list.ended {
                ended
            } else {
                Color.clear.frame(height: 1)
            }
        }
        .frame(maxWidth: .infinity)
        .loadsMoreWhenShown(list)
    }
}

extension PagingStatus where Ended == ListEnd {
    public init(_ list: PagedList<Item, Key>) {
        self.init(list) { ListEnd("没有更多了") }
    }
}
