@_spi(SiteAccess) import SeekXCore
import Foundation

/// 没看过的私信（含系统通知）、回复和 @我，分项记，只放在内存里：站点页面都带着这几个数，app 显示期间离上次知道满 `unreadCheckInterval` 才单独查；
/// 哪一项和记着的不一样就让跟着它的地方重取，app 标的已读站点收下后在这里减掉
public final class Unread {
    private let site: SiteClient
    private let sessionStore: SessionStore

    /// 当前账号记着的未读数，换了账号或退出时归零
    private(set) var counts = UnreadCounts()

    /// 私信那一项、回复和 @我那两项变了以后要做的事
    private let messageFollowers = Followers()
    private let commentFollowers = Followers()

    /// 上次知道未读数的时候：单独查过，或者读到了带着它的站点页面；从启动时算起
    private var learnedAt = ContinuousClock.now

    init(site: SiteClient, sessionStore: SessionStore) {
        self.site = site
        self.sessionStore = sessionStore
        sessionStore.followIdentity { [weak self] _ in self?.counts = UnreadCounts() }
    }

    /// app 显示期间运行：离上次知道未读数满 `unreadCheckInterval` 就查一次，所在的任务取消时停下
    public func watch() async {
        await SiteWork.run(.poll("未读数")) {
            while true {
                let wait = learnedAt + unreadCheckInterval - .now
                if wait > .zero {
                    do { try await Task.sleep(for: wait) } catch { return }
                } else {
                    await check()
                }
            }
        }
    }

    /// 向站点查一次，等跟着变了的那几项重取的列表都取完；没登录、登录已失效或者查不到时返回 false
    func sync() async -> Bool {
        guard await check() else { return false }
        await messageFollowers.settled()
        await commentFollowers.settled()
        return true
    }

    /// 站点页面带的当前账号的未读数
    func update(_ reported: UnreadCounts) {
        learnedAt = .now
        take(sessionStore.identity, reported)
    }

    /// 私信那一项（包括系统通知）变了就做 action，几件事按登记的先后做
    func followMessages(_ action: @escaping () async -> Void) {
        messageFollowers.add(action)
    }

    /// 回复或 @我变了就做 action，几件事按登记的先后做
    func followComments(_ action: @escaping () async -> Void) {
        commentFollowers.add(action)
    }

    /// 告诉站点看过了：在后台发 requests，站点都收下了、账号也没换，才调 accepted 改本机的列表，再在记着的数里减掉它返回的；没收下时什么都不变
    func reportViewed(_ requests: [SiteRequest], accepted: @escaping () -> UnreadCounts) {
        let owner = sessionStore.identity
        Task { [site] in
            do {
                try await SiteWork.run(.prefetch("告诉站点已读")) {
                    for request in requests { try NodeSeek.checkAccepted(await site.post(request)) }
                }
            } catch {
                Diagnostics.failed("告诉站点已读", error)
                return
            }
            guard owner == sessionStore.identity else { return }
            counts = counts.without(accepted())
        }
    }

    /// 站点说的 owner 的未读数：哪一项和记着的不一样，就让跟着那一项的地方去做；owner 已经不是现在的身份时不算数
    private func take(_ owner: Identity, _ reported: UnreadCounts) {
        guard owner == sessionStore.identity else { return }
        let before = counts
        counts = reported
        if reported.message != before.message { messageFollowers.changed() }
        if reported.reply != before.reply || reported.atMe != before.atMe { commentFollowers.changed() }
    }

    /// 向站点查一次，没登录或登录已失效时不查；查到时返回 true，查不到时等下次
    @discardableResult
    private func check() async -> Bool {
        learnedAt = .now
        guard sessionStore.user != nil else { return false }
        let owner = sessionStore.identity
        do {
            take(owner, try await site.read(NodeSeek.unreadUrl) { try NodeSeek.parseUnread($0) })
            return true
        } catch {
            if !(error is CancellationError) { Diagnostics.failed("查未读数", error) }
            return false
        }
    }
}

/// 一样东西变了以后要做的几件事：按登记的先后一件件做，正在做时又变了，做完再从头做一遍；能等到已经发生的变化都做完。每件事自己处理出错
private final class Followers {
    private var actions: [() async -> Void] = []

    /// 变了几次，和做完时已经变到第几次
    private var changes = 0
    private var done = 0
    private var running = false

    /// 在等的：等到做完第几次变化
    private var waiters: [(upTo: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func add(_ action: @escaping () async -> Void) {
        actions.append(action)
    }

    func changed() {
        changes += 1
        guard !running else { return }
        running = true
        Task { await run() }
    }

    /// 等到现在为止的变化都做完
    func settled() async {
        let upTo = changes
        guard done < upTo else { return }
        await withCheckedContinuation { waiters.append((upTo, $0)) }
    }

    private func run() async {
        while done < changes {
            let upTo = changes
            for action in actions { await action() }
            done = upTo
            let finished = waiters.filter { $0.upTo <= upTo }
            waiters.removeAll { $0.upTo <= upTo }
            finished.forEach { $0.continuation.resume() }
        }
        running = false
    }
}
