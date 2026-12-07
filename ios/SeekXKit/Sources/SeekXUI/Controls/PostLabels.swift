import SeekXCore
import SwiftUI

private let postIconSize: CGFloat = 14
private let markIconSize: CGFloat = 12

/// 说明内容出自哪个帖子：文档小图标加标题，灰色小字一行，标题原样显示；帖子有阅读权限时后面跟 `ReadLimitTag`
public struct PostTitleLabel: View {
    private let title: String
    private let readLimit: ReadLimit?

    public init(_ title: String, readLimit: ReadLimit? = nil) {
        self.title = title
        self.readLimit = readLimit
    }

    public var body: some View {
        HStack(spacing: 0) {
            Image(icon: .post).sized(postIconSize).foregroundStyle(Theme.outline).accessibilityLabel("帖子")
            Text(title)
                .textStyle(.bodySmall)
                .foregroundStyle(Theme.onSurfaceVariant)
                .lineLimit(1)
                .padding(.leading, 5)
            if let readLimit {
                ReadLimitTag(readLimit).padding(.leading, 6).fixedSize()
            }
        }
    }
}

/// 帖子的精品、只读、阅读等级，按这个顺序排成几个小标签，放进调用处的那一行，没有的不画；要一个个去掉时分开用 `AwardTag`、`ReadOnlyTag`、`ReadLimitTag`
public struct PostMarks: View {
    private let award: Bool
    private let locked: Bool
    private let readLimit: ReadLimit?

    public init(award: Bool, locked: Bool, readLimit: ReadLimit?) {
        self.award = award
        self.locked = locked
        self.readLimit = readLimit
    }

    public var body: some View {
        if award { AwardTag() }
        if locked { ReadOnlyTag() }
        if let readLimit { ReadLimitTag(readLimit) }
    }
}

/// 精品：金色淡底配金色钻石
public struct AwardTag: View {
    public init() {}

    public var body: some View {
        MarkLabel(text: "精品", color: Theme.onAwardTile, icon: .diamond, iconTint: Theme.awardIcon)
            .tagBackground(Theme.awardTile, size: .regular)
    }
}

/// 只读：照网页是红字红框，不填底色
public struct ReadOnlyTag: View {
    public init() {}

    public var body: some View {
        MarkLabel(text: "只读", color: Theme.readOnlyMark)
            .tagOutline(Theme.readOnlyMark, size: .regular)
    }
}

/// 帖子要多少级才能看：红色淡底配锁，一直是红色，要求的等级写成"Lv N"，只有作者能看的写"私有"，和网页一样
public struct ReadLimitTag: View {
    private let readLimit: ReadLimit

    public init(_ readLimit: ReadLimit) {
        self.readLimit = readLimit
    }

    public var body: some View {
        let text = switch readLimit {
        case .level(let level): "Lv \(level)"
        case .private: "私有"
        }
        MarkLabel(text: text, color: Theme.onReadLimitTile, icon: .lock)
            .tagBackground(Theme.readLimitTile, size: .regular)
    }
}

/// 一个标记里面：和分区标签一样大的字，前面可以有一个小图标
private struct MarkLabel: View {
    let text: String
    let color: ThemeColor
    var icon: Icon?
    var iconTint: ThemeColor?

    var body: some View {
        HStack(spacing: 2) {
            if let icon {
                Image(icon: icon).sized(markIconSize).foregroundStyle(iconTint ?? color)
            }
            Text(text).textStyle(TagSize.regular.textStyle).foregroundStyle(color).lineLimit(1)
        }
    }
}
