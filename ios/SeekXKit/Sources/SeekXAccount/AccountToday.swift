import SeekXCore
import SeekXUI
import SwiftUI

private let todayBone: CGFloat = 36
private let checkInRadius: CGFloat = 10

/// 今天的四项，只有字，放在我的信息下面：签到、发帖得鸡腿、评论得鸡腿、免费投喂；拿到的数照常、"/上限"小一号淡一些，签过了是绿色的"+N"。
/// progress 为 nil 时还没取到，reachable 为 false 时登录已失效、取不到；签到那一格点了进签到页
struct TodayRow: View {
    let progress: TodayProgress?
    let loading: Bool
    let reachable: Bool
    let onOpenCheckIn: () -> Void

    var body: some View {
        Skeleton(active: loading) {
            HStack(spacing: 12) {
                Button(action: onOpenCheckIn) { checkIn }
                    .buttonStyle(.plainFade)
                    .accessibilityHint("打开签到页")
                TodayCell("发帖得鸡腿") { gauge(progress.map { ($0.postCoins, $0.maxPostCoins) }) }
                TodayCell("评论得鸡腿") { gauge(progress.map { ($0.commentCoins, $0.maxCommentCoins) }) }
                TodayCell("免费投喂") { gauge(progress.map { ($0.freeLikes.used, $0.freeLikes.max) }) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 16)
            .pageWidth()
        }
    }

    /// 签到那一格：签过了是绿色的"+N 已签到"；没签时是签到按钮的样子
    @ViewBuilder
    private var checkIn: some View {
        if let progress {
            if let gain = progress.checkIn {
                TodayCell("已签到") {
                    Text(verbatim: "+\(gain)").textStyle(.titleSmall).fontWeight(.semibold).foregroundStyle(Theme.gained)
                }
            } else {
                TodayCell(NodeSeek.checkInUnsigned) {
                    Text("签到")
                        .textStyle(.labelMedium)
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.onPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                        .background(Theme.primary, in: RoundedRectangle(cornerRadius: checkInRadius))
                }
            }
        } else {
            TodayCell("签到") { gauge(nil) }
        }
    }

    /// "已经拿了几个/上限"，为 nil 时还没取到画成灰块，登录已失效取不到写"—"
    @ViewBuilder
    private func gauge(_ value: (done: Int, max: Int)?) -> some View {
        if let value {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(verbatim: "\(value.done)").textStyle(.titleSmall).fontWeight(.semibold).foregroundStyle(Theme.onSurface)
                Text(verbatim: "/\(value.max)").textStyle(.labelMedium).foregroundStyle(Theme.outline)
            }
        } else if reachable {
            TextBone(.titleSmall).frame(width: todayBone)
        } else {
            Text(verbatim: "—").textStyle(.titleSmall).fontWeight(.semibold).foregroundStyle(Theme.outline)
        }
    }
}

/// 今天四项的一格：上面是数，下面是名字；四格一样宽
private struct TodayCell<Value: View>: View {
    let label: String
    @ViewBuilder let value: Value

    init(_ label: String, @ViewBuilder value: () -> Value) {
        self.label = label
        self.value = value()
    }

    var body: some View {
        VStack(spacing: 0) {
            value
            Text(label)
                .textStyle(.bodySmall)
                .foregroundStyle(Theme.onSurfaceVariant)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
