@_spi(SiteAccess) import SeekXCore
import Foundation

private let fileName = "floor-snippets.json"

/// 存楼层内容的文件一个接一个地写，后存的不会被先存的盖掉
private let snippetWrites = DispatchQueue(label: "com.coderzoe.seekx.floor-snippets", qos: .utility)

/// 通知里一层楼的内容现在的样子
public enum FloorContent: Hashable, Sendable {
    /// 还没取到：正在取，或者排着队
    case loading
    /// 这层已经看不到了
    case gone
    /// 取的时候出错了，下次用到时再取
    case failed
    case ready(FloorSnippet)

    /// 取到的内容，别的时候为 nil
    public var snippet: FloorSnippet? {
        if case .ready(let snippet) = self { return snippet }
        return nil
    }
}

/// 通知里的楼层内容现在的样子，按楼层查。myName 是现在登录的账号的名字，没登录时为 nil
public struct FloorContents: Sendable {
    /// 取到了的楼层：内容，或者已经看不到了
    fileprivate var saved: [FloorRef: FloorContent] = [:]
    fileprivate var failed: Set<FloorRef> = []
    fileprivate var myName: String?

    public subscript(floor: FloorRef) -> FloorContent {
        saved[floor] ?? (failed.contains(floor) ? .failed : .loading)
    }

    /// 这条评论和我的关系，评论内容还没取到时只能从所在列表判断
    public func relation(_ notice: CommentNotice) -> CommentRelation {
        NodeSeek.relation(notice, self[notice.floor].snippet, myName: myName)
    }

    /// 这条评论回复或引用了我时，我在那一层的原话；没有要显示的原话时为 nil
    public func original(_ notice: CommentNotice) -> FloorContent? {
        NodeSeek.originalFloor(self[notice.floor].snippet, myName: myName).map { self[FloorRef(postId: notice.floor.postId, floor: $0)] }
    }
}

/// 通知要显示的一层楼，time 是这条通知的时间
struct WantedFloor {
    let floor: FloorRef
    let time: Date?
}

/// 排着队要取的楼层和用到它的最新一条通知的时间，按排进来的先后
private struct FloorQueue {
    private var order: [FloorRef] = []
    private var times: [FloorRef: Date] = [:]

    /// 排着的，按排进来的先后
    var floors: [FloorRef] { order }
    var first: FloorRef? { order.first }
    var isEmpty: Bool { order.isEmpty }

    /// 排进来，已经排着时记较新的时间
    mutating func add(_ floor: FloorRef, time: Date) {
        if let known = times[floor] {
            times[floor] = max(known, time)
        } else {
            order.append(floor)
            times[floor] = time
        }
    }

    /// 不再排着，返回它的时间
    mutating func remove(_ floor: FloorRef) -> Date? {
        guard let time = times.removeValue(forKey: floor) else { return nil }
        order.removeAll { $0 == floor }
        return time
    }

    /// 在帖子 postId 第 page 页上的
    func floors(onPage page: Int, of postId: Int) -> [FloorRef] {
        order.filter { $0.postId == postId && NodeSeek.pageOfFloor($0.floor) == page }
    }
}

/// 一个账号的楼层内容存在哪个文件、读完了没有，和正在取的那一趟。没登录时没有文件
private final class Account {
    let file: URL?
    var restored: Task<Void, Never>?
    var worker: Task<Void, Never>?

    init(file: URL?) {
        self.file = file
    }
}

/// 通知里显示的楼层内容：按楼层所在的页合并，一页页顺序取，同一页只取一次；
/// 按账号存在本机的缓存里，超过 `maxSnippetFloors` 层时删掉通知时间最早的
public final class FloorSnippets: ObservableObject {
    /// 取到了的楼层内容
    @Published public private(set) var contents = FloorContents()

    private let sessionStore: SessionStore
    private let loadPage: (_ postId: Int, _ page: Int) async throws -> PostPage
    private var saved: [FloorRef: FloorContent] = [:]
    private var failed: Set<FloorRef> = []
    private var noticeTimes: [FloorRef: Date] = [:]
    private var queue = FloorQueue()
    private var account = Account(file: nil)

    init(sessionStore: SessionStore, loadPage: @escaping (_ postId: Int, _ page: Int) async throws -> PostPage) {
        self.sessionStore = sessionStore
        self.loadPage = loadPage
    }

    /// 在后台取这些楼层里还没有内容的，见 `fetch`
    func request(_ wanted: [WantedFloor]) {
        Task { await fetch(wanted) }
    }

    /// 取这些楼层里还没有内容的，回复或引用了我的楼层，我的原话也一起取；排着的都取完（或者取不到）才返回
    func fetch(_ wanted: [WantedFloor]) async {
        let asked = account
        await asked.restored?.value
        guard asked === account else { return }
        for want in wanted { self.want(want.floor, time: want.time ?? .distantPast) }
        publish()
        if !queue.isEmpty, asked.worker == nil {
            asked.worker = Task {
                await drain(asked)
                asked.worker = nil
            }
        }
        await asked.worker?.value
    }

    /// 所有账号存的楼层内容占多少字节：先等还没写完的写完
    func storedBytes() -> Int {
        snippetWrites.sync { AccountFiles.bytes(AccountFiles.allCaches(fileName)) }
    }

    /// 删掉所有账号存的楼层内容：先停下正在读的和正在取的，等还没写完的写完再删，删完当前账号从空的开始
    func clearAll() {
        account.restored?.cancel()
        account.worker?.cancel()
        let problems: [Error] = snippetWrites.sync {
            AccountFiles.allCaches(fileName).compactMap { file in
                do {
                    try FileManager.default.removeItem(at: file)
                    return nil
                } catch {
                    return error
                }
            }
        }
        problems.forEach { Diagnostics.failed("删存的楼层内容", $0) }
        switchTo(sessionStore.identity)
    }

    /// 换成 who 这个身份的楼层内容：停下上一个账号还在读的和还在取的，读出这个账号存的。没登录时什么都没有
    func switchTo(_ who: Identity) {
        account.restored?.cancel()
        account.worker?.cancel()
        queue = FloorQueue()
        noticeTimes = [:]
        saved = [:]
        failed = []
        publish()
        let next = Account(file: who.uid == nil ? nil : AccountFiles.cacheUrl(who, fileName))
        account = next
        if let file = next.file {
            next.restored = Task { await restore(file, for: next) }
        }
    }

    private func want(_ floor: FloorRef, time: Date) {
        if let content = saved[floor] {
            noticeTimes[floor] = max(noticeTimes[floor] ?? .distantPast, time)
            wantOriginal(floor, content.snippet, time: time)
        } else {
            failed.remove(floor)
            queue.add(floor, time: time)
        }
    }

    /// 这层回复或引用了我时，我的原话也要显示
    private func wantOriginal(_ floor: FloorRef, _ snippet: FloorSnippet?, time: Date) {
        if let original = NodeSeek.originalFloor(snippet, myName: sessionStore.user?.name) {
            want(FloorRef(postId: floor.postId, floor: original), time: time)
        }
    }

    /// 一页页取，同一页只取一次，取到没有排着的为止。站点不给看、读不懂的那一页记成没取到，别的照常取；网络或站点出了问题时排着的都记成没取到
    private func drain(_ owner: Account) async {
        guard let file = owner.file else { return }
        var loaded: PostPage?
        while let first = queue.first {
            let number = NodeSeek.pageOfFloor(first.floor)
            let page: PostPage?
            if let loaded, loaded.id == first.postId, loaded.page == number {
                page = loaded
            } else {
                do {
                    page = try await SiteWork.run(.prefetch("通知里的楼层")) { try await loadPage(first.postId, number) }
                } catch is CancellationError {
                    return
                } catch let error where error.isGone {
                    page = nil
                } catch {
                    guard owner === account else { return }
                    Diagnostics.failed("取通知里的楼层", error)
                    let onlyThisPage = error is SiteRefusal || error is UnreadableReply
                    fail(onlyThisPage ? queue.floors(onPage: number, of: first.postId) : queue.floors)
                    continue
                }
            }
            guard owner === account else { return }
            loaded = page
            take(first.postId, number, page)
            save(file)
        }
    }

    /// 收下这一页上排队的楼层，page 为 nil 表示这一页已经没有了
    private func take(_ postId: Int, _ number: Int, _ page: PostPage?) {
        let comments = Dictionary((page?.comments ?? []).map { ($0.floor, $0) }, uniquingKeysWith: { _, last in last })
        var taken: [(floor: FloorRef, snippet: FloorSnippet?, time: Date)] = []
        for floor in queue.floors(onPage: number, of: postId) {
            let time = queue.remove(floor) ?? .distantPast
            let snippet = page.flatMap { page in comments[floor.floor].map { NodeSeek.snippet($0, title: page.title) } }
            saved[floor] = snippet.map(FloorContent.ready) ?? .gone
            noticeTimes[floor] = time
            taken.append((floor, snippet, time))
        }
        trimToLimit()
        for floor in taken { wantOriginal(floor.floor, floor.snippet, time: floor.time) }
        publish()
    }

    /// 这些楼层不再排着，记成没取到
    private func fail(_ floors: [FloorRef]) {
        for floor in floors {
            _ = queue.remove(floor)
            failed.insert(floor)
        }
        publish()
    }

    /// 超过上限时去掉通知时间最早的几层，一次只多出几层，逐个挑出最早的
    private func trimToLimit() {
        while saved.count > maxSnippetFloors, let oldest = saved.keys.min(by: { (noticeTimes[$0] ?? .distantPast) < (noticeTimes[$1] ?? .distantPast) }) {
            saved[oldest] = nil
            noticeTimes[oldest] = nil
        }
    }

    private func publish() {
        contents = FloorContents(saved: saved, failed: failed, myName: sessionStore.user?.name)
    }

    /// 读出存下的楼层内容，读不出或格式对不上时记进日志、当作没有存
    private func restore(_ file: URL, for owner: Account) async {
        let floors: [SavedFloor]
        do {
            floors = try await Self.read(file)
        } catch {
            Diagnostics.failed("读本机存的楼层内容", error)
            floors = []
        }
        guard owner === account else { return }
        for floor in floors {
            saved[floor.ref] = floor.snippet.map { .ready($0.snippet) } ?? .gone
            noticeTimes[floor.ref] = floor.noticeTime
        }
        publish()
    }

    /// 在后台按顺序写进文件，写不进时记进日志，下次取到新内容时再写
    private func save(_ file: URL) {
        let floors = saved.map { floor, content in
            SavedFloor(floor, content.snippet.map(SavedSnippet.init), noticeTime: noticeTimes[floor] ?? .distantPast)
        }
        snippetWrites.async {
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(floors).write(to: file, options: .atomic)
            } catch {
                Task { @MainActor in Diagnostics.failed("存楼层内容", error) }
            }
        }
    }

    /// 存着的楼层内容，还没存过时为空
    @concurrent
    private nonisolated static func read(_ file: URL) async throws -> [SavedFloor] {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
        return try JSONDecoder().decodeEach(SavedFloor.self, from: data)
    }
}

/// 存在本机的一层楼。snippet 为 nil 表示这层已经看不到了，noticeTime 是用到它的最新一条通知的时间
nonisolated struct SavedFloor: Codable, Sendable {
    let postId: Int
    let floor: Int
    let snippet: SavedSnippet?
    let noticeTime: Date

    init(_ ref: FloorRef, _ snippet: SavedSnippet?, noticeTime: Date) {
        postId = ref.postId
        floor = ref.floor
        self.snippet = snippet
        self.noticeTime = noticeTime
    }

    var ref: FloorRef { FloorRef(postId: postId, floor: floor) }
}

/// 存在本机的楼层内容，和 `FloorSnippet` 一一对应。通知里的楼层只有文字和表情
nonisolated struct SavedSnippet: Codable, Sendable {
    let title: String
    let words: [SavedWord]
    let targets: [SavedTarget]

    init(_ snippet: FloorSnippet) {
        title = snippet.title
        words = snippet.inlines.compactMap(SavedWord.init)
        targets = snippet.targets.map { SavedTarget(floor: $0.floor, name: $0.name, quote: $0.kind == .quote) }
    }

    var snippet: FloorSnippet {
        FloorSnippet(
            title: title,
            inlines: words.map(\.inline),
            targets: targets.map { SnippetTarget(floor: $0.floor, name: $0.name, kind: $0.quote ? .quote : .reply) }
        )
    }
}

nonisolated enum SavedWord: Codable, Sendable {
    case text(text: String, bold: Bool, italic: Bool, strike: Bool)
    case sticker(url: String, code: String?, still: String?)

    /// 通知里的楼层只有文字和表情，别的不存
    init?(_ inline: Inline) {
        switch inline {
        case .text(let text): self = .text(text: text.text, bold: text.bold, italic: text.italic, strike: text.strike)
        case .sticker(let sticker): self = .sticker(url: sticker.url, code: sticker.code, still: sticker.still)
        case .link, .mention, .floorLink, .replyMark, .reply, .lineBreak: return nil
        }
    }

    var inline: Inline {
        switch self {
        case let .text(text, bold, italic, strike): .text(InlineText(text, bold: bold, italic: italic, strike: strike))
        case let .sticker(url, code, still): .sticker(Sticker(url: url, code: code, still: still))
        }
    }
}

nonisolated struct SavedTarget: Codable, Sendable {
    let floor: Int
    let name: String
    let quote: Bool
}

/// 存在本机的格式（规矩见 `LocalData`）
nonisolated extension SavedFloor {
    private enum CodingKeys: String, CodingKey {
        case postId = "postId", floor = "floor", snippet = "snippet", noticeTime = "noticeTime"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        postId = try c.decode(Int.self, forKey: .postId)
        floor = try c.decode(Int.self, forKey: .floor)
        snippet = try c.decodeIfPresent(SavedSnippet.self, forKey: .snippet)
        noticeTime = try c.decode(Date.self, forKey: .noticeTime)
    }
}

/// 存在本机的格式（规矩见 `LocalData`）
nonisolated extension SavedSnippet {
    private enum CodingKeys: String, CodingKey {
        case title = "title", words = "words", targets = "targets"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        words = try c.decode([SavedWord].self, forKey: .words)
        targets = try c.decode([SavedTarget].self, forKey: .targets)
    }
}

/// 存在本机的格式（规矩见 `LocalData`）：不认识的种类读不出来，这一层当作没有存
nonisolated extension SavedWord {
    private enum CodingKeys: String, CodingKey {
        case text = "text", sticker = "sticker"
    }

    private enum TextCodingKeys: String, CodingKey {
        case text = "text", bold = "bold", italic = "italic", strike = "strike"
    }

    private enum StickerCodingKeys: String, CodingKey {
        case url = "url", code = "code", still = "still"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if c.contains(.sticker) {
            let sticker = try c.nestedContainer(keyedBy: StickerCodingKeys.self, forKey: .sticker)
            self = .sticker(
                url: try sticker.decode(String.self, forKey: .url),
                code: try sticker.decodeIfPresent(String.self, forKey: .code),
                still: try sticker.decodeIfPresent(String.self, forKey: .still)
            )
        } else {
            let text = try c.nestedContainer(keyedBy: TextCodingKeys.self, forKey: .text)
            self = .text(
                text: try text.decode(String.self, forKey: .text),
                bold: try text.decode(Bool.self, forKey: .bold),
                italic: try text.decode(Bool.self, forKey: .italic),
                strike: try text.decode(Bool.self, forKey: .strike)
            )
        }
    }
}

/// 存在本机的格式（规矩见 `LocalData`）
nonisolated extension SavedTarget {
    private enum CodingKeys: String, CodingKey {
        case floor = "floor", name = "name", quote = "quote"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        floor = try c.decode(Int.self, forKey: .floor)
        name = try c.decode(String.self, forKey: .name)
        quote = try c.decode(Bool.self, forKey: .quote)
    }
}
