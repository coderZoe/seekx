import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 账号与安全页：修改密码、两步验证（右边写开没开）一组，邮箱（右边写绑定的邮箱）、Telegram（右边写绑没绑）一组，最近登录一组；
/// 每次打开都重新取两步验证开没开、重新读绑定的邮箱和 Telegram
public struct AccountSecurityScreen: View {
    private let forum: Forum
    private let onBack: () -> Void
    private let onOpen: (AccountEntry) -> Void
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void, onOpen: @escaping (AccountEntry) -> Void) {
        self.forum = forum
        self.onBack = onBack
        self.onOpen = onOpen
    }

    public var body: some View {
        let security = forum.accountSecurity
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("账号与安全").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(spacing: 0) {
                    GroupCard {
                        ValueRow("修改密码", value: nil, action: { onOpen(.changePassword) }) { LineIcon(Image(decorative: "lineVpnKey", bundle: .module)) }
                        SettingDivider(indented: true)
                        ValueRow("两步验证", value: security.twoFactor.label, action: { onOpen(.twoFactor) }) {
                            LineIcon(Image(decorative: "lineVerifiedUser", bundle: .module))
                        }
                    }
                    GroupCard {
                        ValueRow("邮箱", value: security.email.label, action: { onOpen(.email) }) { LineIcon(Image(decorative: "lineMail", bundle: .module)) }
                        SettingDivider(indented: true)
                        ValueRow("Telegram", value: security.telegram.label, action: { onOpen(.telegram) }) { LineIcon(Image(decorative: "lineSend", bundle: .module)) }
                    }
                    .padding(.top, groupCardGap)
                    GroupCard {
                        ValueRow("最近登录", value: nil, action: { onOpen(.signInHistory) }) { LineIcon(Image(decorative: "rowHistory", bundle: .module)) }
                    }
                    .padding(.top, groupCardGap)
                }
                .padding(.top, 12)
            }
        }
        .background(Theme.groupedBackground)
        .task {
            async let twoFactor: Void = security.refreshTwoFactor()
            async let contact: Void = security.refreshContact()
            _ = await (twoFactor, contact)
        }
    }
}

extension TwoFactor {
    /// 两步验证那一行右边写的字，还不知道或者没取到时不写
    fileprivate var label: String? {
        switch self {
        case .on: "已启用"
        case .off: "未启用"
        case .unknown, .failed: nil
        }
    }
}

extension BoundEmail {
    /// 邮箱那一行右边写的字：打了码的绑定邮箱，没绑定时"未绑定"，还不知道或者没读到时不写
    fileprivate var label: String? {
        switch self {
        case .known(let address): address.map(maskedEmail) ?? "未绑定"
        case .unknown, .failed: nil
        }
    }
}

extension BoundTelegram {
    /// Telegram 那一行右边写的字：绑了写 Telegram 的名字（还没取到时"已绑定"），没绑定时"未绑定"，还不知道或者没读到时不写
    fileprivate var label: String? {
        switch self {
        case .bound(let name): name.flatMap { $0.isEmpty ? nil : $0 } ?? "已绑定"
        case .unbound: "未绑定"
        case .unknown, .failed: nil
        }
    }
}

/// 最近登录页：照网页设置页"最近登录的ip地址"，每行一个地址和多久以前登录的；打开时取一次，取不到时写原因、能重试
public struct SignInHistoryScreen: View {
    private let forum: Forum
    private let onBack: () -> Void
    @State private var records: [SignInRecord]?
    @State private var failure: String?
    @State private var round = 0
    @State private var scrolled = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        self.onBack = onBack
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("最近登录").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(spacing: 0) {
                    GroupTitle("最近登录的ip地址")
                    GroupCard {
                        if let records {
                            ForEach(Array(records.enumerated()), id: \.offset) { index, record in
                                if index > 0 { SettingDivider() }
                                ValueRow(record.ip, value: relativeTime(record.time))
                            }
                        } else {
                            SettingStatus(failure: failure) { round += 1 }
                        }
                    }
                }
            }
        }
        .background(Theme.groupedBackground)
        .task(id: round) {
            failure = nil
            do {
                records = try await forum.accountSecurity.signInHistory()
            } catch {
                if !(error is CancellationError) { failure = error.userMessage }
            }
        }
    }
}
