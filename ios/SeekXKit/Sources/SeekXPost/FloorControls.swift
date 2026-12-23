import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 底部的楼层胶囊和回复按钮离屏幕底边（避开系统的横条）多远，回复按钮离右边也是这么远
private let controlMargin: CGFloat = 16
/// 右下角回复按钮的大小、圆角、阴影和图标大小
private let replyButtonSize: CGFloat = 46
private let replyButtonCorner: CGFloat = 16
private let replyButtonElevation: CGFloat = 6
private let replyIconSize: CGFloat = 20
/// 楼层胶囊和两边的回复按钮（另一边空出一样宽，胶囊留在正中）之间至少空多少
private let controlGap: CGFloat = 8

/// 浮在列表底部的：正中是楼层胶囊，onCompose 不为 nil 时右下角是回复按钮，左边空出一样宽，胶囊留在正中
struct FloorControls: View {
    let feed: PostFeed
    let onlyOp: OnlyOp
    let shown: ShownFloor
    let onCompose: (() -> Void)?

    var body: some View {
        HStack(alignment: .bottom, spacing: controlGap) {
            if onCompose != nil {
                Color.clear.frame(width: replyButtonSize, height: 0)
            }
            FloorPills(feed: feed, onlyOp: onlyOp, shown: shown)
                .frame(maxWidth: .infinity)
            if let onCompose {
                ReplyButton(action: onCompose)
            }
        }
        .padding(.horizontal, onCompose == nil ? 0 : controlMargin)
        .padding(.bottom, controlMargin)
    }
}

/// 右下角的回复按钮：圆角方块，浅底带阴影，按下时变淡
private struct ReplyButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(icon: .reply)
                .sized(replyIconSize)
                .foregroundStyle(Theme.primary)
                .frame(width: replyButtonSize, height: replyButtonSize)
                .background(Theme.primaryContainer, in: RoundedRectangle(cornerRadius: replyButtonCorner))
                .elevation(replyButtonElevation)
                .contentShape(RoundedRectangle(cornerRadius: replyButtonCorner))
        }
        .buttonStyle(.fade)
        .accessibilityLabel("回复帖子")
    }
}

/// 底部正中的楼层胶囊：正在取跳转目标所在的页时写正在跳到第几层，下面是看到的楼层和总楼层，点了选要跳到哪一层；只看楼主时不能跳
private struct FloorPills: View {
    @ObservedObject var feed: PostFeed
    @ObservedObject var onlyOp: OnlyOp
    @ObservedObject var shown: ShownFloor
    @State private var choosing = false

    var body: some View {
        let shown = shown.floor
        let total = feed.content.floorCount
        VStack(spacing: 8) {
            if let pending = feed.pendingFloor {
                Pill("正在跳到 #\(pending)…", enabled: false) {}
            }
            Pill(total.map { "\(shown) / \($0)" } ?? "#\(shown)", enabled: !onlyOp.on) { choosing = true }
                .accessibilityLabel(total.map { "看到第 \(shown) 层，共 \($0) 层" } ?? "看到第 \(shown) 层")
                .accessibilityHint(onlyOp.on ? "" : "选择要跳到的楼层")
        }
        .modal(isPresented: $choosing) {
            FloorPicker(shown: shown, total: total ?? NodeSeek.lastFloorOfPage(feed.content.pageCount)) { feed.jumpTo($0) }
        }
    }
}

/// 浮在列表上的小胶囊：主色的字、浅底带阴影，按下时变淡；enabled 为 false 时点了没反应
private struct Pill: View {
    let text: String
    let enabled: Bool
    let action: () -> Void

    init(_ text: String, enabled: Bool, action: @escaping () -> Void) {
        self.text = text
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(verbatim: text)
                .textStyle(.labelLarge)
                .foregroundStyle(Theme.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Theme.surfaceContainerHighest, in: Capsule())
                .elevation(4)
                .minimumTapTarget()
        }
        .buttonStyle(.fade)
        .disabled(!enabled)
    }
}

/// 选要跳到哪一层：拖滑块，标题跟着写跳到第几层
private struct FloorPicker: View {
    let total: Int
    let onJump: (Int) -> Void
    @State private var floor: Double

    init(shown: Int, total: Int, onJump: @escaping (Int) -> Void) {
        self.total = total
        self.onJump = onJump
        _floor = State(initialValue: Double(min(shown, total)))
    }

    var body: some View {
        let target = Int(floor.rounded())
        AlertDialog(title: "跳到 #\(target)", actions: [DialogAction("取消"), DialogAction("跳转") { onJump(target) }]) {
            ValueSlider(value: $floor, in: 0...Double(max(total, 1))) { "第 \(Int($0.rounded())) 层" }
        }
    }
}
