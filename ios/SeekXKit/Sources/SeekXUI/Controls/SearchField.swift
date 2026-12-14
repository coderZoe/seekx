import SwiftUI

private let fieldHeight: CGFloat = 38
private let fieldRadius: CGFloat = 10
private let searchIcon: CGFloat = 20
private let clearTarget: CGFloat = 36
private let clearDot: CGFloat = 18
private let clearMark: CGFloat = 12

/// 离顶栏右边多远：顶栏的标题位置右边几乎贴着屏幕，框要和左边返回按钮外的留白差不多
private let barEndGap: CGFloat = 16

/// 顶栏里的搜索框，照苹果的搜索栏：圆角浅灰底，前面放大镜（给了 leading 就换成它），打了字后面出现清除按钮；按键盘上的搜索时收起键盘再调 onSearch。
/// 键盘弹不弹由用它的页面经 focused 决定；顶栏是灰底时 container 传白色
public struct SearchField<Leading: View>: View {
    @Binding private var query: String
    private let placeholder: String
    private let focused: FocusState<Bool>.Binding
    private let container: ThemeColor
    private let leading: Leading
    private let onSearch: () -> Void

    public init(
        query: Binding<String>,
        placeholder: String,
        focused: FocusState<Bool>.Binding,
        container: ThemeColor = Theme.fill,
        onSearch: @escaping () -> Void = {},
        @ViewBuilder leading: () -> Leading
    ) {
        self._query = query
        self.placeholder = placeholder
        self.focused = focused
        self.container = container
        self.onSearch = onSearch
        self.leading = leading()
    }

    public var body: some View {
        HStack(spacing: 0) {
            if Leading.self == EmptyView.self {
                Image(icon: .search).sized(searchIcon).foregroundStyle(Theme.outline)
            } else {
                leading
            }
            TextField(text: $query, prompt: Text(placeholder).foregroundColor(Theme.outline.color)) { EmptyView() }
                .lineLimit(1)
                .textStyle(.bodyLarge)
                .foregroundStyle(Theme.onSurface)
                .tint(Theme.primary)
                .submitLabel(.search)
                .focused(focused)
                .onSubmit {
                    focused.wrappedValue = false
                    onSearch()
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(icon: .close)
                        .sized(clearMark)
                        .foregroundStyle(Theme.surface)
                        .frame(width: clearDot, height: clearDot)
                        .background(Theme.faintMark, in: Circle())
                        .frame(width: clearTarget, height: clearTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plainFade)
                .accessibilityLabel("清除")
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 1)
        .frame(minHeight: fieldHeight)
        .background(container, in: RoundedRectangle(cornerRadius: fieldRadius))
        .padding(.trailing, barEndGap)
    }
}

extension SearchField where Leading == EmptyView {
    public init(query: Binding<String>, placeholder: String, focused: FocusState<Bool>.Binding, container: ThemeColor = Theme.fill, onSearch: @escaping () -> Void = {}) {
        self.init(query: query, placeholder: placeholder, focused: focused, container: container, onSearch: onSearch) { EmptyView() }
    }
}

/// 按键盘上的搜索才提交的搜索框：自己记着打的字，提交去掉首尾空格后的文字，空的不提交。出现时就弹出键盘
public struct SubmitSearchField: View {
    private let placeholder: String
    private let onSearch: (String) -> Void
    @State private var input = ""
    @FocusState private var focused: Bool

    public init(placeholder: String, onSearch: @escaping (String) -> Void) {
        self.placeholder = placeholder
        self.onSearch = onSearch
    }

    public var body: some View {
        SearchField(query: $input, placeholder: placeholder, focused: $focused, onSearch: {
            let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { onSearch(trimmed) }
        })
        .onAppear { focused = true }
    }
}
