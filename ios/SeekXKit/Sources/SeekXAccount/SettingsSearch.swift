import SeekXData
import SeekXUI
import SwiftUI

private let resultRowHeight: CGFloat = 60
private let resultIconGap: CGFloat = 14
/// 没搜到时那句话离搜索框多远
private let emptyTop: CGFloat = 72

/// "我"页的设置搜索：用页面底色盖住整个"我"页（连底部栏）的一层，由放"我"页的外壳盖上去，出现和收起用 `fade`。上面是返回和搜索框，打字就在设置清单里搜；
/// 结果一项一行：所在那一组的图标块、标题（对上的字用主题色）、下面小字写在哪；没搜到时写一句。点一项：在"我"页上的交给 onFocus（标题），
/// 别的页交给 onOpen，这一层留着，从那一页回来还是这些结果。框里没字时弹出键盘
public struct SettingsSearch: View {
    /// 搜索层出现和收起时淡入淡出，和首页搜索一样
    public static let fade = Animation.easeInOut(duration: 0.2)

    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var settings: Settings
    @Binding private var query: String
    private let onOpen: (AccountEntry) -> Void
    private let onFocus: (String) -> Void
    private let onClose: () -> Void
    @FocusState private var focused: Bool

    public init(
        forum: Forum,
        query: Binding<String>,
        onOpen: @escaping (AccountEntry) -> Void,
        onFocus: @escaping (String) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        settings = forum.settings
        _query = query
        self.onOpen = onOpen
        self.onFocus = onFocus
        self.onClose = onClose
    }

    public var body: some View {
        let found = searchSettings(searchable, query)
        VStack(spacing: 0) {
            TopBar(centered: false, color: Theme.groupedBackground) {
                SearchField(query: $query, placeholder: "搜索设置", focused: $focused, container: Theme.groupedCard)
            } navigation: {
                BackButton(label: "退出搜索", action: onClose)
            }
            ScrollView {
                Group {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        EmptyView()
                    } else if found.isEmpty {
                        Text("没有找到相关设置")
                            .textStyle(.bodyMedium)
                            .foregroundStyle(Theme.outline)
                            .padding(.top, emptyTop)
                    } else {
                        GroupCard {
                            ForEach(Array(found.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { SettingDivider(indented: true) }
                                ResultRow(item: item, query: query) { pick(item) }
                            }
                        }
                        .padding(.top, 4)
                        .padding(.bottom, groupCardGap)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Theme.groupedBackground)
        .onAppear { if query.isEmpty { focused = true } }
    }

    /// 现在能搜的：没登录时去掉要登录的，快捷功能里不能用的去掉
    private var searchable: [SettingItem] {
        let session = sessionStore.session
        let tools = QuickTool.available(loggedIn: sessionStore.session.user != nil, secondTab: settings.secondTab)
        return settingItems.filter { item in
            (session.account != nil || !item.needsLogin) && (item.tool.map(tools.contains) ?? true)
        }
    }

    private func pick(_ item: SettingItem) {
        focused = false
        switch item.place {
        case .here(let row): onFocus(row)
        case .there(let entry): onOpen(entry)
        }
    }
}

/// 结果里的一行：图标块，标题（query 对上的那段用主题色），下面小字写在哪
private struct ResultRow: View {
    let item: SettingItem
    let query: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: resultIconGap) {
                item.group.tile
                VStack(alignment: .leading, spacing: 2) {
                    Text(marked).textStyle(.bodyLarge).foregroundStyle(Theme.onSurface)
                    Text(item.path).textStyle(.bodySmall).foregroundStyle(Theme.outline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: resultRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }

    /// 标题里 query 对上的那一段（不分大小写，第一处）换成主题色，没对上时原样
    private var marked: AttributedString {
        var title = AttributedString(item.title)
        let words = query.trimmingCharacters(in: .whitespaces)
        if !words.isEmpty, let range = title.range(of: words, options: .caseInsensitive) {
            title[range].foregroundColor = Theme.primary.color
        }
        return title
    }
}
