package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.Email
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.ButtonLook
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.TextMenuAction

private val BUTTON_GAP = 10.dp

/** 关注和私信这一排的颜色：没关注时的"关注"、关注了以后的"已关注"、"私信" */
internal class ProfileActionLooks(val follow: ButtonLook, val followed: ButtonLook, val message: ButtonLook)

/** 主页头部和用户卡片上的关注、私信，一样宽：没关注时"关注"是实心的，关注了以后"已关注"变灰；followEnabled 为 false 时关注不能点，following 是在等站点回应 */
@Composable
internal fun FollowAndMessage(
    followed: Boolean,
    followEnabled: Boolean,
    following: Boolean,
    onFollow: () -> Unit,
    onMessage: () -> Unit,
    looks: ProfileActionLooks,
    messageEnabled: Boolean = true,
) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(BUTTON_GAP)) {
        CapsuleButton(
            text = if (followed) "已关注" else "关注",
            onClick = onFollow,
            modifier = Modifier.weight(1f),
            look = if (followed) looks.followed else looks.follow,
            icon = rememberVectorPainter(if (followed) Icons.Filled.Check else Icons.Filled.Add),
            enabled = followEnabled,
            busy = following,
        )
        CapsuleButton(
            text = "私信",
            onClick = onMessage,
            modifier = Modifier.weight(1f),
            look = looks.message,
            icon = rememberVectorPainter(Icons.Outlined.Email),
            enabled = messageEnabled,
        )
    }
}

/** 长按名字时的两项，照 QQ 资料页：复制 uid、复制用户名；还不知道名字时只有复制 uid */
internal fun copyActions(uid: Long, name: String?, onCopy: (label: String, text: String) -> Unit): List<TextMenuAction> =
    listOfNotNull(
        TextMenuAction("复制 uid") { onCopy("uid", uid.toString()) },
        name?.let { TextMenuAction("复制用户名") { onCopy("用户名", it) } },
    )
