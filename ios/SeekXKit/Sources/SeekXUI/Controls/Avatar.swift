import SeekXCore
import SwiftUI

extension EnvironmentValues {
    /// 按地址取站点的图，取不到时为 nil；第二个参数不为 nil 时，比它宽的图缩到这么多像素宽（正文里的大图只解到显示用得上的大小）。
    /// app 最外层从数据层接过来
    @Entry public var siteImage: @MainActor @Sendable (String, Int?) async -> LoadedImage? = { _, _ in nil }

    /// 按地址取站点的图原来的文件，存进相册用，取不到时为 nil；app 最外层从数据层接过来
    @Entry public var siteImageFile: @MainActor @Sendable (String) async -> Data? = { _ in nil }

    /// 这个地址向站点核对出换了几次图，换了一次显示着的就重新取一次；app 最外层从数据层接过来
    @Entry public var siteImageVersions: [String: Int] = [:]
}

/// 一个人的头像：圆形，取到之前是浅灰的圆；uid 为 nil 时只有浅灰的圆
public struct Avatar: View {
    private let uid: Int?
    private let size: CGFloat

    public init(uid: Int?, size: CGFloat) {
        self.uid = uid
        self.size = size
    }

    public var body: some View {
        SiteImage(url: uid.map(NodeSeek.avatarUrl))
            .frame(width: size, height: size)
            .background(Theme.surfaceVariant)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/// 站点的一张图，填满给的大小、多出来的裁掉，动图会动；取到之前什么都不画。站点上换了图时，取到新的再换下旧的
public struct SiteImage: View {
    private let url: String?
    @Environment(\.siteImage) private var load
    @Environment(\.siteImageVersions) private var versions
    @State private var picture: LoadedImage?
    @State private var shownUrl: String?

    public init(url: String?) {
        self.url = url
    }

    public var body: some View {
        Color.clear
            .overlay {
                if let picture {
                    LoadedImageView(picture, contentMode: .scaleAspectFill)
                }
            }
            .clipped()
            .task(id: Shown(url: url, version: url.flatMap { versions[$0] } ?? 0)) {
                if shownUrl != url {
                    picture = nil
                    shownUrl = url
                }
                guard let url, let loaded = await load(url, nil), !Task.isCancelled else { return }
                picture = loaded
            }
    }

    private struct Shown: Equatable {
        let url: String?
        let version: Int
    }
}
