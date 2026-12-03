package com.coderzoe.seekx.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.ReceiveCode
import com.coderzoe.seekx.core.ReceiveStats

private val CARD_SHAPE = RoundedCornerShape(12.dp)
private val AVATAR_SIZE = 34.dp
private val STARDUST_ICON_SIZE = 15.dp
private val CODE_GAP = 10.dp
private val CODE_LINE_GAP = 4.dp
private val TAG_GAP = 6.dp
private val STACK_GAP = 8.dp

/** 正文里的收款码：细线上面是收款码自带的内容（头像、"付款 N 星辰"、一行备注、Ref ID、一次性的标签），细线下面是查站点得来的付款情况；statsShown 为 false 时没有下面那一条，为 true 而 stats 还没有时先占好位置；onPay 为 null 时没有"付款"按钮 */
@Composable
fun ReceiveCard(code: ReceiveCode, stats: ReceiveStats?, statsShown: Boolean, onPay: (() -> Unit)?, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    Surface(shape = CARD_SHAPE, color = scheme.surfaceContainerLow, modifier = modifier.fillMaxWidth()) {
        Column {
            // 按钮按本来的大小排，不撑高卡片；组件库会把小于 48 的点击范围往外扩
            CompositionLocalProvider(LocalMinimumInteractiveComponentSize provides Dp.Unspecified) {
                CodeLayout(
                    avatar = { Avatar(code.memberId, AVATAR_SIZE) },
                    amount = {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("付款 ", style = MaterialTheme.typography.bodyLarge)
                            Text("${code.amount} 星辰", style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Bold)
                            Spacer(Modifier.width(4.dp))
                            Icon(painterResource(R.drawable.ic_stardust), contentDescription = null, tint = scheme.primary, modifier = Modifier.size(STARDUST_ICON_SIZE))
                        }
                    },
                    description = { Text(code.description, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    ref = { Text("Ref ID ${code.refId}", style = MaterialTheme.typography.labelSmall, color = scheme.onSurfaceVariant, maxLines = 1) },
                    tag = { if (code.onetime) Tag("一次性", color = scheme.onPrimaryContainer, background = scheme.primaryContainer, size = TagSize.Compact) },
                    pay = { onPay?.let { CapsuleButton("付款", it, size = ButtonSize.Small, look = scheme.solidButton) } },
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                )
            }
            if (statsShown) {
                HorizontalDivider(color = scheme.hairline)
                Text(
                    text = stats?.let(::statsText).orEmpty(),
                    style = MaterialTheme.typography.bodySmall,
                    color = scheme.onSurfaceVariant,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
                )
            }
        }
    }
}

/** 收款码自带的那部分：头像，"付款 N 星辰"和备注，右边 Ref ID 在上、一次性标签和付款按钮并排在下；头像、"付款 N 星辰"和右边那栏排不进一行时（字大）竖着排：Ref ID 和一次性标签排到备注下面，付款按钮单独占满一行；备注只占剩下的宽度，太长省略 */
@Composable
private fun CodeLayout(
    avatar: @Composable () -> Unit,
    amount: @Composable () -> Unit,
    description: @Composable () -> Unit,
    ref: @Composable () -> Unit,
    tag: @Composable () -> Unit,
    pay: @Composable () -> Unit,
    modifier: Modifier = Modifier,
) {
    Layout(listOf(avatar, amount, description, ref, tag, pay), modifier.fillMaxWidth()) { parts, constraints ->
        val (avatarParts, amountParts, descriptionParts, refParts, tagParts) = parts
        val gap = CODE_GAP.roundToPx()
        val lineGap = CODE_LINE_GAP.roundToPx()
        val tagGap = TAG_GAP.roundToPx()
        val width = constraints.maxWidth
        val avatarPlaced = avatarParts.single().measure(Constraints())
        val amountPart = amountParts.single()
        val refPart = refParts.single()
        val tagPart = tagParts.firstOrNull()
        val payPart = parts.last().firstOrNull()
        val actions = listOfNotNull(tagPart, payPart)
        val actionsWidth = actions.sumOf { it.maxIntrinsicWidth(Constraints.Infinity) } + tagGap * (actions.size - 1).coerceAtLeast(0)
        val sideWidth = maxOf(refPart.maxIntrinsicWidth(Constraints.Infinity), actionsWidth)
        val inline = avatarPlaced.width + gap + amountPart.maxIntrinsicWidth(Constraints.Infinity) + gap + sideWidth <= width
        val middleWidth = (if (inline) width - avatarPlaced.width - gap * 2 - sideWidth else width - avatarPlaced.width - gap).coerceAtLeast(0)
        val amountPlaced = amountPart.measure(Constraints(maxWidth = middleWidth))
        val descriptionPlaced = descriptionParts.single().measure(Constraints(maxWidth = middleWidth))
        val tagPlaced = tagPart?.measure(Constraints())
        val tagSpace = tagPlaced?.let { it.width + tagGap } ?: 0
        val refPlaced = refPart.measure(Constraints(maxWidth = if (inline) sideWidth else (middleWidth - tagSpace).coerceAtLeast(0)))
        val payPlaced = payPart?.measure(if (inline) Constraints() else Constraints.fixedWidth(width))
        val middleX = avatarPlaced.width + gap
        if (inline) {
            val middleHeight = amountPlaced.height + descriptionPlaced.height
            val topHeight = maxOf(avatarPlaced.height, middleHeight)
            val actionsHeight = maxOf(tagPlaced?.height ?: 0, payPlaced?.height ?: 0)
            val sideHeight = refPlaced.height + if (actionsHeight > 0) lineGap + actionsHeight else 0
            val height = maxOf(topHeight, sideHeight)
            layout(width, height) {
                val top = (height - topHeight) / 2
                avatarPlaced.place(0, top + (topHeight - avatarPlaced.height) / 2)
                val middleY = top + (topHeight - middleHeight) / 2
                amountPlaced.place(middleX, middleY)
                descriptionPlaced.place(middleX, middleY + amountPlaced.height)
                val sideY = (height - sideHeight) / 2
                refPlaced.place(width - refPlaced.width, sideY)
                val actionsY = sideY + refPlaced.height + lineGap
                var right = width
                payPlaced?.let {
                    right -= it.width
                    it.place(right, actionsY + (actionsHeight - it.height) / 2)
                    right -= tagGap
                }
                tagPlaced?.let { it.place(right - it.width, actionsY + (actionsHeight - it.height) / 2) }
            }
        } else {
            val metaHeight = maxOf(refPlaced.height, tagPlaced?.height ?: 0)
            val middleHeight = amountPlaced.height + descriptionPlaced.height + metaHeight
            val topHeight = maxOf(avatarPlaced.height, middleHeight)
            val payY = topHeight + STACK_GAP.roundToPx()
            layout(width, payPlaced?.let { payY + it.height } ?: topHeight) {
                avatarPlaced.place(0, (topHeight - avatarPlaced.height) / 2)
                val middleY = (topHeight - middleHeight) / 2
                amountPlaced.place(middleX, middleY)
                descriptionPlaced.place(middleX, middleY + amountPlaced.height)
                val metaY = middleY + amountPlaced.height + descriptionPlaced.height
                refPlaced.place(middleX, metaY + (metaHeight - refPlaced.height) / 2)
                tagPlaced?.let { it.place(middleX + refPlaced.width + tagGap, metaY + (metaHeight - it.height) / 2) }
                payPlaced?.place(0, payY)
            }
        }
    }
}

/** 网页卡片下面那句话，星辰的表情写成"星辰"两字；哪一项没查到就不写那一项，和网页一样 */
private fun statsText(stats: ReceiveStats): String {
    val paid = when (stats.paid) {
        true -> "你已付款，"
        false -> "你未付款，"
        null -> ""
    }
    val total = stats.received?.let { "共计 ${it.count} 用户付款，共收到 ${it.stardust} 星辰" }.orEmpty()
    return paid + total
}
