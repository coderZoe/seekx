import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let accountAvatar: CGFloat = 40
private let accountRowHeight: CGFloat = 60
private let accountGap: CGFloat = 12
private let switchingSpinner: CGFloat = 14

/// 要移除的那个账号，确认框用
private struct Removal: Identifiable {
    let account: SavedAccount
    var id: Int { account.user.uid }
}

/// 切换账号的底部面板：手机上记着的账号一行一个，当前账号后面打勾，登录已失效的写红字，正在切过去的那一行转圈写"正在登录"；最下面"添加账号"。
/// 点别的账号（或者登录已失效的当前账号）切过去：切过去了收起面板；要去登录页时收起面板再调 onNeedsLogin；用户取消了人机验证就留在面板上。
/// 标题右边"管理"：管理时每个账号后面一个"移除"，点了先确认再移除，添加账号先藏起来；移除当前账号等于退出登录，移除后收起面板
struct AccountSwitcher: View {
    let login: Login
    @ObservedObject var sessionStore: SessionStore
    let onNeedsLogin: (_ uid: Int, _ note: String?) -> Void
    let onAdd: () -> Void
    @State private var switching: Int?
    @State private var managing = false
    @State private var removing: Removal?
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        let accounts = sessionStore.accounts
        let current = sessionStore.session.account?.uid
        BottomPanel(dismissible: switching == nil) {
            VStack(spacing: 0) {
                ZStack {
                    Text("切换账号").textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
                    HStack {
                        Spacer(minLength: 0)
                        PlainTextButton(managing ? "完成" : "管理") { managing.toggle() }
                            .disabled(switching != nil)
                    }
                }
                .padding(.bottom, 8)
                ForEach(accounts, id: \.user.uid) { account in
                    let uid = account.user.uid
                    AccountRow(account: account, current: uid == current, switching: uid == switching, onRemove: managing ? { removing = Removal(account: account) } : nil) {
                        choose(account, current: current)
                    }
                    if !managing || uid != accounts.last?.user.uid {
                        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, accountAvatar + accountGap)
                    }
                }
                if !managing {
                    AddRow {
                        guard switching == nil else { return }
                        modal.dismiss(then: onAdd)
                    }
                }
            }
        }
        .modal(item: $removing) { removal in
            let uid = removal.account.user.uid
            let isCurrent = uid == current
            ActionPanel(
                title: "移除后这台手机上不再记着“\(nameOrUid(removal.account.user.name, uid))”，记住的密码也会删掉，再用要重新登录",
                actions: [
                    DialogAction(isCurrent ? "移除并退出登录" : "移除账号", destructive: true) {
                        login.remove(uid)
                        if isCurrent { modal.dismiss() }
                    },
                ]
            )
        }
    }

    /// 点了一个账号：管理时、正在切换时不理；是当前账号且登录着时收起面板，别的切过去
    private func choose(_ account: SavedAccount, current: Int?) {
        let uid = account.user.uid
        guard !managing, switching == nil else { return }
        if uid == current, !account.expired {
            modal.dismiss()
            return
        }
        switching = uid
        Task {
            let result = await login.switchTo(uid)
            switching = nil
            switch result {
            case .switched: modal.dismiss()
            case .cancelled: break
            case .needsLogin(let note): modal.dismiss { onNeedsLogin(uid, note) }
            }
        }
    }
}

/// 面板里的一个账号：头像、名字、等级，后面是打勾、"登录已失效"或"正在登录"；onRemove 不为 nil（管理时）后面是"移除"，这时整行点了没反应
private struct AccountRow: View {
    let account: SavedAccount
    let current: Bool
    let switching: Bool
    let onRemove: (() -> Void)?
    let action: () -> Void

    var body: some View {
        if onRemove != nil {
            content
        } else {
            Button(action: action) { content }
                .buttonStyle(.highlight)
        }
    }

    private var content: some View {
        let user = account.user
        return HStack(spacing: accountGap) {
            Avatar(uid: user.uid, size: accountAvatar)
            HStack(spacing: 8) {
                Text(nameOrUid(user.name, user.uid)).textStyle(.bodyLarge).foregroundStyle(Theme.onSurface).lineLimit(1)
                LevelTag(level: user.level)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onRemove {
                CapsuleButton("移除", size: .small, look: removeLook, action: onRemove)
            } else if switching {
                HStack(spacing: 6) {
                    ArcSpinner(size: switchingSpinner, color: Theme.primary.color)
                    Text("正在登录").textStyle(.bodySmall).foregroundStyle(Theme.outline)
                }
            } else if account.expired {
                Text("登录已失效").textStyle(.bodySmall).foregroundStyle(Theme.destructive)
            } else if current {
                Image(icon: .check).foregroundStyle(Theme.primary).accessibilityLabel("当前账号")
            }
        }
        .frame(minHeight: accountRowHeight)
        .contentShape(Rectangle())
    }
}

/// "移除"按钮：红色淡底红字
private let removeLook = ButtonLook(container: Theme.destructiveTile, content: Theme.destructive, disabledContainer: Theme.destructiveTile, disabledContent: Theme.destructive)

/// 面板最下面一行"添加账号"：灰底圆里一个加号
private struct AddRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: accountGap) {
                Image(icon: .add)
                    .foregroundStyle(Theme.primary)
                    .frame(width: accountAvatar, height: accountAvatar)
                    .background(Theme.surfaceContainerHighest, in: Circle())
                Text("添加账号").textStyle(.bodyLarge).foregroundStyle(Theme.primary)
                Spacer(minLength: 0)
            }
            .frame(minHeight: accountRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }
}
