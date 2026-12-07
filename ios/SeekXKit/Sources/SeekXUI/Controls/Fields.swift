import SwiftUI

/// 表单输入框的圆角、高度和留白
private let fieldRadius: CGFloat = 14
private let fieldHeight: CGFloat = 50
private let fieldPadding: CGFloat = 14
private let leadingIcon: CGFloat = 20
private let leadingGap: CGFloat = 10

/* 键盘的种类、回车键、自动填充、自动大写这些用系统的修饰（.keyboardType、.submitLabel、.textContentType、.onSubmit），加在输入框外面就行 */

/// 表单里的单行输入框：浅灰实心圆角，没打字时框里是提示字；icon 是前面的小图标，trailing 是后面的按钮
public struct FormField<Trailing: View>: View {
    @Binding private var text: String
    private let placeholder: String?
    private let icon: Image?
    private let trailing: Trailing

    public init(text: Binding<String>, placeholder: String? = nil, icon: Image? = nil, @ViewBuilder trailing: () -> Trailing) {
        self._text = text
        self.placeholder = placeholder
        self.icon = icon
        self.trailing = trailing()
    }

    public var body: some View {
        FieldFrame(icon: icon, trailing: trailing) {
            TextField(text: $text, prompt: prompt) { EmptyView() }
                .lineLimit(1)
        }
    }

    private var prompt: Text? {
        placeholder.map { Text($0).foregroundStyle(Theme.outline) }
    }
}

extension FormField where Trailing == EmptyView {
    public init(text: Binding<String>, placeholder: String? = nil, icon: Image? = nil) {
        self.init(text: text, placeholder: placeholder, icon: icon) { EmptyView() }
    }
}

/// 密码输入框：和 `FormField` 一样，后面多一个眼睛按钮切换显示密码；换显示方式时键盘留着
public struct PasswordField: View {
    @Binding private var text: String
    private let placeholder: String?
    private let icon: Image?
    @State private var shown = false
    @FocusState private var focus: Shown?

    private enum Shown { case hidden, visible }

    public init(text: Binding<String>, placeholder: String? = nil, icon: Image? = nil) {
        self._text = text
        self.placeholder = placeholder
        self.icon = icon
    }

    public var body: some View {
        FieldFrame(icon: icon, trailing: eye) {
            ZStack {
                // 两个框都留着，换显示方式时把正在打字的位置交给另一个
                SecureField(text: $text, prompt: prompt) { EmptyView() }
                    .focused($focus, equals: .hidden)
                    .opacity(shown ? 0 : 1)
                    .allowsHitTesting(!shown)
                TextField(text: $text, prompt: prompt) { EmptyView() }
                    .focused($focus, equals: .visible)
                    .opacity(shown ? 1 : 0)
                    .allowsHitTesting(shown)
            }
            .textContentType(.password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
    }

    private var eye: some View {
        PlainIconButton(shown ? "隐藏密码" : "显示密码", action: {
            let typing = focus != nil
            shown.toggle()
            if typing { focus = shown ? .visible : .hidden }
        }) {
            Image(icon: shown ? .visibilityOff : .visibility).foregroundStyle(Theme.onSurfaceVariant)
        }
    }

    private var prompt: Text? {
        placeholder.map { Text($0).foregroundStyle(Theme.outline) }
    }
}

/// 多行输入框：和 `FormField` 一个样子，至少 minLines 行高，字多了往下长；footer 放在框里文字下面，中间隔一道细线，比如签名的格式工具
public struct FormTextArea<Footer: View>: View {
    @Binding private var text: String
    private let placeholder: String?
    private let minLines: Int
    private let footer: Footer

    public init(text: Binding<String>, placeholder: String? = nil, minLines: Int = 4, @ViewBuilder footer: () -> Footer) {
        self._text = text
        self.placeholder = placeholder
        self.minLines = minLines
        self.footer = footer()
    }

    public var body: some View {
        VStack(spacing: 0) {
            TextField(text: $text, prompt: placeholder.map { Text($0).foregroundStyle(Theme.outline) }, axis: .vertical) { EmptyView() }
                .lineLimit(minLines...)
                .textStyle(.bodyLarge)
                .foregroundStyle(Theme.onSurface)
                .tint(Theme.primary)
                .padding(fieldPadding)
            if Footer.self != EmptyView.self {
                Rectangle().fill(Theme.hairline).frame(height: 1)
                footer
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: fieldRadius))
    }
}

extension FormTextArea where Footer == EmptyView {
    public init(text: Binding<String>, placeholder: String? = nil, minLines: Int = 4) {
        self.init(text: text, placeholder: placeholder, minLines: minLines) { EmptyView() }
    }
}

/// 像输入框的一格：浅灰圆角底，和输入框一样高、一样留白，content 横着排；action 不为 nil 时点开去选
public struct FieldBox<Content: View>: View {
    private let action: (() -> Void)?
    private let content: Content

    public init(action: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.action = action
        self.content = content()
    }

    public var body: some View {
        if let action {
            Button(action: action) { box.contentShape(Rectangle()) }
                .buttonStyle(.highlight)
                .foregroundStyle(Theme.onSurface)
                .clipShape(RoundedRectangle(cornerRadius: fieldRadius))
        } else {
            box
        }
    }

    private var box: some View {
        HStack(spacing: 0) { content }
            .padding(.horizontal, fieldPadding)
            .frame(maxWidth: .infinity, minHeight: fieldHeight, alignment: .leading)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: fieldRadius))
    }
}

/// 输入框的外框：浅灰圆角底，前面的图标、提示字或打的字、后面的按钮排成一行；字放大时跟着长高
private struct FieldFrame<Field: View, Trailing: View>: View {
    let icon: Image?
    let trailing: Trailing
    @ViewBuilder let field: Field

    var body: some View {
        HStack(spacing: 0) {
            if let icon {
                icon.sized(leadingIcon)
                    .foregroundStyle(Theme.outline)
                    .padding(.trailing, leadingGap)
            }
            field
                .textStyle(.bodyLarge)
                .foregroundStyle(Theme.onSurface)
                .tint(Theme.primary)
                .padding(.trailing, fieldPadding)
                .frame(maxWidth: .infinity)
            trailing
        }
        .padding(.leading, fieldPadding)
        .frame(maxWidth: .infinity, minHeight: fieldHeight)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: fieldRadius))
    }
}
