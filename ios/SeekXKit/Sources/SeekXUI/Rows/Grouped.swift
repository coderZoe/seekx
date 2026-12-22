import SwiftUI

/// 分组列表里卡片的圆角，一张卡拆成一行一项画时，第一行和最后一行用它
private let groupCardRadius: CGFloat = 16

/// 分组列表里卡片左右离屏幕边多远
public let groupCardMargin: CGFloat = 16

/// 分组列表里两张没有小标题的卡上下隔多远
public let groupCardGap: CGFloat = 16

/// 灰底、上面排着白卡的一页（设置、记录这些）：标题栏左边返回、中间标题，内容滚下去后（scrolled）标题栏下面有分界线；toasts 是这一页的提示
public struct GroupedPage<Content: View>: View {
    private let title: String
    private let scrolled: Bool
    private let toasts: ToastState?
    private let onBack: () -> Void
    private let content: Content

    public init(_ title: String, scrolled: Bool, toasts: ToastState? = nil, onBack: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.scrolled = scrolled
        self.toasts = toasts
        self.onBack = onBack
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text(title).textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            content
        }
        .background(Theme.groupedBackground)
        .overlay {
            if let toasts { ToastHost(toasts) }
        }
    }
}

/// 灰底上的一张白卡（"我"页、记录页、屏蔽页这类灰底白卡的页面），横屏和平板上最宽 `pageMaxWidth`
public struct GroupCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .background(Theme.groupedCard)
            .clipShape(RoundedRectangle(cornerRadius: groupCardRadius))
            .padding(.horizontal, groupCardMargin)
            .pageWidth()
    }
}

/// 卡片上面的灰色小标题；action 不为 nil 时右边多一个主色的文字按钮，管下面这一组（比如"选择"）
public struct GroupTitle: View {
    private let text: String
    private let action: (label: String, perform: () -> Void)?

    public init(_ text: String, action: String? = nil, perform: @escaping () -> Void = {}) {
        self.text = text
        self.action = action.map { ($0, perform) }
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .textStyle(.bodySmall)
                .foregroundStyle(Theme.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                Button(action: action.perform) {
                    Text(action.label).textStyle(.bodyMedium).foregroundStyle(Theme.primary)
                }
                .buttonStyle(.plainFade)
            }
        }
        .padding(EdgeInsets(top: 22, leading: 32, bottom: 7, trailing: 32))
        .pageWidth()
    }
}

/// 一张卡拆成一行一项画时这一行的形状：第一行带卡片上面的圆角，最后一行带下面的
public func groupRowShape(first: Bool, last: Bool) -> UnevenRoundedRectangle {
    let top = first ? groupCardRadius : 0
    let bottom = last ? groupCardRadius : 0
    return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top)
}

/// 一张卡拆成一行一项画时的一行（列表很长、一行一项懒加载时用），形状见 `groupRowShape`，不是第一行时顶上有一条从 dividerStart 画起的细线；
/// action 不为 nil 时整行能点
public struct GroupRow<Content: View>: View {
    private let first: Bool
    private let last: Bool
    private let dividerStart: CGFloat
    private let action: (() -> Void)?
    private let content: Content

    public init(first: Bool, last: Bool, dividerStart: CGFloat = groupCardMargin, action: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.first = first
        self.last = last
        self.dividerStart = dividerStart
        self.action = action
        self.content = content()
    }

    public var body: some View {
        let shape = groupRowShape(first: first, last: last)
        Group {
            if let action {
                Button(action: action) { row }.buttonStyle(.highlight)
            } else {
                row
            }
        }
        .foregroundStyle(Theme.onSurface)
        .clipShape(shape)
        .padding(.horizontal, groupCardMargin)
        .pageWidth()
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first {
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, dividerStart)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.groupedCard)
        .contentShape(Rectangle())
    }
}
