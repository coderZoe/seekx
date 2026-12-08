import SeekXCore
import SwiftUI

private let cardRadius: CGFloat = 12
private let payeeAvatar: CGFloat = 34
private let stardustIcon: CGFloat = 15
nonisolated private let codeGap: CGFloat = 10
nonisolated private let codeLineGap: CGFloat = 4
nonisolated private let tagGap: CGFloat = 6
nonisolated private let stackGap: CGFloat = 8

/// 正文里的收款码：细线上面是收款码自带的内容（头像、"付款 N 星辰"、一行备注、Ref ID、一次性的标签），细线下面是查站点得来的付款情况。
/// statsShown 为 false 时没有下面那一条，为 true 而 stats 还没有时先占好位置；onPay 为 nil 时没有"付款"按钮
public struct ReceiveCard: View {
    private let code: ReceiveCode
    private let stats: ReceiveStats?
    private let statsShown: Bool
    private let onPay: (() -> Void)?

    public init(code: ReceiveCode, stats: ReceiveStats?, statsShown: Bool, onPay: (() -> Void)?) {
        self.code = code
        self.stats = stats
        self.statsShown = statsShown
        self.onPay = onPay
    }

    public var body: some View {
        VStack(spacing: 0) {
            CodeLayout(hasTag: code.onetime, hasPay: onPay != nil) {
                Avatar(uid: code.memberId, size: payeeAvatar)
                HStack(spacing: 0) {
                    Text("付款 ").textStyle(.bodyLarge)
                    Text(verbatim: "\(code.amount) 星辰").textStyle(.bodyLarge).fontWeight(.bold)
                    Image(icon: .stardust).sized(stardustIcon).foregroundStyle(Theme.primary).padding(.leading, 4)
                }
                .foregroundStyle(Theme.onSurface)
                .lineLimit(1)
                Text(code.description)
                    .textStyle(.bodyMedium)
                    .foregroundStyle(Theme.onSurface)
                    .lineLimit(1)
                Text(verbatim: "Ref ID \(code.refId)")
                    .textStyle(.labelSmall)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .lineLimit(1)
                if code.onetime {
                    Tag("一次性", color: Theme.onPrimaryContainer, background: Theme.primaryContainer, size: .compact)
                }
                if let onPay {
                    // 一行排时按本来大小，竖着排时占满一行
                    CapsuleButton("付款", size: .small, look: .solid, fills: true, action: onPay)
                }
            }
            .compactTapTargets()
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            if statsShown {
                Rectangle().fill(Theme.hairline).frame(height: 1)
                Text(stats.map(Self.statsText) ?? " ")
                    .textStyle(.bodySmall)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.surfaceContainerLow, in: RoundedRectangle(cornerRadius: cardRadius))
    }

    /// 网页卡片下面那句话，星辰的表情写成"星辰"两字；哪一项没查到就不写那一项，和网页一样
    private static func statsText(_ stats: ReceiveStats) -> String {
        let paid = switch stats.paid {
        case true?: "你已付款，"
        case false?: "你未付款，"
        case nil: ""
        }
        let total = stats.received.map { "共计 \($0.count) 用户付款，共收到 \($0.stardust) 星辰" } ?? ""
        return paid + total
    }
}

/// 收款码自带的那部分：头像，"付款 N 星辰"和备注，右边 Ref ID 在上、一次性标签和付款按钮并排在下；
/// 头像、"付款 N 星辰"和右边那栏排不进一行时（字大）竖着排：Ref ID 和一次性标签排到备注下面，付款按钮单独占满一行；备注只占剩下的宽度，太长省略。
/// 子视图依次是头像、数额、备注、Ref ID，hasTag 时接着一次性标签，hasPay 时最后是付款按钮
private struct CodeLayout: Layout {
    let hasTag: Bool
    let hasPay: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? 0, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, frame) in arrange(width: bounds.width, subviews).frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }

    /// 各部分的位置，和子视图同样的先后
    private func arrange(width: CGFloat, _ subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        let avatar = subviews[0].sizeThatFits(.unspecified)
        let amountPart = subviews[1]
        let descriptionPart = subviews[2]
        let refPart = subviews[3]
        let tagPart = hasTag ? subviews[4] : nil
        let payPart = hasPay ? subviews[hasTag ? 5 : 4] : nil
        let ideal = { (part: LayoutSubview?) in part?.sizeThatFits(.unspecified) ?? .zero }
        let actions = [tagPart, payPart].compactMap { $0 }
        let actionsWidth = actions.map { ideal($0).width }.reduce(0, +) + tagGap * CGFloat(max(actions.count - 1, 0))
        let sideWidth = max(ideal(refPart).width, actionsWidth)
        let inline = avatar.width + codeGap + ideal(amountPart).width + codeGap + sideWidth <= width
        let middleWidth = max(inline ? width - avatar.width - codeGap * 2 - sideWidth : width - avatar.width - codeGap, 0)
        let amount = amountPart.sizeThatFits(ProposedViewSize(width: middleWidth, height: nil))
        let description = descriptionPart.sizeThatFits(ProposedViewSize(width: middleWidth, height: nil))
        let tag = ideal(tagPart)
        let tagSpace = tagPart == nil ? 0 : tag.width + tagGap
        let ref = refPart.sizeThatFits(ProposedViewSize(width: inline ? sideWidth : max(middleWidth - tagSpace, 0), height: nil))
        let pay = payPart.map { $0.sizeThatFits(inline ? .unspecified : ProposedViewSize(width: width, height: nil)) } ?? .zero
        let middleX = avatar.width + codeGap
        var frames: [CGRect] = []
        let height: CGFloat
        if inline {
            let middleHeight = amount.height + description.height
            let topHeight = max(avatar.height, middleHeight)
            let actionsHeight = max(tag.height, pay.height)
            let sideHeight = ref.height + (actionsHeight > 0 ? codeLineGap + actionsHeight : 0)
            height = max(topHeight, sideHeight)
            let top = (height - topHeight) / 2
            let middleY = top + (topHeight - middleHeight) / 2
            let sideY = (height - sideHeight) / 2
            let actionsY = sideY + ref.height + codeLineGap
            let payX = width - pay.width
            frames = [
                CGRect(origin: CGPoint(x: 0, y: top + (topHeight - avatar.height) / 2), size: avatar),
                CGRect(origin: CGPoint(x: middleX, y: middleY), size: amount),
                CGRect(origin: CGPoint(x: middleX, y: middleY + amount.height), size: description),
                CGRect(origin: CGPoint(x: width - ref.width, y: sideY), size: ref),
            ]
            if tagPart != nil {
                let right = payPart == nil ? width : payX - tagGap
                frames.append(CGRect(origin: CGPoint(x: right - tag.width, y: actionsY + (actionsHeight - tag.height) / 2), size: tag))
            }
            if payPart != nil {
                frames.append(CGRect(origin: CGPoint(x: payX, y: actionsY + (actionsHeight - pay.height) / 2), size: pay))
            }
        } else {
            let metaHeight = max(ref.height, tag.height)
            let middleHeight = amount.height + description.height + metaHeight
            let topHeight = max(avatar.height, middleHeight)
            let payY = topHeight + stackGap
            height = payPart == nil ? topHeight : payY + pay.height
            let middleY = (topHeight - middleHeight) / 2
            let metaY = middleY + amount.height + description.height
            frames = [
                CGRect(origin: CGPoint(x: 0, y: (topHeight - avatar.height) / 2), size: avatar),
                CGRect(origin: CGPoint(x: middleX, y: middleY), size: amount),
                CGRect(origin: CGPoint(x: middleX, y: middleY + amount.height), size: description),
                CGRect(origin: CGPoint(x: middleX, y: metaY + (metaHeight - ref.height) / 2), size: ref),
            ]
            if tagPart != nil {
                frames.append(CGRect(origin: CGPoint(x: middleX + ref.width + tagGap, y: metaY + (metaHeight - tag.height) / 2), size: tag))
            }
            if payPart != nil {
                frames.append(CGRect(origin: CGPoint(x: 0, y: payY), size: pay))
            }
        }
        return (CGSize(width: width, height: height), frames)
    }
}
