import SwiftUI

/// 长按弹出的那排按钮里的一项
public struct TextMenuAction: Identifiable {
    public let id = UUID()
    let label: String
    let action: () -> Void

    public init(_ label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }
}

/// 点一下时按下效果的形状，紧贴着内容，圆角小一些不切到字
private let pressRadius: CGFloat = 4

/// 按钮条和长按的那一块隔开多远；放到下面时多让出拖动把手的高度，和选字时的按钮条一样
nonisolated private let barGap: CGFloat = 10
nonisolated private let handleRoom: CGFloat = 24

/// 按钮条离窗口左右边最近多远
nonisolated private let barMargin: CGFloat = 12

/// 按钮条和 Android 一样是一下子出现、一下子收起的
private let barMotion = Animation.linear(duration: 0)

/// 长按弹出一排操作的一块，照 QQ 资料页长按名字：长按时轻震一下，正上方弹出一排按钮，这一块本身不变色，点了一项、点别处都收起；
/// onTap 不为 nil 时点一下做它，按下效果的圆角是 cornerRadius（不给时贴着字）；actions 为空时长按没反应；读屏时整块是一项，longPressLabel 是读屏念的长按做什么
public struct LongPressMenu<Content: View>: View {
    private let actions: [TextMenuAction]
    private let longPressLabel: String
    private let cornerRadius: CGFloat
    private let onTap: (() -> Void)?
    private let content: Content
    @State private var shown = false
    @State private var pressing = false
    @State private var bounds = CGRect.zero

    public init(actions: [TextMenuAction], longPressLabel: String, cornerRadius: CGFloat? = nil, onTap: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.actions = actions
        self.longPressLabel = longPressLabel
        self.cornerRadius = cornerRadius ?? pressRadius
        self.onTap = onTap
        self.content = content()
    }

    public var body: some View {
        // 在这里读出位置交给盖层：盖层的内容是事先交给系统全屏盖层的，在里面才读，拿到的可能是量到之前的旧值
        let bounds = bounds
        return content
            .accessibilityElement(children: .combine)
            .overlay {
                Rectangle()
                    .fill(.foreground.opacity(0.08))
                    .opacity(pressing && onTap != nil ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { self.bounds = $0 }
            .onTapGesture { onTap?() }
            .onLongPressGesture {
                if !actions.isEmpty { shown = true }
            } onPressingChanged: { pressing = $0 }
            .sensoryFeedback(Haptic.longPress, trigger: shown) { _, now in now }
            .accessibilityAddTraits(onTap != nil ? .isButton : [])
            .accessibilityAction { onTap?() }
            .accessibilityAction(named: longPressLabel) { if !actions.isEmpty { shown = true } }
            .modal(isPresented: $shown, enter: barMotion, exit: barMotion) {
                PressBarLayer(bounds: bounds, actions: actions)
            }
    }
}

/// 透明的一层：点外面只收起按钮条
private struct PressBarLayer: View {
    let bounds: CGRect
    let actions: [TextMenuAction]
    @Environment(ModalPresentation.self) private var modal

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { modal.dismiss() }
                    .accessibilityHidden(true)
                BarPlacement(bounds: bounds.offsetBy(dx: -origin.x, dy: -origin.y), safeTop: proxy.safeAreaInsets.top) {
                    if modal.isShown {
                        PressBar(actions: actions)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityAction(.escape) { modal.dismiss() }
    }
}

/// 一排按钮：浅色模式是深色胶囊，深色模式反过来；按钮之间隔一条细线
private struct PressBar: View {
    let actions: [TextMenuAction]
    @Environment(ModalPresentation.self) private var modal

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(actions.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Rectangle().fill(Theme.textMenuDivider).frame(width: 1).padding(.vertical, 10)
                }
                Button { modal.dismiss(then: item.action) } label: {
                    Text(item.label)
                        .textStyle(.bodyMedium)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plainFade)
            }
        }
        .fixedSize()
        .foregroundStyle(Theme.onTextMenu)
        .background(Theme.textMenuSurface, in: Capsule())
        .elevation(6)
    }
}

/// 在 bounds 正上方居中摆按钮条，上面放不下（会压到状态栏）时放到下面，左右不出窗口
private struct BarPlacement: Layout {
    let bounds: CGRect
    let safeTop: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in container: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let bar = subviews.first else { return }
        let size = bar.sizeThatFits(.unspecified)
        let x = min(max(bounds.midX - size.width / 2, container.minX + barMargin), max(container.minX + barMargin, container.maxX - size.width - barMargin))
        let above = bounds.minY - barGap - size.height
        let y = above >= container.minY + safeTop ? above : bounds.maxY + barGap + handleRoom
        bar.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
    }
}
