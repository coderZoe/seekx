package com.coderzoe.seekx.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.ReadLimit

private val AUTHOR_AVATAR = 18.dp

/** 一个帖子的摘要：最多两行的标题，下面一行是作者、分区、阅读等级和 time；标题和作者名里的 highlight 标成主题色 */
@Composable
fun PostBrief(
    title: String,
    authorUid: Long?,
    authorName: String?,
    category: String?,
    readLimit: ReadLimit?,
    time: String?,
    modifier: Modifier = Modifier,
    highlight: String = "",
) {
    val mark = MaterialTheme.colorScheme.primary
    val author = nameOrUid(authorName, authorUid)
    val leading: @Composable () -> Unit = {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (author.isNotEmpty()) {
                Avatar(authorUid, AUTHOR_AVATAR)
                Text(
                    text = highlighted(author, highlight, mark),
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
            }
            category?.let { Tag(it) }
            readLimit?.let { ReadLimitTag(it) }
        }
    }
    Column(modifier) {
        Text(
            text = highlighted(title, highlight, mark),
            style = MaterialTheme.typography.bodyLarge,
            fontWeight = FontWeight.Medium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        val line = Modifier.fillMaxWidth().padding(top = 7.dp)
        if (time == null) Row(line) { leading() } else SplitRow(line, leading = leading, trailing = { MetaText(time) })
    }
}

/** text 里和 query 一样的字（不分大小写）标成 color */
private fun highlighted(text: String, query: String, color: Color): AnnotatedString = buildAnnotatedString {
    append(text)
    if (query.isEmpty()) return@buildAnnotatedString
    var from = 0
    while (true) {
        val at = text.indexOf(query, from, ignoreCase = true)
        if (at < 0) break
        addStyle(SpanStyle(color = color), at, at + query.length)
        from = at + query.length
    }
}
