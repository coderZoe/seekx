import SwiftUI

/// 图片取到之前占位的高度
private let imagePlaceholderHeight: CGFloat = 180

/// 正文图片：按原图的宽度显示，比容器宽时缩到容器宽，记下尺寸，滑回来时先按它占好位置；图片到之前是呼吸的占位。
/// 按容器的宽度解图，只缩不放
struct ContentImage: View {
    let url: String
    let alt: String
    let context: ContentContext
    @Environment(\.siteImage) private var load
    @Environment(\.displayScale) private var displayScale
    @State private var width: CGFloat = 0
    @State private var image: LoadedImage?
    @State private var failed = false

    var body: some View {
        Button { context.openImage(url, context.floor) } label: { picture }
            .buttonStyle(.highlight)
            .clipShape(RoundedRectangle(cornerRadius: boxRadius))
            .accessibilityLabel(alt.isEmpty ? "图片" : alt)
            .accessibilityAddTraits(.isImage)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .task(id: decodeWidth) { await fetch() }
    }

    /// 按多少像素宽解图：容器有多宽、乘上屏幕的倍数
    private var decodeWidth: Int {
        Int((width * displayScale).rounded(.up))
    }

    private var picture: some View {
        frame
            .overlay {
                if let image {
                    LoadedImageView(image, contentMode: .scaleAspectFit)
                } else if failed {
                    MetaText("图片加载失败")
                } else {
                    Skeleton { Bone(Rectangle()) }
                }
            }
            .background(Theme.softFill)
    }

    /// 图片占的地方：知道原图大小时按它的比例，最宽到原图的宽度；还不知道时占满宽度、先给一个固定的高度
    @ViewBuilder
    private var frame: some View {
        if let size = context.imageSizes[url], size.width > 0, size.height > 0 {
            Color.clear
                .aspectRatio(size.width / size.height, contentMode: .fit)
                .frame(maxWidth: size.width)
        } else {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: imagePlaceholderHeight)
        }
    }

    private func fetch() async {
        guard decodeWidth > 0 else { return }
        let loaded = await load(url, decodeWidth)
        guard !Task.isCancelled else { return }
        if let loaded {
            image = loaded
            failed = false
            context.imageSizes.record(url, loaded.still.size)
        } else if image == nil {
            failed = true
        }
    }
}
