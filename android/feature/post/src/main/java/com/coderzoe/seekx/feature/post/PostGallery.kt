package com.coderzoe.seekx.feature.post

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.Saver
import com.coderzoe.seekx.data.BlockList
import com.coderzoe.seekx.ui.ImageViewer

/** 点开看的那张图：在第 floor 层，不在楼层正文里时为 null */
internal data class ImageAt(val floor: Int?, val url: String) {
    companion object {
        val Saver = Saver<ImageAt?, List<Any?>>(
            save = { at -> at?.let { listOf(it.floor, it.url) } },
            restore = { ImageAt(it[0] as Int?, it[1] as String) },
        )
    }
}

/** 帖子里看图：显示着的楼层里的图片左右滑着看，停在最后一张时往后取楼层，连着 [GALLERY_EMPTY_PAGES] 页没有新图时停下 */
@Composable
internal fun PostGallery(feed: PostFeed, blocks: BlockList, folding: Boolean, onlyOp: Boolean, at: ImageAt, onDismiss: () -> Unit) {
    val visibility = remember(blocks, folding, feed.content.unfolded) { FloorVisibility(blocks, folding, feed.content.unfolded) }
    /** 看的时候前面又接上了几页，那几页的图不算进来，正看着的还是第几张不变 */
    val from = rememberSaveable { feed.content.comments.firstOrNull()?.floor ?: 0 }
    val images = remember(feed.content, visibility, onlyOp) { galleryImages(feed.content, visibility, onlyOp, from) }
    val start = remember { images.indexOfFirst { it.url == at.url && (at.floor == null || it.floor == at.floor) } }
    var emptyPages by remember { mutableIntStateOf(0) }
    LaunchedEffect(images.size) { emptyPages = 0 }
    if (start < 0) {
        ImageViewer(at.url, onDismiss)
    } else {
        ImageViewer(images.map { it.url }, start, onDismiss, loadingMore = feed.loading) {
            if (emptyPages < GALLERY_EMPTY_PAGES && feed.canLoadNext) {
                emptyPages++
                feed.loadNext()
            }
        }
    }
}
