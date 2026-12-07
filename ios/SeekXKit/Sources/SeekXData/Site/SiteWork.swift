import Foundation

/// 站点请求是为什么事发的：放在任务的上下文里（`SiteWork.run`），里面一路调用到的请求都照它；名额紧张时按 kind 排先后，同一类里按 name 轮流。
/// 没标明的请求算用户在等的
public struct SiteWork: Sendable {
    /// 按先后排：用户在等的最先，定时查的最后
    enum Kind: Int, CaseIterable, Sendable {
        case interactive, prefetch, poll
    }

    let kind: Kind
    let name: String

    /// 用户还没在等、提前取好的
    public static func prefetch(_ name: String) -> SiteWork { SiteWork(kind: .prefetch, name: name) }

    /// 每隔一会儿查一次的，要写成查完再等的循环
    public static func poll(_ name: String) -> SiteWork { SiteWork(kind: .poll, name: name) }

    /// 用户在等、一下子会有一批的，单独算一件事，和别的用户在等的轮流
    static func interactive(_ name: String) -> SiteWork { SiteWork(kind: .interactive, name: name) }

    /// 现在这段工作是为什么事，没标明时算用户在等的
    @TaskLocal static var current = SiteWork(kind: .interactive, name: "用户在等的")

    /// 把 body 里发的站点请求都算成 work
    public static func run<T>(_ work: SiteWork, _ body: () async throws -> T) async rethrows -> T {
        try await $current.withValue(work, operation: body)
    }
}
