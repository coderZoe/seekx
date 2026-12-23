package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.Dp
import coil3.compose.AsyncImage

@Composable
fun Avatar(uid: Long?, size: Dp, modifier: Modifier = Modifier) {
    val circle = modifier.size(size).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant)
    if (uid == null) {
        Box(circle)
    } else {
        AsyncImage(
            model = rememberAvatarRequest(uid),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = circle,
        )
    }
}
