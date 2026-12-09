import SeekXData
import SeekXUI
import SwiftUI

/// 表单里输入框之间的距离
private let fieldGap: CGFloat = 10
/// 端口框的宽度，放得下五位数
private let portWidth: CGFloat = 104

/// 代理服务器页：类型、地址和端口、用户名和密码（代理要求时才填），打开时填着存过的；保存不了的原因写在保存上面，
/// 保存后改用 App 代理，回到网络配置页提示"已保存"。保存后不自动测试，回到网络配置页自己点测试连接
public struct ProxyServerScreen: View {
    private let forum: Forum
    private let onBack: () -> Void
    @State private var kind: ProxyKind
    @State private var host: String
    @State private var port: String
    @State private var username: String
    @State private var password: String
    @State private var problem: String?
    @State private var scrolled = false
    @Environment(\.appToasts) private var appToasts

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        self.onBack = onBack
        let saved = forum.network.proxyServer
        _kind = State(initialValue: saved?.kind ?? .http)
        _host = State(initialValue: saved?.host ?? "")
        _port = State(initialValue: saved.map { String($0.port) } ?? "")
        _username = State(initialValue: saved?.username ?? "")
        _password = State(initialValue: saved?.password ?? "")
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("代理服务器").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(alignment: .leading, spacing: 0) {
                    FormCaption(text: "类型").padding(.top, 12)
                    Segmented(ProxyKind.allCases, selected: $kind, fills: true, label: \.label)
                    FormCaption(text: "服务器").padding(.top, 20)
                    HStack(spacing: fieldGap) {
                        FormField(text: $host, placeholder: "地址")
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        FormField(text: $port, placeholder: "端口")
                            .keyboardType(.numberPad)
                            .frame(width: portWidth)
                    }
                    FormCaption(text: "用户名和密码（代理要求时才填）").padding(.top, 20)
                    FormField(text: $username, placeholder: "用户名")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Spacer().frame(height: fieldGap)
                    PasswordField(text: $password, placeholder: "密码", contentType: nil)
                        .submitLabel(.done)
                        .onSubmit(save)
                    VStack(spacing: 8) {
                        FormResult(error: problem, done: nil)
                        PrimaryButton("保存", action: save)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 16)
                .pageWidth()
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.groupedBackground)
    }

    private func save() {
        problem = forum.network.saveProxy(kind: kind, host: host, port: port, username: username, password: password)
        guard problem == nil else { return }
        appToasts?.show(.done("已保存"))
        onBack()
    }
}
