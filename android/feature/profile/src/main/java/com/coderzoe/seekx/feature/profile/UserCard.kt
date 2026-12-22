package com.coderzoe.seekx.feature.profile

import android.view.View
import androidx.compose.animation.EnterExitState
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.toRect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.core.Member
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.SessionState
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.ButtonLook
import com.coderzoe.seekx.ui.CardAnchor
import com.coderzoe.seekx.ui.LevelTag
import com.coderzoe.seekx.ui.LongPressMenu
import com.coderzoe.seekx.ui.Modal
import com.coderzoe.seekx.ui.ModalMotion
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.RoleTags
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.Stat
import com.coderzoe.seekx.ui.TagBone
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.ToastHost
import com.coderzoe.seekx.ui.buttonFill
import com.coderzoe.seekx.ui.cardScrim
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.disabledContent
import com.coderzoe.seekx.ui.fadedText
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.rememberCopyText
import com.coderzoe.seekx.ui.rememberToastState
import com.coderzoe.seekx.ui.softButton
import com.coderzoe.seekx.ui.solidButton
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

private val CARD_TOP = 72.dp
private val CARD_MAX_WIDTH = 420.dp

/** 卡片离屏幕四边至少多远 */
private val CARD_MARGIN = 20.dp

/** 卡片和被点的那一块隔多远 */
private val ANCHOR_GAP = 8.dp

/** 卡片出现时从多大长到原大小 */
private const val GROW_FROM = 0.9f
private val CARD_SHAPE = RoundedCornerShape(24.dp)
private val CARD_AVATAR = 60.dp
private val IDENTITY_SHAPE = RoundedCornerShape(12.dp)

/** 还在取时几个灰块的长度：等级标签、数字、加入天数那一行 */
private val LEVEL_BONE = 32.dp
private const val JOINED_BONE = 0.7f

/** 用户概览卡片：头像、名字、等级和几项数字，下面是关注和私信，点头像和名字那一行进主页、长按弹出复制，点外面关闭；uid 为 null 时先按名字找人，没登录、看自己的卡片时没有按钮；挨着 anchor 放，没有 anchor 时停在顶部，放不下时里面上下滚动 */
@Composable
fun UserCard(
    forum: Forum,
    uid: Long?,
    name: String?,
    anchor: CardAnchor?,
    onDismiss: () -> Unit,
    onOpenProfile: (uid: Long, name: String?) -> Unit,
    onMessage: (uid: Long, name: String?) -> Unit,
) {
    val scope = rememberCoroutineScope()
    var failure by remember(uid, name) { mutableStateOf<String?>(null) }
    val state = remember(uid, name) { MemberState(forum.members, scope, forum.actionScope, uid, name) { failure = it } }
    val session by forum.login.session.collectAsStateWithLifecycle()
    val toasts = rememberToastState()
    val copy = rememberCopyText(toasts::show)
    LaunchedEffect(state) { state.load() }
    val shownName = state.member?.name ?: name

    Modal(onDismiss) { modal ->
        modal.Animated { Scrim(anchor) { modal.dismiss(onDismiss) } }
        val placement = remember { CardPlacement() }
        modal.Animated {
            val grow by transition.animateFloat({ ModalMotion.enter() }, label = "grow") { if (it == EnterExitState.PreEnter) GROW_FROM else 1f }
            CardLayout(anchor, placement) {
                Surface(
                    shape = CARD_SHAPE,
                    color = MaterialTheme.colorScheme.surfaceContainerHigh,
                    modifier = Modifier.graphicsLayer {
                        scaleX = grow
                        scaleY = grow
                        transformOrigin = placement.origin
                    },
                ) {
                    CardContent(
                        state = state,
                        failure = failure,
                        actionsShown = session is SessionState.LoggedIn && !session.isMe(state.uid),
                        onOpenProfile = { state.uid?.let { onOpenProfile(it, shownName) } },
                        onMessage = { state.uid?.let { onMessage(it, shownName) } },
                        onCopy = copy,
                    )
                }
            }
        }
        ToastHost(toasts, Modifier.align(Alignment.BottomCenter))
    }
}

/** 卡片后面的遮罩，anchor 的轮廓那里留空，被点的东西照原样亮着；点遮罩关掉卡片 */
@Composable
private fun Scrim(anchor: CardAnchor?, onClick: () -> Unit) {
    val color = MaterialTheme.colorScheme.cardScrim
    val view = LocalView.current
    Box(
        Modifier
            .fillMaxSize()
            .drawWithCache {
                val shade = Path().apply {
                    fillType = PathFillType.EvenOdd
                    addRect(size.toRect())
                    anchor?.let { addPath(it.outline, -view.screenOrigin()) }
                }
                onDrawBehind { drawPath(shade, color) }
            }
            .clickable(interactionSource = null, indication = null, onClick = onClick),
    )
}

/** 卡片摆在哪：第一次摆好时定下在锚点上面还是下面，之后不换边；origin 是卡片从哪里长出来，正对锚点 */
private class CardPlacement {
    var above: Boolean? = null
    var origin by mutableStateOf(TransformOrigin(0.5f, 0f))
}

/** 摆卡片：有锚点时放在它上面，上面放不下就放下面，都放不下时放空间大的那边，左右以它为中心、不出屏幕，没有锚点时停在顶部；只用没被挡住的地方，离四边至少 [CARD_MARGIN]；第一次摆好以后不换边 */
@Composable
private fun CardLayout(anchor: CardAnchor?, placement: CardPlacement, content: @Composable () -> Unit) {
    val view = LocalView.current
    val safe = WindowInsets.safeDrawing
    Layout(content, Modifier.fillMaxSize()) { measurables, constraints ->
        val margin = CARD_MARGIN.roundToPx()
        val left = safe.getLeft(this, layoutDirection) + margin
        val right = constraints.maxWidth - safe.getRight(this, layoutDirection) - margin
        val top = safe.getTop(this) + margin
        val bottom = constraints.maxHeight - safe.getBottom(this) - margin
        val width = min(right - left, CARD_MAX_WIDTH.roundToPx()).coerceAtLeast(0)
        val box = anchor?.bounds?.translate(-view.screenOrigin())
        if (box == null) {
            val y = safe.getTop(this) + CARD_TOP.roundToPx()
            val card = measurables.single().measure(Constraints.fixedWidth(width).copy(maxHeight = (bottom - y).coerceAtLeast(0)))
            return@Layout layout(constraints.maxWidth, constraints.maxHeight) { card.place(left + (right - left - width) / 2, y) }
        }
        val gap = ANCHOR_GAP.roundToPx()
        val spaceBelow = (bottom - box.bottom.roundToInt() - gap).coerceAtLeast(0)
        val spaceAbove = (box.top.roundToInt() - gap - top).coerceAtLeast(0)
        val decided = placement.above
        val room = when (decided) {
            null -> max(spaceAbove, spaceBelow)
            true -> spaceAbove
            false -> spaceBelow
        }
        val card = measurables.single().measure(Constraints.fixedWidth(width).copy(maxHeight = room))
        val above = decided ?: (card.height <= spaceAbove || spaceAbove >= spaceBelow).also { placement.above = it }
        val x = (box.center.x - width / 2f).roundToInt().coerceIn(left, max(left, right - width))
        val y = if (above) box.top.roundToInt() - gap - card.height else box.bottom.roundToInt() + gap
        placement.origin = TransformOrigin(((box.center.x - x) / width).coerceIn(0f, 1f), if (above) 1f else 0f)
        layout(constraints.maxWidth, constraints.maxHeight) { card.place(x, y) }
    }
}

/** 这个界面在屏幕上的左上角，用来把屏幕坐标的锚点换成窗口里的位置 */
private fun View.screenOrigin(): Offset {
    val at = IntArray(2)
    getLocationOnScreen(at)
    return Offset(at[0].toFloat(), at[1].toFloat())
}

/** actionsShown 为 false 时没有下面的关注和私信 */
@Composable
private fun CardContent(
    state: MemberState,
    failure: String?,
    actionsShown: Boolean,
    onOpenProfile: () -> Unit,
    onMessage: () -> Unit,
    onCopy: (label: String, text: String) -> Unit,
) {
    val member = state.member
    val variant = MaterialTheme.colorScheme.onSurfaceVariant
    val waiting = state.lookup == MemberLookup.Waiting
    Skeleton(active = waiting) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(20.dp)) {
            val uid = state.uid
            LongPressMenu(
                actions = uid?.let { copyActions(it, member?.name ?: state.name, onCopy) }.orEmpty(),
                longPressLabel = "复制",
                modifier = Modifier.fillMaxWidth(),
                onClick = onOpenProfile.takeIf { uid != null },
                shape = IDENTITY_SHAPE,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(state.uid, CARD_AVATAR)
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = nameOrUid(member?.name ?: state.name, state.uid),
                            style = MaterialTheme.typography.headlineSmall,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Spacer(Modifier.height(4.dp))
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            state.uid?.let { Text("uid $it", style = MaterialTheme.typography.bodySmall, color = variant) }
                            when {
                                member != null -> LevelTag(member.level)
                                waiting -> TagBone(LEVEL_BONE)
                            }
                            member?.roles?.takeIf { it.isNotEmpty() }?.let { RoleTags(it, Modifier.weight(1f, fill = false)) }
                        }
                    }
                    if (state.uid != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = MaterialTheme.colorScheme.outline)
                }
            }
            member?.bio?.let { bio ->
                Spacer(Modifier.height(14.dp))
                Text(bio, style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.height(14.dp))
            when (val lookup = state.lookup) {
                is MemberLookup.Found -> {
                    Counts(lookup.member)
                    Spacer(Modifier.height(8.dp))
                    Text(
                        text = listOfNotNull(joinedText(lookup.member), "主题帖 ${lookup.member.posts}", "评论 ${lookup.member.comments}").joinToString(" · "),
                        style = MaterialTheme.typography.bodyMedium,
                        color = variant,
                    )
                }
                MemberLookup.NotFound -> Text("不存在该用户", style = MaterialTheme.typography.bodyMedium, color = variant)
                is MemberLookup.Failed -> Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(lookup.reason, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.destructive, modifier = Modifier.weight(1f))
                    PlainTextButton("重试", state::load)
                }
                MemberLookup.Waiting -> {
                    Counts(null)
                    Spacer(Modifier.height(8.dp))
                    TextBone(MaterialTheme.typography.bodyMedium, Modifier.fillMaxWidth(JOINED_BONE))
                }
            }
            if (state.lookup == MemberLookup.NotFound) return@Column
            if (actionsShown) {
                Spacer(Modifier.height(20.dp))
                FollowAndMessage(
                    followed = member?.followed == true,
                    followEnabled = member != null,
                    following = state.following,
                    onFollow = state::toggleFollow,
                    onMessage = onMessage,
                    looks = MaterialTheme.colorScheme.cardActions,
                    messageEnabled = state.uid != null,
                )
            }
            failure?.let {
                Spacer(Modifier.height(10.dp))
                Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.destructive)
            }
        }
    }
}

/** 关注、粉丝、鸡腿、星辰四个数字，放不下时整项换行。member 为 null 时还在取，数字是灰块 */
@Composable
private fun Counts(member: Member?) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Stat(member?.follows, "关注", waiting = member == null)
        Stat(member?.fans, "粉丝", waiting = member == null)
        Stat(member?.coin, "鸡腿", waiting = member == null)
        Stat(member?.stardust, "星辰", waiting = member == null)
    }
}

/** 卡片上关注、私信的颜色：关注是主色实心，已关注是灰底淡字，私信是灰底主色字 */
private val ColorScheme.cardActions: ProfileActionLooks
    get() = ProfileActionLooks(follow = solidButton, followed = ButtonLook(buttonFill, fadedText, buttonFill, disabledContent), message = softButton)
