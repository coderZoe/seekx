import SwiftUI

/// 对话框里的一个按钮：destructive 用红字，enabled 为 false 时点了没反应，closes 为 false 时点了对话框留着
public struct DialogAction: Identifiable {
    public let id = UUID()
    let label: String
    let destructive: Bool
    let enabled: Bool
    let closes: Bool
    let action: () -> Void

    public init(_ label: String, destructive: Bool = false, enabled: Bool = true, closes: Bool = true, action: @escaping () -> Void = {}) {
        self.label = label
        self.destructive = destructive
        self.enabled = enabled
        self.closes = closes
        self.action = action
    }
}

/// 提示框的宽度，照苹果
private let alertWidth: CGFloat = 270
private let alertRadius: CGFloat = 14

/// 底部操作面板最宽多宽，横屏时不撑满
private let sheetMaxWidth: CGFloat = 420
private let sheetRadius: CGFloat = 14

/// 贴着底边的面板顶上的圆角
private let panelRadius: CGFloat = 28

/// 居中的提示框，照苹果：标题、说明或自己的内容，底下一排按钮；dismissible 为 false 时点外面不关。放在 `.modal` 里
public struct AlertDialog<Content: View>: View {
    private let title: String?
    private let message: String?
    private let dismissible: Bool
    private let actions: [DialogAction]
    private let content: Content

    public init(title: String? = nil, message: String? = nil, dismissible: Bool = true, actions: [DialogAction], @ViewBuilder content: () -> Content) {
        self.title = title
        self.message = message
        self.dismissible = dismissible
        self.actions = actions
        self.content = content()
    }

    public var body: some View {
        ModalLayer(dismissible: dismissible, alignment: .center, transition: ModalMotion.card) {
            VStack(spacing: 0) {
                ViewThatFits(in: .vertical) {
                    header
                    ScrollView { header }
                }
                Hairline()
                if actions.count <= 2 {
                    HStack(spacing: 0) {
                        ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                            if index > 0 { Hairline(vertical: true) }
                            ActionCell(action: action, tall: false)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                        if index > 0 { Hairline() }
                        ActionCell(action: action, tall: false)
                    }
                }
            }
            .frame(width: alertWidth)
            .background(Theme.dialogSurface)
            .clipShape(RoundedRectangle(cornerRadius: alertRadius))
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            if let title {
                Text(title).textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
            }
            if let message {
                Text(message).textStyle(.compactBody).foregroundStyle(Theme.onSurfaceVariant)
            }
            content
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(EdgeInsets(top: 18, leading: 16, bottom: 16, trailing: 16))
    }
}

extension AlertDialog where Content == EmptyView {
    public init(title: String? = nil, message: String? = nil, dismissible: Bool = true, actions: [DialogAction]) {
        self.init(title: title, message: message, dismissible: dismissible, actions: actions) { EmptyView() }
    }
}

/// 从底部弹出的操作面板，照苹果和微信：上面一句说明（可以没有）和要做的操作，下面单独一个"取消"。放在 `.modal` 里
public struct ActionPanel: View {
    private let title: String?
    private let message: String?
    private let actions: [DialogAction]

    public init(title: String? = nil, message: String? = nil, actions: [DialogAction]) {
        self.title = title
        self.message = message
        self.actions = actions
    }

    public var body: some View {
        let header = [title, message].compactMap { $0 }
        ModalLayer(dismissible: true, alignment: .bottom, transition: ModalMotion.sheet) {
            VStack(spacing: 8) {
                VStack(spacing: 0) {
                    if !header.isEmpty {
                        VStack(spacing: 2) {
                            ForEach(header, id: \.self) { line in
                                Text(line).textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                            }
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }
                    ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                        if index > 0 || !header.isEmpty { Hairline() }
                        ActionCell(action: action, tall: true)
                    }
                }
                .background(Theme.dialogSurface)
                .clipShape(RoundedRectangle(cornerRadius: sheetRadius))
                ActionCell(action: DialogAction("取消"), tall: true)
                    .background(Theme.dialogSurface)
                    .clipShape(RoundedRectangle(cornerRadius: sheetRadius))
            }
            .frame(maxWidth: sheetMaxWidth)
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
    }
}

/// 从底部升起、贴着底边的面板，放不下时上下滚动；dismissible 为 true 时点遮罩、往下拖都能收起。放在 `.modal` 里，里面要关时调 `ModalPresentation.dismiss`
public struct BottomPanel<Content: View>: View {
    private let dismissible: Bool
    private let content: Content
    @Environment(ModalPresentation.self) private var modal
    @State private var drag: CGFloat = 0
    @State private var height: CGFloat = 0

    public init(dismissible: Bool = true, @ViewBuilder content: () -> Content) {
        self.dismissible = dismissible
        self.content = content()
    }

    public var body: some View {
        ModalLayer(dismissible: dismissible, alignment: .bottom, transition: ModalMotion.sheet) {
            ViewThatFits(in: .vertical) {
                inner
                ScrollView { inner }
            }
            .pageWidth()
            .background {
                // 底色铺到屏幕底边，底部横条那一截也是面板
                UnevenRoundedRectangle(topLeadingRadius: panelRadius, topTrailingRadius: panelRadius)
                    .fill(Theme.dialogSurface)
                    .ignoresSafeArea(edges: .bottom)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 }
            .offset(y: drag)
            .gesture(pull, including: dismissible ? .all : .subviews)
        }
    }

    private var inner: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 22, leading: 20, bottom: 24, trailing: 20))
    }

    /// 往下拖面板跟着手走，往上拖越拉越费劲；松手时拖得够远或甩得够快就收起，否则弹回去
    private var pull: some Gesture {
        DragGesture()
            .onChanged { value in
                let y = value.translation.height
                drag = y > 0 ? y : -resistance(-y)
            }
            .onEnded { value in
                let reach = max(value.translation.height, value.predictedEndTranslation.height / 2)
                if reach > height * panelDismissFraction {
                    modal.dismiss()
                } else {
                    withAnimation(.spring(duration: 0.3, bounce: 0)) { drag = 0 }
                }
            }
    }

    /// 往上拖过头时露出来的距离：越拉越费劲
    private func resistance(_ distance: CGFloat) -> CGFloat {
        let limit: CGFloat = 24
        return limit * (1 - 1 / (distance / limit + 1))
    }
}

/// 居中浮着的一块，卡片由 content 自己画；遮罩、进出动画、点遮罩都和提示框一样。放在 `.modal` 里，里面要关时调 `ModalPresentation.dismiss`
public struct FloatingDialog<Content: View>: View {
    private let dismissible: Bool
    private let content: Content

    public init(dismissible: Bool = true, @ViewBuilder content: () -> Content) {
        self.dismissible = dismissible
        self.content = content()
    }

    public var body: some View {
        ModalLayer(dismissible: dismissible, alignment: .center, transition: ModalMotion.card) { content }
    }
}

/// 对话框和操作面板共用的一层：app 自己的遮罩，内容摆在安全区以内；点遮罩时 dismissible 为 true 才收起
struct ModalLayer<Content: View>: View {
    let dismissible: Bool
    let alignment: Alignment
    let transition: AnyTransition
    @ViewBuilder let content: Content
    @Environment(ModalPresentation.self) private var modal

    var body: some View {
        ZStack(alignment: alignment) {
            if modal.isShown {
                Rectangle()
                    .fill(Theme.panelScrim)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { if dismissible { modal.dismiss() } }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                    .zIndex(0)
                // 一起收起时系统不保证原来的上下顺序，写明内容在遮罩上面
                content
                    .transition(transition)
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        .accessibilityAction(.escape) { if dismissible { modal.dismiss() } }
    }
}

/// 对话框里的一个按钮格：整格能点，tall 是底部面板里更高的那种，点了按 `DialogAction.closes` 收起或留着
private struct ActionCell: View {
    let action: DialogAction
    let tall: Bool
    @Environment(ModalPresentation.self) private var modal

    var body: some View {
        Button {
            if action.closes {
                modal.dismiss(then: action.action)
            } else {
                action.action()
            }
        } label: {
            Text(action.label)
                .textStyle(.bodyLarge)
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: tall ? 52 : 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .disabled(!action.enabled)
    }

    private var color: ThemeColor {
        if !action.enabled { return Theme.disabledContent }
        return action.destructive ? Theme.destructive : Theme.primary
    }
}

/// 对话框里的细线
private struct Hairline: View {
    var vertical = false

    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}
