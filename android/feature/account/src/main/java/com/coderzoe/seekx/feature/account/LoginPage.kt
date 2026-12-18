package com.coderzoe.seekx.feature.account

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.WebSignIn
import com.coderzoe.seekx.ui.ArcSpinner
import com.coderzoe.seekx.ui.PlainTextButton

private val SPINNER_SIZE = 24.dp
private val BLOCKED_ICON = 44.dp

/**
 * 站点的网页，在网页中登录和注册用。打开之前先问网页连不连得上站点（网页和原生请求不走同一条路时网页照手机的网络连，常常连不上），连不上时说明要在手机上开代理；
 * 登录成功后回调一次 onLoggedIn；网页意外退出时换一个新的页面从头开始。uid 是要重新登录的手机上记着的账号，不是时为 null
 */
@Composable
internal fun LoginPage(forum: Forum, way: WebSignIn, uid: Long?, onClose: () -> Unit, onLoggedIn: () -> Unit) {
    val loggedIn by rememberUpdatedState(onLoggedIn)
    var generation by remember { mutableIntStateOf(0) }
    val reachable by produceState<Boolean?>(null) { value = forum.login.webSignInReachable() }
    BackHandler(onBack = onClose)
    Surface(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().safeDrawingPadding()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(if (way == WebSignIn.Register) "注册" else "在网页中登录", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                PlainTextButton("关闭", onClose)
            }
            when (reachable) {
                null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { ArcSpinner(SPINNER_SIZE, MaterialTheme.colorScheme.primary) }
                false -> PagesBlocked()
                true -> {
                    val page = remember(way, generation) { forum.login.openWebSignIn(way, uid, onLoggedIn = { loggedIn() }, onGone = { generation++ }) }
                    key(page) { AndroidView(factory = { page.view }, onRelease = { page.destroy() }, modifier = Modifier.fillMaxSize()) }
                }
            }
        }
    }
}

/** 站点的网页连不上：页面中间说明，要在手机上开代理 */
@Composable
private fun PagesBlocked() {
    val scheme = MaterialTheme.colorScheme
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(painterResource(R.drawable.ic_public_off), contentDescription = null, tint = scheme.outline, modifier = Modifier.size(BLOCKED_ICON))
        Spacer(Modifier.height(12.dp))
        Text("打不开站点的网页", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = scheme.onSurface)
        Spacer(Modifier.height(6.dp))
        Text("网页只照手机的网络连，请在手机上开代理后再试", style = MaterialTheme.typography.bodyMedium, color = scheme.onSurfaceVariant)
    }
}
