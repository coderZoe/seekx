import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit

/// 半屏时面板正文（顶上短横到工具栏）最矮多高，放不下时只有整页
private let halfMinBody: CGFloat = 200

/// 面板不在整页时上边的圆角和阴影
private let sheetCorner: CGFloat = 16
private let sheetShadow: CGFloat = 6

/// 面板升起、落下、换档
private let sheetMotion = Animation.spring(response: 0.3, dampingFraction: 1)

/// 面板停住的两档：整页（顶边在状态栏下面），半屏（面板正文和上面的页面各占键盘以上的一半）
private enum SheetStop {
    case full, half
}

/// 页面加上从底部升起的 Markdown 编辑面板，session 为 nil 时收起：面板停在半屏或整页，拖顶上的短横或标题栏换档，往下拖到底收起并调 onClose；
/// 面板跟着键盘走，表情面板占键盘的位置。page 是页面本身，参数是面板停住时连同下面的键盘盖住页面底部多高；面板开着时手指一碰页面就收起键盘。
/// 页面的提示由这里显示：面板收起时排在页面底部浮着的控件（离底边 floating 高）上面，开着时在面板的工具栏上面
public struct EditorScaffold<Page: View>: View {
    private let session: EditorSession?
    private let tools: EditorTools
    private let submitting: Bool
    private let onSubmit: () -> Void
    private let onClose: () -> Void
    private let toasts: ToastState
    private let floating: CGFloat
    private let page: (_ covered: CGFloat) -> Page
    @StateObject private var keyboard = KeyboardArea()
    @State private var focused = false
    @State private var previewing = false
    @State private var stop = SheetStop.half
    @State private var dragged: CGFloat = 0
    /// 页面占的地方、停住的面板的上边，都在屏幕上量
    @State private var pageFrame: CGRect = .zero
    @State private var panelTop: CGFloat = 0

    public init(
        session: EditorSession?,
        tools: EditorTools,
        submitting: Bool,
        onSubmit: @escaping () -> Void,
        onClose: @escaping () -> Void,
        toasts: ToastState,
        floating: CGFloat = 0,
        @ViewBuilder page: @escaping (_ covered: CGFloat) -> Page
    ) {
        self.session = session
        self.tools = tools
        self.submitting = submitting
        self.onSubmit = onSubmit
        self.onClose = onClose
        self.toasts = toasts
        self.floating = floating
        self.page = page
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            page(session == nil ? 0 : max(pageFrame.maxY - panelTop, 0))
                .ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { pageFrame = $0 }
                .background {
                    if session != nil {
                        PageTouchWatcher(area: pageAbovePanel) { if focused { focused = false } }
                            // 不参与点按判断：iOS 17 的 SwiftUI 会把点在前面按钮上的点按判给垫在后面的 UIKit 视图，按钮就点不动
                            .allowsHitTesting(false)
                    }
                }
            if session == nil {
                ToastHost(toasts).padding(.bottom, floating)
            }
            if let session {
                GeometryReader { proxy in sheet(session, proxy) }
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(sheetMotion, value: session?.id)
        .onChange(of: session?.id) { id in
            stop = .half
            dragged = 0
            previewing = false
            keyboard.stickers = false
            focused = id != nil
        }
    }

    /// 页面露在停住的面板上面的那一块
    private var pageAbovePanel: CGRect {
        CGRect(x: pageFrame.minX, y: pageFrame.minY, width: pageFrame.width, height: max(panelTop - pageFrame.minY, 0))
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
            tools: tools,
            choices: tools.choices,
            keyboard: keyboard,
            focused: $focused,
            previewing: $previewing,
            stickerArea: stickerArea,
            grip: halfAllowed,
            needsText: true,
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
        .onAppear { panelTop = proxy.frame(in: .global).maxY - body - stickerArea }
        .onChange(of: proxy.frame(in: .global).maxY - body - stickerArea) { panelTop = $0 }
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

/// 面板开着时，手指一碰到页面就收起键盘，碰到的操作照常进行：挂在窗口上，只看手指在哪里按下，随即放弃识别，不挡页面上的滑动和点按。
/// 不用 SwiftUI 的拖动手势：iOS 17 上它会抢走页面里系统列表（楼层列表）的滑动。area 是要看的那一块，窗口坐标
private struct PageTouchWatcher: UIViewRepresentable {
    let area: CGRect
    let onTouch: () -> Void

    func makeUIView(context: Context) -> WatcherView {
        WatcherView()
    }

    func updateUIView(_ view: WatcherView, context: Context) {
        view.area = area
        view.onTouch = onTouch
    }

    static func dismantleUIView(_ view: WatcherView, coordinator: ()) {
        view.stopWatching()
    }

    final class WatcherView: UIView {
        var area: CGRect = .zero
        var onTouch: () -> Void = {}
        private lazy var recognizer = TouchDownRecognizer { [weak self] point in
            guard let self, area.contains(point) else { return }
            onTouch()
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) {
            nil
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            stopWatching()
            window?.addGestureRecognizer(recognizer)
        }

        func stopWatching() {
            recognizer.view?.removeGestureRecognizer(recognizer)
        }
    }
}

/// 手指按下时报告位置（窗口坐标），随即放弃识别：不推迟、不取消别的视图收到的触摸
private final class TouchDownRecognizer: UIGestureRecognizer {
    private let onDown: (CGPoint) -> Void

    init(onDown: @escaping (CGPoint) -> Void) {
        self.onDown = onDown
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { onDown(touch.location(in: nil)) }
        state = .failed
    }
}
