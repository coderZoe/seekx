/// 用户在页面上要站点做的事（表态、收藏这类）：出的错交给 onError，通常是弹一句提示。
/// 是用户自己要做的，页面关掉时已经发出的照样做完
public struct Work {
    private let onError: (Error) -> Void

    public init(onError: @escaping (Error) -> Void) {
        self.onError = onError
    }

    /// 开始做一件，和正在做的别的事同时做
    public func launch(_ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await work()
            } catch {
                if !Task.isCancelled { onError(error) }
            }
        }
    }
}
