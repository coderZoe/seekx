import SwiftUI

private let menuRadius: CGFloat = 14
private let menuShadow: CGFloat = 8

/// 菜单最窄多宽：字少的菜单不至于窄得局促，字多的跟着字变宽
private let menuMinWidth: CGFloat = 144

/// 菜单上下离窗口边至少多远
nonisolated private let menuEdgeMargin: CGFloat = 48

private let menuPadding: CGFloat = 8
private let itemHeight: CGFloat = 48
private let itemPadding: CGFloat = 16
private let itemIcon: CGFloat = 20
private let itemGap: CGFloat = 12
private let checkIcon: CGFloat = 24
private let levelArrow: CGFloat = 20

/// 菜单里两组之间的色带，照苹果的菜单：比细线醒目，一眼看出是两组
private let groupGap: CGFloat = 6

/// 菜单出得快：0.12 秒从八成大长到原大小，一下子就看得见；收起只淡出，0.075 秒
private let menuEnter = Animation.timingCurve(0, 0, 0.2, 1, duration: 0.12)
private let menuExit = Animation.linear(duration: 0.075)

extension View {
    /// 在这一块下面弹出菜单，app 里的弹出菜单都用它：靠这一块左边对齐，右边放不下时靠右边对齐；下面放不下时放到上面；点外面只关菜单。
    /// 菜单里的一项点了先收起菜单再做事
    public func popupMenu<Items: View>(isPresented: Binding<Bool>, @ViewBuilder items: @escaping () -> Items) -> some View {
        modifier(PopupMenuAnchor(isPresented: isPresented, items: items))
    }
}

private struct PopupMenuAnchor<Items: View>: ViewModifier {
    @Binding var isPresented: Bool
    let items: () -> Items
    @State private var anchor = CGRect.zero

    func body(content: Content) -> some View {
        // 在这里读出位置交给盖层：盖层的内容是事先交给系统全屏盖层的，在里面才读，拿到的可能是量到之前的旧值
        let anchor = anchor
        return content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { self.anchor = $0 }
            .modal(isPresented: $isPresented, enter: menuEnter, exit: menuExit) {
                MenuLayer(anchor: anchor, items: items)
            }
    }
}

/// 透明的一层：按住外面任何地方都只关菜单；菜单按位置摆好
private struct MenuLayer<Items: View>: View {
    let anchor: CGRect
    let items: () -> Items
    @Environment(ModalPresentation.self) private var modal

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let local = anchor.offsetBy(dx: -origin.x, dy: -origin.y)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { modal.dismiss() }
                    .accessibilityHidden(true)
                MenuPlacement(anchor: local) {
                    if modal.isShown {
                        MenuCard(items: items).transition(MenuGrowth(anchor: anchor))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityAction(.escape) { modal.dismiss() }
    }
}

/// 菜单本身：圆角、阴影，放不下时上下滚动
private struct MenuCard<Items: View>: View {
    let items: () -> Items

    var body: some View {
        FitScroll { list }
        .frame(minWidth: menuMinWidth)
        .fixedSize(horizontal: true, vertical: false)
        .background(Theme.menuSurface, in: RoundedRectangle(cornerRadius: menuRadius))
        .clipShape(RoundedRectangle(cornerRadius: menuRadius))
        .elevation(menuShadow)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) { items() }
            .padding(.vertical, menuPadding)
    }
}

/// 照菜单弹出的规矩摆一个菜单：x 靠 anchor 左边，右边出窗口时靠 anchor 右边；y 在 anchor 下面，放不下时在上面；上下离窗口边至少 48。
/// 出现时从挨着 anchor 的那个角长出来
private struct MenuPlacement: Layout {
    let anchor: CGRect

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let menu = subviews.first else { return }
        let room = bounds.height - 2 * menuEdgeMargin
        let size = menu.sizeThatFits(ProposedViewSize(width: bounds.width, height: room))
        let frame = Self.frame(for: size, anchor: anchor, in: bounds)
        menu.place(at: frame.origin, proposal: ProposedViewSize(frame.size))
    }

    static func frame(for size: CGSize, anchor: CGRect, in bounds: CGRect) -> CGRect {
        let x = anchor.minX + size.width <= bounds.maxX ? anchor.minX : max(bounds.minX, anchor.maxX - size.width)
        let below = anchor.maxY
        let above = anchor.minY - size.height
        let y: CGFloat
        if below + size.height <= bounds.maxY - menuEdgeMargin {
            y = below
        } else if above >= bounds.minY + menuEdgeMargin {
            y = above
        } else {
            y = max(bounds.minY + menuEdgeMargin, bounds.maxY - menuEdgeMargin - size.height)
        }
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}

/// 菜单出现时从八成大长到原大小，从挨着 anchor（窗口里的位置）的那个角长出来；收起时只淡出
private struct MenuGrowth: Transition {
    let anchor: CGRect

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0)
            .visualEffect { [anchor] effect, proxy in
                let frame = proxy.frame(in: .global)
                let corner = UnitPoint(x: frame.minX >= anchor.minX - 0.5 ? 0 : 1, y: frame.minY >= anchor.maxY - 0.5 ? 0 : 1)
                return effect.scaleEffect(phase == .willAppear ? 0.8 : 1, anchor: corner)
            }
    }
}

/// 菜单里的一项：icon 不为 nil 时前面一个图标（iconTint 给了颜色就用它）；checked 为 true 时后面打一个主题色的勾，为 false 时留着勾的位置不画，为 nil 时没有勾；
/// opensLevel 为 true 时最后一个向右的箭头，表示点了换成下一级，这时菜单不收起；closes 为 false 时点了也不收起（换勾的选项）；destructive 用红色；
/// 不能点（`.disabled`）时变淡、点了没反应，unavailable 为 true 时变淡但还能点，由 action 说明为什么不能用
public struct PopupMenuItem: View {
    private let text: String
    private let icon: Image?
    private let iconTint: ThemeColor?
    private let checked: Bool?
    private let destructive: Bool
    private let unavailable: Bool
    private let opensLevel: Bool
    private let closes: Bool
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(ModalPresentation.self) private var modal

    public init(
        _ text: String,
        icon: Image? = nil,
        iconTint: ThemeColor? = nil,
        checked: Bool? = nil,
        destructive: Bool = false,
        unavailable: Bool = false,
        opensLevel: Bool = false,
        closes: Bool = true,
        action: @escaping () -> Void
    ) {
        self.text = text
        self.icon = icon
        self.iconTint = iconTint
        self.checked = checked
        self.destructive = destructive
        self.unavailable = unavailable
        self.opensLevel = opensLevel
        self.closes = closes
        self.action = action
    }

    public var body: some View {
        Button {
            if opensLevel || !closes {
                action()
            } else {
                modal.dismiss(then: action)
            }
        } label: {
            HStack(spacing: itemGap) {
                if let icon {
                    icon.sized(itemIcon).foregroundStyle(destructive ? Theme.destructive : iconTint ?? Theme.onSurfaceVariant)
                }
                Text(text)
                    .textStyle(.bodyLarge)
                    .foregroundStyle(destructive ? Theme.destructive : Theme.onSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)
                switch checked {
                case true?: Image(icon: .check).sized(checkIcon).foregroundStyle(Theme.primary).accessibilityHidden(true)
                case false?: Color.clear.frame(width: checkIcon, height: checkIcon)
                case nil: EmptyView()
                }
                if opensLevel {
                    Image(icon: .arrowRight).sized(levelArrow).foregroundStyle(Theme.onSurfaceVariant)
                }
            }
            .padding(.horizontal, itemPadding)
            .frame(minHeight: itemHeight)
            .opacity(isEnabled && !unavailable ? 1 : Theme.disabledAlpha)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        // 勾不念出来，读屏按系统的"已选定"念
        .accessibilityAddTraits(checked == true ? .isSelected : [])
    }
}

/// 菜单下一级最上面的一行：向左的箭头和上一级那一项的名字，点了退回上一级
public struct PopupMenuBack: View {
    private let title: String
    private let action: () -> Void

    public init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Image(icon: .arrowLeft).sized(checkIcon).foregroundStyle(Theme.onSurfaceVariant).accessibilityLabel("返回")
                Text(title).textStyle(.titleSmall).foregroundStyle(Theme.onSurface)
                Spacer(minLength: 0)
            }
            .padding(.leading, itemPadding / 2)
            .padding(.trailing, itemPadding)
            .frame(minHeight: itemHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }
}

/// 菜单里把两组隔开的一条色带
public struct PopupMenuGap: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(Theme.sectionBand)
            .frame(height: groupGap)
            .padding(.vertical, 4)
    }
}

/// 顶栏右上角的"更多"：横着的三个点，点开是弹出菜单；菜单里的每项点了先收起菜单再做事
public struct MoreMenu<Items: View>: View {
    private let items: () -> Items
    @State private var open = false

    public init(@ViewBuilder items: @escaping () -> Items) {
        self.items = items
    }

    public var body: some View {
        PlainIconButton("更多", action: { open = true }) { Image(icon: .moreHoriz) }
            .popupMenu(isPresented: $open, items: items)
    }
}
