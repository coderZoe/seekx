import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 商家标志的格子最窄多宽，一行能放几个就放几个
private let providerMinWidth: CGFloat = 150
private let providerHeight: CGFloat = 64
private let providerLogoHeight: CGFloat = 36
private let tileRadius: CGFloat = 12
private let tileGap: CGFloat = 10

private let friendAvatar: CGFloat = 34
private let friendAvatarRadius: CGFloat = 8
private let friendRowStart: CGFloat = 16
private let friendAvatarGap: CGFloat = 12
private let outsideIcon: CGFloat = 18

/// 合作商家和友站链接这两页的数据：第一次出现时取一次，取不到时记下原因、能重试
@Observable
final class PartnerModel<Page> {
    private(set) var page: Page?

    /// 取不到时给用户看的原因
    private(set) var failure: String?

    @ObservationIgnored private let fetch: () async throws -> Page
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var opened = false

    init(fetch: @escaping () async throws -> Page) {
        self.fetch = fetch
    }

    /// 不写成 isolated：Xcode 26 的编译器在最低支持 iOS 17 时，优化泛型类的 isolated deinit 会崩溃，正式版编不出来；停掉任务在哪个线程上都行
    deinit {
        task?.cancel()
    }

    func open() {
        guard !opened else { return }
        opened = true
        load()
    }

    func load() {
        failure = nil
        task?.cancel()
        task = Task { [weak self, fetch] in
            do {
                let page = try await fetch()
                self?.page = page
            } catch {
                if !(error is CancellationError) { self?.failure = error.userMessage }
            }
        }
    }
}

/// 合作商家：照网页的合作商家页，一格一个商家的标志，点了进商家的主页；最下面是网页写的申请方式
public struct ProvidersScreen: View {
    private let onBack: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    private let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    @State private var model: PartnerModel<ProvidersPage>

    public init(
        forum: Forum,
        onBack: @escaping () -> Void,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        onOpenPost: @escaping (_ postId: Int, _ floor: Int?) -> Void
    ) {
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
        self.onOpenPost = onOpenPost
        _model = State(initialValue: PartnerModel { [partners = forum.partners] in try await partners.providers() })
    }

    public var body: some View {
        PartnerPage(title: "合作商家", model: model, onBack: onBack, onOpenProfile: onOpenProfile, onOpenPost: onOpenPost) { page, links in
            VStack(spacing: 0) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: providerMinWidth), spacing: tileGap)], spacing: tileGap) {
                    ForEach(Array(page.providers.enumerated()), id: \.offset) { _, provider in
                        ProviderTile(provider: provider) { onOpenProfile(provider.uid, provider.name) }
                    }
                }
                PartnerNote(note: page.note, links: links)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .pageWidth()
        }
    }
}

/// 友站链接：照网页的友站链接页，一行一个友站的头像、名字和网址，点了在浏览器打开；最下面是网页写的交换友链方式
public struct FriendsScreen: View {
    private let onBack: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    private let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    @State private var model: PartnerModel<FriendsPage>

    public init(
        forum: Forum,
        onBack: @escaping () -> Void,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        onOpenPost: @escaping (_ postId: Int, _ floor: Int?) -> Void
    ) {
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
        self.onOpenPost = onOpenPost
        _model = State(initialValue: PartnerModel { [partners = forum.partners] in try await partners.friends() })
    }

    public var body: some View {
        PartnerPage(title: "友站链接", model: model, onBack: onBack, onOpenProfile: onOpenProfile, onOpenPost: onOpenPost) { page, links in
            VStack(spacing: 0) {
                GroupCard {
                    ForEach(Array(page.sites.enumerated()), id: \.offset) { index, site in
                        if index > 0 {
                            Rectangle()
                                .fill(Theme.hairline)
                                .frame(height: 1)
                                .padding(.leading, friendRowStart + friendAvatar + friendAvatarGap)
                        }
                        FriendRow(site: site) { links.openOutside(site.url) }
                    }
                }
                PartnerNote(note: page.note, links: links)
                    .padding(.horizontal, 16)
                    .pageWidth()
            }
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
    }
}

/// 两页共用的外框：标题栏，取到后是 content，取到前转圈，取不到时写原因、能重试。
/// content 的第二个参数是说明里的链接怎么打开：站内的帖子在 app 里打开，用户主页进主页，站外的交给系统
private struct PartnerPage<Page, Content: View>: View {
    let title: String
    let model: PartnerModel<Page>
    let onBack: () -> Void
    let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    @ViewBuilder let content: (Page, ContentContext) -> Content
    @State private var toasts = ToastState()
    @State private var imageSizes = ImageSizes()
    @State private var blockStates = BlockStates()
    @State private var scrolled = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text(title).textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                if let page = model.page {
                    content(page, links)
                } else if let failure = model.failure {
                    ListNote(failure, action: "重试", perform: model.load).padding(.top, 32)
                } else {
                    ListLoading().padding(.top, 24)
                }
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
        .task { model.open() }
    }

    private var links: ContentContext {
        var context = ContentContext(
            openFloor: { _ in },
            openPost: onOpenPost,
            openUser: nil,
            openOutside: { [openURL, toasts] in openURL.outside($0, toasts: toasts) },
            openImage: { [openURL, toasts] url, _ in openURL.outside(url, toasts: toasts) },
            toasts: toasts,
            uids: [:],
            imageSizes: imageSizes,
            blockStates: blockStates
        )
        context.openProfile = { onOpenProfile($0, nil) }
        return context
    }
}

/// 一格商家：标志垫的底上是标志，没有标志或加载不出来时写名字
private struct ProviderTile: View {
    let provider: Provider
    let action: () -> Void
    @Environment(\.siteImage) private var load
    @State private var logo: LoadedImage?
    @State private var failed = false

    var body: some View {
        Button(action: action) {
            ZStack {
                if let logo {
                    LoadedImageView(logo, contentMode: .scaleAspectFit).frame(height: providerLogoHeight)
                } else if provider.logo == nil || failed {
                    Text(provider.name).textStyle(.titleSmall).foregroundStyle(Theme.onLogoTile).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: providerHeight)
            .padding(.horizontal, 12)
            .background(Theme.logoTile)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .clipShape(RoundedRectangle(cornerRadius: tileRadius))
        .accessibilityLabel(provider.name)
        .task(id: provider.logo) {
            guard let url = provider.logo else { return }
            logo = await load(url, nil)
            failed = logo == nil
        }
    }
}

/// 一行友站：圆角方块的头像，名字和网址，右边是在外面打开的图标
private struct FriendRow: View {
    let site: FriendSite
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                SiteImage(url: site.avatar)
                    .frame(width: friendAvatar, height: friendAvatar)
                    .background(Theme.softFill)
                    .clipShape(RoundedRectangle(cornerRadius: friendAvatarRadius))
                VStack(alignment: .leading, spacing: 0) {
                    Text(site.name).textStyle(.bodyLarge).foregroundStyle(Theme.onSurface).lineLimit(1)
                    Text(site.address).textStyle(.bodySmall).foregroundStyle(Theme.outline).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, friendAvatarGap)
                Image(icon: .openInNew)
                    .sized(outsideIcon)
                    .foregroundStyle(Theme.outline)
                    .padding(.leading, 8)
            }
            .padding(.leading, friendRowStart)
            .padding(.trailing, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }
}

/// 页面最下面网页写的那段说明，居中，里面的链接照网页的去处打开
private struct PartnerNote: View {
    let note: [Inline]
    let links: ContentContext

    var body: some View {
        if !note.isEmpty {
            RichText(note, style: .bodySmall, context: links)
                .environment(\.contentTextColor, Theme.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
        }
    }
}
