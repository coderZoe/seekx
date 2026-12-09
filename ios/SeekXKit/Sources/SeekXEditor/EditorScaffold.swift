import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 半屏时面板正文（顶上短横到工具栏）最矮多高，放不下时只有整页
private let halfMinBody: CGFloat = 200

/// 面板不在整页时上边的圆角和阴影
private let sheetCorner: CGFloat = 16
private let sheetShadow: CGFloat = 6

/// 面板升起、落下、换档
private let sheetMotion = Animation.spring(duration: 0.3, bounce: 0)

/// 面板停住的两档：整页（顶边在状态栏下面），半屏（面板正文和上面的页面各占键盘以上的一半）
private enum SheetStop {
    case full, half
}

/// 页面加上从底部升起的 Markdown 编辑面板，session 为 nil 时收起：面板停在半屏或整页，拖顶上的短横或标题栏换档，往下拖到底收起并调 onClose；
/// 面板跟着键盘走，表情面板占键盘的位置。page 是页面本身，参数是面板停住时连同下面的键盘盖住页面底部多高；面板开着时手指一碰页面就收起键盘。
/// 页面的提示由这里显示：面板收起时排在页面底部浮着的控件（离底边 floating 高）上面，开着时在面板的工具栏上面
public struct EditorScaffold<Page: View>: View {
    private let session: EditorSession?
    private let choices: EditorChoices
    private let submitting: Bool
    private let onSubmit: () -> Void
    private let onClose: () -> Void
    private let toasts: ToastState
    private let floating: CGFloat
    private let page: (_ covered: CGFloat) -> Page
    @State private var keyboard = KeyboardArea()
    @State private var focused = false
    @State private var previewing = false
    @State private var stop = SheetStop.half
    @State private var dragged: CGFloat = 0
    /// 页面的下边、停住的面板的上边，都在屏幕上量
    @State private var pageBottom: CGFloat = 0
    @State private var panelTop: CGFloat = 0

    public init(
        session: EditorSession?,
        choices: EditorChoices,
        submitting: Bool,
        onSubmit: @escaping () -> Void,
        onClose: @escaping () -> Void,
        toasts: ToastState,
        floating: CGFloat = 0,
        @ViewBuilder page: @escaping (_ covered: CGFloat) -> Page
    ) {
        self.session = session
        self.choices = choices
        self.submitting = submitting
        self.onSubmit = onSubmit
        self.onClose = onClose
        self.toasts = toasts
        self.floating = floating
        self.page = page
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            page(session == nil ? 0 : max(pageBottom - panelTop, 0))
                .ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }) { pageBottom = $0 }
                .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in if focused { focused = false } }, including: session == nil ? .subviews : .all)
            if session == nil {
                ToastHost(toasts).padding(.bottom, floating)
            }
            if let session {
                GeometryReader { proxy in sheet(session, proxy) }
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(sheetMotion, value: session?.id)
        .onChange(of: session?.id, initial: true) { _, id in
            stop = .half
            dragged = 0
            previewing = false
            keyboard.stickers = false
            focused = id != nil
        }
    }

    private func sheet(_ session: EditorSession, _ proxy: GeometryProxy) -> some View {
        let bottomInset = proxy.safeAreaInsets.bottom
        let stickerArea = keyboard.stickers && !previewing ? max(keyboard.panelHeight - bottomInset, 0) : 0
        let available = max(proxy.size.height - stickerArea, 0)
        let halfBody = available / 2
        let halfAllowed = halfBody >= halfMinBody
        let atHalf = stop == .half && halfAllowed
        let body = atHalf ? halfBody : available
        let travel = available - halfBody
        // 半屏时往上拖面板跟着长高，最高到整页；往下拖整个面板往下挪
        let offset = max(dragged, atHalf ? -travel : 0)
        let height = body + stickerArea - min(offset, 0)
        let full = !atHalf || offset <= -travel
        let shape = UnevenRoundedRectangle(topLeadingRadius: full ? 0 : sheetCorner, topTrailingRadius: full ? 0 : sheetCorner)
        return EditorPanel(
            session: session,
            choices: choices,
            keyboard: keyboard,
            focused: $focused,
            previewing: $previewing,
            stickerArea: stickerArea,
            grip: halfAllowed,
            canSubmit: !session.text.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            submitting: submitting,
            onSubmit: onSubmit,
            onClose: onClose,
            toasts: toasts,
            header: nil as EmptyView?,
            accessory: nil as EmptyView?,
            onDrag: halfAllowed ? { dragged = $0.translation.height } : nil,
            onDragEnd: halfAllowed ? { settle($0.predictedEndTranslation.height, atHalf: atHalf, travel: travel, halfBody: halfBody) } : nil
        )
        .clipShape(shape)
        .background(alignment: .top) {
            // 底色往下铺到屏幕底边（底部横条），整页时往上铺到状态栏
            shape.fill(Theme.sheetSurface)
                .padding(.bottom, -bottomInset)
                .padding(.top, full ? -proxy.safeAreaInsets.top : 0)
                .shadow(color: .black.opacity(full ? 0 : 0.12), radius: sheetShadow, y: -1)
        }
        .frame(height: height)
        .offset(y: max(offset, 0))
        .frame(maxHeight: .infinity, alignment: .bottom)
        .onChange(of: proxy.frame(in: .global).maxY - body - stickerArea, initial: true) { _, top in panelTop = top }
    }

    /// 松手时停在哪：半屏往上甩过一半到整页，往下甩过半个面板收起；整页往下甩过一半回到半屏，甩到底收起
    private func settle(_ projected: CGFloat, atHalf: Bool, travel: CGFloat, halfBody: CGFloat) {
        withAnimation(sheetMotion) {
            if atHalf {
                if projected < -travel / 2 {
                    stop = .full
                } else if projected > halfBody / 2 {
                    onClose()
                }
            } else if projected > travel + halfBody / 2 {
                onClose()
            } else if projected > travel / 2 {
                stop = .half
            }
            dragged = 0
        }
    }
}
