import SeekXCore
import SeekXUI
import SwiftUI

/// 点开看的那张图：在第 floor 层，不在楼层正文里时为 nil
struct ImageAt: Identifiable {
    let id = UUID()
    let floor: Int?
    let url: String
}

/// 帖子里看图：显示着的楼层里的图片左右滑着看，停在最后一张时往后取楼层，连着 `galleryEmptyPages` 页没有新图时停下。
/// 点的图不在楼层正文里（比如签名里的）时只看这一张
struct PostGallery: View {
    @ObservedObject var feed: PostFeed
    let visibility: FloorVisibility
    let onlyOp: Bool
    let at: ImageAt
    /// 往后取了几页还没有新图
    @State private var emptyPages = 0

    var body: some View {
        let images = galleryImages(feed.content, visibility: visibility, onlyOp: onlyOp)
        if let start = images.firstIndex(where: { $0.url == at.url && (at.floor == nil || $0.floor == at.floor) }) {
            ImageViewer(urls: images.map(\.url), start: start, loadingMore: feed.loading) {
                guard emptyPages < galleryEmptyPages, feed.canLoadNext else { return }
                emptyPages += 1
                feed.loadNext()
            }
            .onChange(of: images.count) { _ in emptyPages = 0 }
        } else {
            ImageViewer(url: at.url)
        }
    }
}
