package com.coderzoe.seekx.feature.account

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.R as UiR
import com.coderzoe.seekx.ui.SearchField
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.TileIcon
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.amberAccent
import com.coderzoe.seekx.ui.blueAccent
import com.coderzoe.seekx.ui.greenAccent
import com.coderzoe.seekx.ui.greyAccent
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.groupedCard
import com.coderzoe.seekx.ui.indigoAccent
import com.coderzoe.seekx.ui.purpleAccent
import com.coderzoe.seekx.ui.redAccent
import com.coderzoe.seekx.ui.slateAccent
import com.coderzoe.seekx.ui.tealAccent

/** 搜索层出现和收起时淡入淡出多久，和首页搜索一样 */
private const val FADE_MS = 200

private val RESULT_ROW_HEIGHT = 60.dp
private val RESULT_PADDING = 16.dp
private val RESULT_ICON_GAP = 14.dp

/** 没搜到时那句话离搜索框多远 */
private val EMPTY_TOP = 72.dp

/** "我"页那一行前面的图标块，设置搜索的结果照它所在那一组用同一个 */
@Composable
internal fun SettingGroup.Tile() {
    val scheme = MaterialTheme.colorScheme
    when (this) {
        SettingGroup.Collections -> TileIcon(painterResource(R.drawable.ic_row_star), scheme.amberAccent)
        SettingGroup.History -> TileIcon(painterResource(R.drawable.ic_row_history), scheme.purpleAccent)
        SettingGroup.Blocks -> TileIcon(painterResource(UiR.drawable.ic_block), scheme.redAccent)
        SettingGroup.Tools -> TileIcon(painterResource(R.drawable.ic_row_widgets), scheme.blueAccent)
        SettingGroup.General -> TileIcon(painterResource(R.drawable.ic_row_tune), scheme.indigoAccent)
        SettingGroup.Notifications -> TileIcon(painterResource(R.drawable.ic_row_notifications), scheme.redAccent)
        SettingGroup.Security -> TileIcon(painterResource(R.drawable.ic_row_shield), scheme.tealAccent)
        SettingGroup.Appearance -> TileIcon(painterResource(R.drawable.ic_row_contrast), scheme.indigoAccent)
        SettingGroup.Network -> TileIcon(painterResource(R.drawable.ic_row_language), scheme.greenAccent)
        SettingGroup.Cache -> TileIcon(painterResource(R.drawable.ic_row_clean), scheme.greyAccent)
        SettingGroup.About -> TileIcon(painterResource(R.drawable.ic_row_info), scheme.slateAccent)
        SettingGroup.Account -> TileIcon(rememberVectorPainter(Icons.Filled.Person), scheme.primary)
    }
}

/**
 * "我"页的设置搜索：页面底色盖住整个"我"页的一层，出现和收起时淡入淡出，下面点不到。上面是返回和搜索框，打字就在 items 里搜（[searchSettings]）；
 * 结果一项一行：所在那一组的图标块、标题（对上的字用主题色）、下面小字写在哪；没搜到时写一句。点一项调 onPick，这一层留着，从那一页回来还是这些结果。
 * 框里没字时弹出键盘，有字时（比如从结果那一页回来）不弹
 */
@Composable
internal fun SettingsSearch(visible: Boolean, items: List<SettingItem>, onPick: (SettingItem) -> Unit, onClose: () -> Unit) {
    // 关掉再打开时从空的框开始
    var query by rememberSaveable(visible) { mutableStateOf("") }
    AnimatedVisibility(visible, enter = fadeIn(tween(FADE_MS)), exit = fadeOut(tween(FADE_MS))) {
        val focusManager = LocalFocusManager.current
        val found = remember(items, query) { searchSettings(items, query) }

        fun close() {
            focusManager.clearFocus()
            onClose()
        }

        BackHandler(enabled = visible, onBack = ::close)
        Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.groupedBackground).pointerInput(Unit) { detectTapGestures {} }) {
            TopBar(
                title = {
                    SearchField(query = query, onQueryChange = { query = it }, placeholder = "搜索设置", focus = query.isEmpty(), container = MaterialTheme.colorScheme.groupedCard)
                },
                navigation = { BackButton(::close, contentDescription = "退出搜索") },
                centered = false,
                color = Color.Transparent,
            )
            Column(
                Modifier.fillMaxSize().imePadding().navigationBarsPadding().verticalScroll(rememberScrollState()),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                when {
                    query.isBlank() -> Unit
                    found.isEmpty() -> Text(
                        "没有找到相关设置",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.outline,
                        modifier = Modifier.padding(top = EMPTY_TOP),
                    )
                    else -> GroupCard(Modifier.padding(top = 4.dp, bottom = GROUP_CARD_GAP)) {
                        found.forEachIndexed { index, item ->
                            if (index > 0) SettingDivider(indented = true)
                            ResultRow(item, query) {
                                focusManager.clearFocus()
                                onPick(item)
                            }
                        }
                    }
                }
            }
        }
    }
}

/** 结果里的一行：图标块，标题（query 对上的那段用主题色），下面小字写在哪 */
@Composable
private fun ResultRow(item: SettingItem, query: String, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().heightIn(min = RESULT_ROW_HEIGHT).clickable(onClick = onClick).padding(horizontal = RESULT_PADDING, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(RESULT_ICON_GAP),
    ) {
        item.group.Tile()
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(marked(item.title, query.trim(), scheme.primary), style = MaterialTheme.typography.bodyLarge)
            Text(item.path, style = MaterialTheme.typography.bodySmall, color = scheme.outline)
        }
    }
}

/** title 里 query 对上的那一段（不分大小写，第一处）换成 color，没对上时原样 */
private fun marked(title: String, query: String, color: Color): AnnotatedString {
    val start = if (query.isEmpty()) -1 else title.indexOf(query, ignoreCase = true)
    if (start < 0) return AnnotatedString(title)
    return buildAnnotatedString {
        append(title.substring(0, start))
        withStyle(SpanStyle(color = color)) { append(title.substring(start, start + query.length)) }
        append(title.substring(start + query.length))
    }
}
