import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let alertRadius: CGFloat = 12
private let alertIcon: CGFloat = 16
private let closeIcon: CGFloat = 16
private let closeSize: CGFloat = 36

/// 一楼正文下面的交易风险提醒，照网页：内容第一次取到后按楼主现在的等级查一次，关掉以后这次打开不再显示
@Observable
final class PostRiskAlert {
    /// 要显示的提醒，不用提醒或者关掉了时为 nil
    private(set) var text: String?

    @ObservationIgnored private let levels: MemberLevels
    @ObservationIgnored private var checked = false

    init(levels: MemberLevels) {
        self.levels = levels
    }

    /// 内容取到了：这个分区要看楼主等级时查一次
    func check(_ content: PostContent) {
        guard !checked, content.loaded else { return }
        checked = true
        guard let uid = content.op?.uid, NodeSeek.checksOpLevel(content.category) else { return }
        let category = content.category
        Task { [weak self, levels] in
            guard let level = await levels.fresh(uid) else { return }
            self?.text = NodeSeek.postRiskAlert(category: category, opLevel: level)
        }
    }

    func dismiss() {
        text = nil
    }
}

/// 交易风险提醒：浅黄底，左边一个警告图标，中间是网页上的原话，右边的叉关掉
struct RiskAlertCard: View {
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(icon: .warningFilled).sized(alertIcon).padding(.top, 12)
            Text(text)
                .textStyle(.bodySmall)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            PlainIconButton("关闭提醒", size: closeSize, action: onDismiss) { Image(icon: .close).sized(closeIcon) }
                .frame(maxHeight: .infinity)
        }
        .foregroundStyle(Theme.onCautionTile)
        .padding(.leading, 12)
        .padding(.trailing, 2)
        .background(Theme.cautionTile, in: RoundedRectangle(cornerRadius: alertRadius))
        .padding(.top, 12)
    }
}
