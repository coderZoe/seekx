import Combine
import SeekXData
import SeekXUI
import SwiftUI

/// "我"页的数据：每次页面出现时悄悄重新取自己的资料和今天的进度，下拉时等取完；出错原因提示在底部标签共用的 toasts 里。
/// 登录着时顺带在后台取一遍首页显示的版块，通用设置页打开就有
final class AccountModel: ObservableObject {
    /// 正在取今天的进度
    @Published private(set) var todayLoading = false

    /// 正在用记住的密码自动重新登录当前账号
    @Published private(set) var relogging = false

    /// 本机缓存占多少字节，还没算出来时为 nil
    @Published private(set) var cacheBytes: Int?

    private let forum: Forum
    private let toasts: ToastState
    private var info: Task<Void, Never>?
    private var today: Task<Void, Never>?
    private var cacheWork: Task<Void, Never>?

    init(forum: Forum, toasts: ToastState) {
        self.forum = forum
        self.toasts = toasts
    }

    /// 取我的资料和今天的进度，上一次没取完的不要了；登录已失效时只取资料（谁都能看），今天的进度要登录才取得到
    func load(_ uid: Int) {
        info?.cancel()
        today?.cancel()
        info = Task { [weak self, members = forum.members] in
            do {
                try await members.load(uid)
            } catch {
                self?.failed(error)
            }
        }
        guard forum.sessionStore.session.user != nil else { return }
        Task { [homeSections = forum.homeSections] in
            await SiteWork.run(.prefetch("首页版块")) { await homeSections.refresh() }
        }
        todayLoading = true
        today = Task { [weak self, attendance = forum.attendance] in
            do {
                try await attendance.refreshToday()
            } catch {
                self?.failed(error)
            }
            if !Task.isCancelled { self?.todayLoading = false }
        }
    }

    /// 下拉刷新：重新取，两样都取完才返回
    func refresh(_ uid: Int) async {
        load(uid)
        await info?.value
        await today?.value
    }

    /// 算一遍本机缓存占多少，页面出现时调用
    func measureCache() {
        cacheWork?.cancel()
        cacheWork = Task { [weak self, cache = forum.cache] in
            let bytes = await cache.bytes()
            if !Task.isCancelled { self?.cacheBytes = bytes }
        }
    }

    /// 清空缓存，清完一点都不占。不再算一遍：系统的图片缓存在后台删，马上去算还是删之前的数
    func clearCache() {
        cacheWork?.cancel()
        forum.cache.clear()
        cacheBytes = 0
    }

    /// 当前账号登录已失效时重新登录：和切换账号一样先用记住的密码自动登录，登录不了时调 onNeedsLogin（参数是要告诉用户的原因）
    func relogin(_ uid: Int, onNeedsLogin: @escaping (String?) -> Void) {
        guard !relogging else { return }
        relogging = true
        Task { [weak self, login = forum.login] in
            let result = await login.switchTo(uid)
            self?.relogging = false
            if case .needsLogin(let note) = result { onNeedsLogin(note) }
        }
    }

    private func failed(_ error: Error) {
        if !(error is CancellationError) { toasts.show(.failed(error.userMessage)) }
    }
}
