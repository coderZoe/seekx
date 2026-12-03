package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.data.SavedAccount
import com.coderzoe.seekx.data.SwitchResult
import com.coderzoe.seekx.ui.ActionSheet
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.Avatar
import com.coderzoe.seekx.ui.BottomPanel
import com.coderzoe.seekx.ui.ButtonLook
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.DialogAction
import com.coderzoe.seekx.ui.LevelTag
import com.coderzoe.seekx.ui.PlainTextButton
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.destructiveTile
import com.coderzoe.seekx.ui.hairline
import com.coderzoe.seekx.ui.nameOrUid
import kotlinx.coroutines.launch

private val ACCOUNT_AVATAR = 40.dp
private val ACCOUNT_ROW_HEIGHT = 60.dp
private val ACCOUNT_GAP = 12.dp
private val SWITCHING_SPINNER = 14.dp

/**
 * 切换账号的底部面板：手机上记着的账号一行一个，当前账号后面打勾，登录已失效的写红字，正在切过去的那一行转圈写"正在登录"；最下面"添加账号"。
 * 点别的账号（或者登录已失效的当前账号）用 switchTo 切过去：切过去了收起面板；要去登录页时收起面板再调 onNeedsLogin；用户取消了人机验证就留在面板上。
 * 标题右边"管理"：管理时每个账号后面一个"移除"，点了先确认再用 remove 移除，添加账号先藏起来；移除当前账号等于退出登录，移除后收起面板
 */
@Composable
internal fun AccountSwitcher(
    accounts: List<SavedAccount>,
    current: Long?,
    switchTo: suspend (Long) -> SwitchResult,
    remove: (Long) -> Unit,
    onNeedsLogin: (uid: Long, note: String?) -> Unit,
    onAdd: () -> Unit,
    onDismiss: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var switching by remember { mutableStateOf<Long?>(null) }
    var managing by remember { mutableStateOf(false) }
    var removing by remember { mutableStateOf<SavedAccount?>(null) }
    BottomPanel(onDismiss, dismissible = switching == null) { modal ->
        Box(Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
            Text("切换账号", style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center, modifier = Modifier.align(Alignment.Center))
            PlainTextButton(if (managing) "完成" else "管理", { managing = !managing }, Modifier.align(Alignment.CenterEnd), enabled = switching == null)
        }
        accounts.forEach { account ->
            val uid = account.user.uid
            AccountRow(account, current = uid == current, switching = uid == switching, onRemove = { removing = account }.takeIf { managing }) {
                when {
                    managing || switching != null -> Unit
                    uid == current && !account.expired -> modal.dismiss(onDismiss)
                    else -> {
                        switching = uid
                        scope.launch {
                            val result = switchTo(uid)
                            switching = null
                            when (result) {
                                SwitchResult.Switched -> modal.dismiss(onDismiss)
                                SwitchResult.Cancelled -> Unit
                                is SwitchResult.NeedsLogin -> modal.dismiss {
                                    onDismiss()
                                    onNeedsLogin(uid, result.note)
                                }
                            }
                        }
                    }
                }
            }
            if (!managing || account != accounts.last()) {
                HorizontalDivider(Modifier.padding(start = ACCOUNT_AVATAR + ACCOUNT_GAP), color = MaterialTheme.colorScheme.hairline)
            }
        }
        if (!managing) {
            AddRow {
                if (switching == null) {
                    modal.dismiss {
                        onDismiss()
                        onAdd()
                    }
                }
            }
        }

        removing?.let { account ->
            val uid = account.user.uid
            val isCurrent = uid == current
            ActionSheet(
                title = "移除后这台手机上不再记着“${nameOrUid(account.user.name, uid)}”，记住的密码也会删掉，再用要重新登录",
                onDismiss = { removing = null },
                actions = listOf(
                    DialogAction(if (isCurrent) "移除并退出登录" else "移除账号", destructive = true) {
                        remove(uid)
                        if (isCurrent) modal.dismiss(onDismiss)
                    },
                ),
            )
        }
    }
}

/** 面板里的一个账号：头像、名字、等级，后面是打勾、"登录已失效"或"正在登录"；onRemove 不为 null（管理时）后面是"移除" */
@Composable
private fun AccountRow(account: SavedAccount, current: Boolean, switching: Boolean, onRemove: (() -> Unit)?, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    val user = account.user
    Row(
        Modifier.fillMaxWidth().heightIn(min = ACCOUNT_ROW_HEIGHT).clickable(enabled = onRemove == null, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(ACCOUNT_GAP),
    ) {
        Avatar(user.uid, ACCOUNT_AVATAR)
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                nameOrUid(user.name, user.uid),
                style = MaterialTheme.typography.bodyLarge,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
            LevelTag(user.level)
        }
        when {
            onRemove != null -> CapsuleButton(
                "移除",
                onRemove,
                size = ButtonSize.Small,
                look = ButtonLook(scheme.destructiveTile, scheme.destructive, scheme.destructiveTile, scheme.destructive),
            )
            switching -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                ArcSpinner(SWITCHING_SPINNER, scheme.primary)
                Text("正在登录", style = MaterialTheme.typography.bodySmall, color = scheme.outline)
            }
            account.expired -> Text("登录已失效", style = MaterialTheme.typography.bodySmall, color = scheme.destructive)
            current -> Icon(Icons.Filled.Check, contentDescription = "当前账号", tint = scheme.primary)
        }
    }
}

/** 面板最下面一行"添加账号"：灰底圆里一个加号 */
@Composable
private fun AddRow(onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().heightIn(min = ACCOUNT_ROW_HEIGHT).clickable(onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(ACCOUNT_GAP),
    ) {
        Box(Modifier.size(ACCOUNT_AVATAR).clip(CircleShape).background(scheme.surfaceContainerHighest), contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Add, contentDescription = null, tint = scheme.primary)
        }
        Text("添加账号", style = MaterialTheme.typography.bodyLarge, color = scheme.primary)
    }
}
