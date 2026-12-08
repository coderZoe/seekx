import Observation
import SeekXCore
import SeekXUI
import SwiftUI

private let bannerHeight: CGFloat = 36
private let bannerIcon: CGFloat = 16
private let bannerSpinner: CGFloat = 14
private let closeIcon: CGFloat = 16
private let closeSize: CGFloat = 36
/// 小叉看起来 36 见方，按的范围上下左右各多出一点
private let closeTapOutset: CGFloat = 6
/// 加载期间关闭的叉淡出、加载完淡入
private let closeFade = Animation.linear(duration: 0.15)

/// 只看楼主：从主楼看起，只留楼主的楼层，连着 `opSearchPages` 页没有楼主的楼层就先停下，等用户点"继续找"；关掉时回到打开前看的那一层
@Observable
final class OnlyOp {
    private(set) var on = false
    /// 刚打开或关掉，占位至少还要显示一会儿（`opSwitchTime`）
    private var holding = false
    /// 从哪一页往后算"连着几页没有楼主"：打开时从头算，点"继续找"后从那时取到的最后一页算
    private var searchedFrom = 0

    @ObservationIgnored private let feed: PostFeed
    @ObservationIgnored private var returnFloor: Int?
    @ObservationIgnored private var hold: Task<Void, Never>?

    init(feed: PostFeed) {
        self.feed = feed
    }

    /// 正在打开或关掉：主楼下面显示占位，至少 `opSwitchTime`；打开时还要等第 1 页取回来或者取失败
    var switching: Bool {
        holding || (on && feed.content.firstPage != NodeSeek.firstPage && feed.error == nil)
    }

    /// 往后连着 `opSearchPages` 页都没有楼主的楼层，先停下了
    var paused: Bool {
        let content = feed.content
        guard on, content.hasMoreAfter else { return false }
        let lastOpPage = content.comments.last { $0.author.isOp }.map { NodeSeek.pageOfFloor($0.floor) } ?? 0
        return content.lastPage - max(lastOpPage, searchedFrom) >= opSearchPages
    }

    /// 打开，floor 是现在看的那一层，关掉时回到那里
    func open(from floor: Int) {
        returnFloor = floor
        searchedFrom = 0
        on = true
        holdPlaceholder(then: nil)
        feed.showStart()
    }

    func close() {
        let floor = returnFloor
        returnFloor = nil
        on = false
        holdPlaceholder { [weak feed] in
            if let floor { feed?.jumpTo(floor) }
        }
    }

    /// 停下以后接着往后找 `opSearchPages` 页
    func searchOn() {
        searchedFrom = feed.content.lastPage
        feed.loadNext()
    }

    /// 占位至少显示 `opSwitchTime`，看得出在切换；then 在这之后做
    private func holdPlaceholder(then: (() -> Void)?) {
        hold?.cancel()
        holding = true
        hold = Task { [weak self] in
            do {
                try await Task.sleep(for: opSwitchTime)
            } catch {
                return
            }
            self?.holding = false
            then?()
        }
    }
}

/// 只看楼主时顶栏下面的一条提示，点右边的叉退出；打开和退出的加载期间前面的小人换成小转圈，叉淡出、点了没反应
struct OnlyOpBanner: View {
    let loading: Bool
    let onExit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if loading {
                    ArcSpinner(size: bannerSpinner)
                } else {
                    Image(icon: .personFilled).sized(bannerIcon)
                }
            }
            .frame(width: bannerIcon, height: bannerIcon)
            Text("只看楼主")
                .textStyle(.bodyMedium)
                .frame(maxWidth: .infinity, alignment: .leading)
            StripCloseButton(label: "退出只看楼主", action: onExit)
                .foregroundStyle(Theme.onSurfaceVariant)
                .opacity(loading ? 0 : 1)
                .animation(closeFade, value: loading)
                .disabled(loading)
        }
        .foregroundStyle(Theme.onFilterBanner)
        .frame(minHeight: bannerHeight)
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .background(Theme.filterBanner)
    }
}

/// 提示条右边的小叉：看起来 36 见方，按的范围往外多出一点；颜色跟着外面的字色
struct StripCloseButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(icon: .close)
                .sized(closeIcon)
                .frame(width: closeSize, height: closeSize)
                .contentShape(Rectangle().inset(by: -closeTapOutset))
        }
        .buttonStyle(.plainFade)
        .accessibilityLabel(label)
    }
}
