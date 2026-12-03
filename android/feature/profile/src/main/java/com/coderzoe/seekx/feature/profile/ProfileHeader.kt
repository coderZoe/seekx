package com.coderzoe.seekx.feature.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.ButtonPress
import com.coderzoe.seekx.ui.LevelTag
import com.coderzoe.seekx.ui.LongPressMenu
import com.coderzoe.seekx.ui.PlainPress
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.RoleTags
import com.coderzoe.seekx.ui.Skeleton
import com.coderzoe.seekx.ui.Stat
import com.coderzoe.seekx.ui.Tag
import com.coderzoe.seekx.ui.TagBone
import com.coderzoe.seekx.ui.TextBone
import com.coderzoe.seekx.ui.nameOrUid
import com.coderzoe.seekx.ui.number

private val AVATAR_SIZE = 76.dp
private val FILL_SHAPE = RoundedCornerShape(10.dp)

/** 还在取时几个灰块的长度：加入天数、等级标签、数字、一句话介绍 */
private val JOINED_BONE = 56.dp
private val TAG_BONE_WIDTH = 36.dp
private const val BIO_BONE = 0.7f
private const val NO_BIO = "这个人很懒，什么都没写"

/** 自己主页上四项数字点开的页：我的关注和粉丝（站点不给别人的名单）、鸡腿记录、星辰记录 */
internal class OwnPages(val onOpenFollows: (FollowTab) -> Unit, val onOpenCoins: () -> Unit, val onOpenStardust: () -> Unit)

/** 主页顶部这一块用到的信息和操作 */
internal class HeaderInfo(
    val uid: Long,
    /** 打开主页时已经知道的名字，只知道 uid 时为 null */
    val name: String?,
    val lookup: MemberLookup,
    /** 有没有关注、私信这两个按钮：登录后看别人的主页才有 */
    val actionsShown: Boolean,
    val following: Boolean,
    /** 我屏蔽了这个人 */
    val blocked: Boolean,
)

/** 主页顶部：大头像、名字、uid 和加入天数、等级和身份、一句话介绍、四项数字，看别人的主页时再加关注和私信；点头像看大头像，长按名字那一块弹出复制，交给 onCopy；colors 是渐变底，topSpace 给顶栏留位置，bottomSpace 是下面标签栏盖住的高度，visibleTop 是顶栏下沿在头部里的位置，own 是自己主页上四项数字点开的页 */
@Composable
internal fun ProfileHeader(
    info: HeaderInfo,
    colors: List<Color>,
    topSpace: Dp,
    bottomSpace: Dp,
    visibleTop: () -> Float,
    onFollow: () -> Unit,
    onMessage: () -> Unit,
    onCopy: (label: String, text: String) -> Unit,
    onRetry: () -> Unit,
    own: OwnPages?,
) {
    val scheme = MaterialTheme.colorScheme
    val member = info.lookup.member
    val waiting = info.lookup == MemberLookup.Waiting
    var viewingAvatar by rememberSaveable { mutableStateOf(false) }
    if (viewingAvatar) AvatarViewer(info.uid) { viewingAvatar = false }
    CompositionLocalProvider(LocalContentColor provides scheme.onProfileHeader) {
        Skeleton(active = waiting) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(Brush.verticalGradient(colors))
                    .drawWithContent { clipRect(top = visibleTop()) { this@drawWithContent.drawContent() } }
                    .padding(top = topSpace, bottom = bottomSpace + 20.dp)
                    .padding(horizontal = 20.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(
                        info.uid,
                        AVATAR_SIZE,
                        Modifier
                            .clickable(onClickLabel = "看大头像", interactionSource = null, indication = ButtonPress) { viewingAvatar = true }
                            .border(2.dp, scheme.onProfileHeader, CircleShape),
                    )
                    Spacer(Modifier.width(16.dp))
                    Column(Modifier.weight(1f)) {
                        val shownName = member?.name ?: info.name
                        LongPressMenu(copyActions(info.uid, shownName, onCopy), longPressLabel = "复制") {
                            Column {
                                Text(
                                    text = nameOrUid(shownName, info.uid),
                                    color = scheme.onProfileHeader,
                                    style = MaterialTheme.typography.headlineSmall,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                val uidLine = listOfNotNull("uid ${info.uid}", member?.let(::joinedText)).joinToString(" · ")
                                Row(Modifier.padding(top = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(uidLine, color = scheme.onProfileHeaderVariant, style = MaterialTheme.typography.bodySmall)
                                    if (waiting) {
                                        Text("·", color = scheme.onProfileHeaderVariant, style = MaterialTheme.typography.bodySmall)
                                        TextBone(MaterialTheme.typography.bodySmall, Modifier.width(JOINED_BONE))
                                    }
                                }
                            }
                        }
                        if (member != null) {
                            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                LevelTag(member.level, onDark = true)
                                if (info.blocked) Tag("已屏蔽", color = scheme.profileHeaderDanger, background = scheme.profileHeaderDangerFill)
                                if (member.roles.isNotEmpty()) RoleTags(member.roles, Modifier.weight(1f, fill = false), onDark = true)
                            }
                        } else if (waiting) {
                            TagBone(TAG_BONE_WIDTH, Modifier.padding(top = 8.dp))
                        }
                    }
                }
                Spacer(Modifier.height(16.dp))
                Box(Modifier.fillMaxWidth().clip(FILL_SHAPE).background(scheme.profileHeaderFill).padding(horizontal = 12.dp, vertical = 10.dp)) {
                    val bio = member?.bio
                    if (waiting) {
                        TextBone(MaterialTheme.typography.bodyMedium, Modifier.fillMaxWidth(BIO_BONE))
                    } else {
                        Text(
                            text = bio ?: if (member != null) NO_BIO else "",
                            minLines = 1,
                            color = if (bio != null) scheme.onProfileHeader else scheme.onProfileHeaderVariant,
                            style = MaterialTheme.typography.bodyMedium,
                            fontStyle = if (bio == null) FontStyle.Italic else null,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
                Spacer(Modifier.height(16.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    HeaderStat(member?.follows, "关注", waiting, own?.let { { it.onOpenFollows(FollowTab.Following) } })
                    HeaderStat(member?.fans, "粉丝", waiting, own?.let { { it.onOpenFollows(FollowTab.Followers) } })
                    HeaderStat(member?.coin, "鸡腿", waiting, own?.onOpenCoins)
                    HeaderStat(member?.stardust, "星辰", waiting, own?.onOpenStardust)
                }
                (info.lookup as? MemberLookup.Failed)?.let { failed ->
                    Row(Modifier.padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(failed.reason, color = scheme.onProfileHeader, style = MaterialTheme.typography.bodySmall, modifier = Modifier.weight(1f))
                        PlainTextButton("重试", onRetry, color = scheme.onProfileHeader)
                    }
                }
                if (info.actionsShown) {
                    Spacer(Modifier.height(18.dp))
                    FollowAndMessage(
                        followed = member?.followed == true,
                        followEnabled = member != null,
                        following = info.following,
                        onFollow = onFollow,
                        onMessage = onMessage,
                        looks = scheme.profileHeaderActions,
                    )
                }
            }
        }
    }
}

/** 头部深色底上的一项数字，onClick 不为 null 时可以点，见 [OwnPages] */
@Composable
private fun HeaderStat(value: Int?, label: String, waiting: Boolean, onClick: (() -> Unit)? = null) {
    val scheme = MaterialTheme.colorScheme
    Stat(
        value = value,
        label = label,
        waiting = waiting,
        modifier = if (onClick != null) Modifier.clickable(interactionSource = null, indication = PlainPress, onClick = onClick) else Modifier,
        numberStyle = MaterialTheme.typography.number,
        color = scheme.onProfileHeader,
        labelColor = scheme.onProfileHeaderVariant,
    )
}

