/// 等级进度：现在是 level 级、有 coin 个鸡腿；经验条从 start 级到 next 级，要从 from 个鸡腿攒到 to 个
public struct LevelProgress: Hashable, Sendable {
    public let level: Int
    public let start: Int
    public let next: Int
    public let from: Int
    public let to: Int
    public let coin: Int

    /// 进度条走了多少，从 0 到 1
    public var fraction: Double { min(max(Double(coin - from) / Double(to - from), 0), 1) }

    /// 升到 next 级还差多少鸡腿。已经是 next 级或更高、或者鸡腿已经够了时为 nil
    public var toNext: Int? { to - coin > 0 && level < next ? to - coin : nil }
}

/// 等级进度的规则，和网页的进度页一致：等级最多按 5 算，一级从 级数²×100 个鸡腿开始，到下一级的 (级数+1)²×100 为止
enum Levels {
    private static let cap = 5
    private static let step = 100

    static func progress(level: Int, coin: Int) -> LevelProgress {
        let start = min(level, cap)
        return LevelProgress(level: level, start: start, next: start + 1, from: threshold(start), to: threshold(start + 1), coin: coin)
    }

    private static func threshold(_ level: Int) -> Int { level * level * step }
}
