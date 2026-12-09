import SwiftUI

private let tagMaxWidth: CGFloat = 150
private let tagEdge: CGFloat = 8
private let tagGap: CGFloat = 4
private let tagInnerGap: CGFloat = 4
private let tagVertical: CGFloat = 3
private let tagAvatar: CGFloat = 18
private let tagIcon: CGFloat = 14

/// 回复标签里的一段：被回复的人（uid 不知道时为 nil）在第 floor 层
public struct ReplyTo: Hashable, Sendable {
    public let uid: Int?
    public let floor: Int

    public init(uid: Int?, floor: Int) {
        self.uid = uid
        self.floor = floor
    }
}

/// 回复标签：回复箭头，后面每个被回复的人一段，头像和 #楼层；最宽 `tagMaxWidth`，段多了在标签里左右滑；onOpen 不为 nil 时每段能点，跳到那一层
public struct ReplyTag: View {
    private let replies: [ReplyTo]
    private let onOpen: ((Int) -> Void)?

    public init(_ replies: [ReplyTo], onOpen: ((Int) -> Void)? = nil) {
        self.replies = replies
        self.onOpen = onOpen
    }

    public var body: some View {
        CappedWidth(maxWidth: tagMaxWidth) {
            ScrollView(.horizontal) { segments }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
        .background(Theme.chipFill(Theme.primary), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.chipBorder(Theme.primary), lineWidth: 1))
        .clipShape(Capsule())
    }

    private var segments: some View {
        HStack(spacing: 0) {
            ForEach(Array(replies.enumerated()), id: \.offset) { index, reply in
                segment(reply, first: index == 0, last: index == replies.count - 1)
            }
        }
    }

    @ViewBuilder
    private func segment(_ reply: ReplyTo, first: Bool, last: Bool) -> some View {
        let label = HStack(spacing: tagInnerGap) {
            if first { Image(icon: .reply).sized(tagIcon).foregroundStyle(Theme.primary) }
            Avatar(uid: reply.uid, size: tagAvatar)
            Text(verbatim: "#\(reply.floor)").textStyle(.labelMedium).foregroundStyle(Theme.primary).lineLimit(1).fixedSize()
        }
        .padding(.leading, first ? tagEdge : tagGap)
        .padding(.trailing, last ? tagEdge : tagGap)
        .padding(.vertical, tagVertical)
        if let onOpen {
            Button { onOpen(reply.floor) } label: { label }
                .buttonStyle(.plainFade)
                .accessibilityLabel("回复 #\(reply.floor)")
        } else {
            label
        }
    }
}

/// 按里面内容的宽度排，最宽到 maxWidth，再窄也不超过给的宽度
private struct CappedWidth: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let width = min(content.sizeThatFits(.unspecified).width, maxWidth, proposal.width ?? .infinity)
        return CGSize(width: width, height: content.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
