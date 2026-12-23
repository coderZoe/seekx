import Combine
import SeekXCore
import SeekXUI
import SwiftUI

/// 抽奖信息的表单，照网页抽奖页的"抽奖信息"：主题帖ID、开奖时间（毫秒）、奖品数目、起始楼层、楼层去重；和网页一样开奖时间默认现在、起始楼层 1、勾上楼层去重；
/// problem 是上次生成没过检查时网页的原话
public final class LotteryForm: ObservableObject {
    @Published public var post: String
    @Published public var revealTime: Int
    @Published public var count = ""
    @Published public var start = "1"
    @Published public var removeDuplicated = true
    @Published public private(set) var problem: String?
    /// 开奖时间的滚轮开着
    @Published var picking = false

    /// postId 是先填好的主题帖ID，没有时空着
    public init(postId: Int?) {
        post = postId.map(String.init) ?? ""
        revealTime = Int(Date.now.timeIntervalSince1970 * 1000)
    }

    /// 照网页点"生成链接"时的检查：填好了返回这次抽奖，没填好时记下原因、返回 nil
    public func generate() -> LotteryDraw? {
        problem = NodeSeek.lotteryProblem(post: post, count: count, start: start)
        return NodeSeek.lotteryDraw(post: post, revealTime: revealTime, count: count, start: start, removeDuplicated: removeDuplicated)
    }
}

/// 抽奖信息的几项，排在能滚动的表单里，最后是没过检查的原因；开奖时间点了打开滚轮
public struct LotteryFields: View {
    @ObservedObject private var form: LotteryForm

    public init(form: LotteryForm) {
        self.form = form
    }

    public var body: some View {
        SectionLabel("主题帖ID")
        FormField(text: $form.post).keyboardType(.numberPad)
        SectionLabel("开奖时间")
        FieldBox(action: { form.picking = true }) {
            Text(NodeSeek.lotteryTimeText(form.revealTime)).textStyle(.bodyLarge).frame(maxWidth: .infinity, alignment: .leading)
            Image(icon: .dateRange).sized(24).foregroundStyle(Theme.onSurfaceVariant)
        }
        .accessibilityHint("选择开奖时间")
        .modal(isPresented: $form.picking) {
            DateTimePanel(title: "开奖时间", initial: Date(timeIntervalSince1970: TimeInterval(form.revealTime) / 1000)) { chosen in
                form.revealTime = Int(chosen.timeIntervalSince1970 * 1000)
            }
        }
        SectionLabel("奖品数目")
        FormField(text: $form.count).keyboardType(.numberPad)
        SectionLabel("起始楼层")
        FormField(text: $form.start).keyboardType(.numberPad)
        FormSwitch("楼层去重", isOn: $form.removeDuplicated)
        if let problem = form.problem {
            Text(problem).textStyle(.bodyMedium).foregroundStyle(Theme.destructive)
        }
    }
}
