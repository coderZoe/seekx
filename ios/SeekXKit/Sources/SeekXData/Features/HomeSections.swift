@_spi(SiteAccess) import SeekXCore
import Observation

private let loginMessage = "登录后才能选首页显示的版块"

/// 首页显示的版块知道没有
public enum ChosenSections: Equatable, Sendable {
    /// 还不知道：还没取过，或者正在取
    case unknown
    /// 没取到，原因是给用户看的话
    case failed(String)
    /// 能选的分区和现在显不显示
    case known([HomeSection])

    /// 照改的样子记下一个分区显不显示，还不知道时不记
    fileprivate func with(_ category: String, shown: Bool) -> ChosenSections {
        guard case .known(let sections) = self else { return self }
        return .known(sections.map { $0.category.key == category ? HomeSection(category: $0.category, shown: shown) : $0 })
    }
}

/// 自定义首页版块，照网页设置页的同名一栏：站点允许自己选的分区在不在首页"全部"里显示，存在站点上，拨一下开关就发一次。
/// 取到的放在内存里，属于登录的账号：进"我"页时 `refresh` 一遍，通用设置页直接用；改的时候先照改的样子记下，发完再 `refresh`
@Observable
public final class HomeSections {
    /// 首页显示的版块，只放在内存里，换了账号或退出时回到还不知道
    public private(set) var sections: ChosenSections = .unknown

    @ObservationIgnored private let site: SiteClient
    @ObservationIgnored private let categories: Categories
    @ObservationIgnored private let sessionStore: SessionStore
    @ObservationIgnored private let loading = AsyncLock()
    @ObservationIgnored private let changed = Signal()

    init(site: SiteClient, categories: Categories, sessionStore: SessionStore) {
        self.site = site
        self.categories = categories
        self.sessionStore = sessionStore
        sessionStore.followIdentity { [weak self] _ in self?.sections = .unknown }
    }

    /// 改成功一次就来一次，首页"全部"收到后从头取
    public func changes() -> AsyncStream<Void> {
        changed.events()
    }

    /// 向站点查一次，结果写进内存：进"我"页时、改完以后、取不到点重试时调用；取不到时已知的照旧，还不知道时记成 `.failed`
    public func refresh() async {
        await loading.lock()
        defer { loading.unlock() }
        await fetch()
    }

    /// 内存里还没有时查一次，进通用设置页时调用
    public func ensure() async {
        await loading.lock()
        defer { loading.unlock() }
        if case .known = sections { return }
        await fetch()
    }

    /// 让分区 category 在首页显示或不显示：先照改的样子记下，站点拒绝时改回去并抛出 `SiteRefusal`；发完不管成没成都照网页重新查一遍
    public func set(_ category: String, shown: Bool) async throws {
        _ = try sessionStore.requireUser(loginMessage)
        let owner = sessionStore.identity
        sections = sections.with(category, shown: shown)
        do {
            try NodeSeek.checkHomeSectionSaved(try await site.post(NodeSeek.homeSectionRequest(category: category, shown: shown)))
            changed.send()
        } catch {
            if owner == sessionStore.identity { sections = sections.with(category, shown: !shown) }
            await refresh()
            throw error
        }
        await refresh()
    }

    private func fetch() async {
        let owner = sessionStore.identity
        if case .failed = sections { sections = .unknown }
        let next: ChosenSections
        do {
            _ = try sessionStore.requireUser(loginMessage)
            try await categories.ensureKnown()
            let known = categories.all
            next = .known(try await site.read(NodeSeek.homeSectionsUrl) { try NodeSeek.parseHomeSections($0, categories: known) })
        } catch is CancellationError {
            return
        } catch {
            Diagnostics.failed("取首页显示的版块", error)
            next = .failed(error.userMessage)
        }
        guard owner == sessionStore.identity else { return }
        if case .failed = next, case .known = sections { return }
        sections = next
    }
}
