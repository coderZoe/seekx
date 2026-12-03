package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.ProxyKind
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.FormField
import com.coderzoe.seekx.ui.LocalAppToasts
import com.coderzoe.seekx.ui.PasswordField
import com.coderzoe.seekx.ui.Segmented
import com.coderzoe.seekx.ui.Toast
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.pageWidth

private val FIELD_GAP = 10.dp

/** 端口框的宽度，放得下五位数 */
private val PORT_WIDTH = 104.dp

/**
 * 代理服务器页：类型、地址和端口、用户名和密码（代理要求时才填），打开时填着存过的；保存不了的原因写在保存上面，
 * 保存后改用 App 代理，回到网络配置页提示"已保存"
 */
@Composable
fun ProxyServerScreen(forum: Forum, onBack: () -> Unit) {
    val network = forum.network
    val saved = remember { network.proxyServer.value }
    var kind by rememberSaveable { mutableStateOf(saved?.kind ?: ProxyKind.Http) }
    val host = rememberTextFieldState(saved?.host.orEmpty())
    val port = rememberTextFieldState(saved?.port?.toString().orEmpty())
    val username = rememberTextFieldState(saved?.username.orEmpty())
    val password = rememberTextFieldState(saved?.password.orEmpty())
    var problem by rememberSaveable { mutableStateOf<String?>(null) }
    val toasts = LocalAppToasts.current
    val scroll = rememberScrollState()
    val save = {
        problem = network.saveProxy(kind, host.text.toString(), port.text.toString(), username.text.toString(), password.text.toString())
        if (problem == null) {
            toasts?.show(Toast.done("已保存"))
            onBack()
        }
    }

    Scaffold(
        topBar = {
            TopBar(
                title = { Text("代理服务器") },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().imePadding().verticalScroll(scroll).padding(horizontal = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            val width = Modifier.pageWidth()
            FormCaption("类型", width.padding(top = 12.dp))
            Segmented(ProxyKind.entries, kind, ProxyKind::label, { kind = it }, width)
            FormCaption("服务器", width.padding(top = 20.dp))
            Row(width, horizontalArrangement = Arrangement.spacedBy(FIELD_GAP)) {
                FormField(
                    host,
                    Modifier.weight(1f),
                    placeholder = "地址",
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Next, autoCorrectEnabled = false),
                )
                FormField(port, Modifier.width(PORT_WIDTH), placeholder = "端口", keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Next))
            }
            FormCaption("用户名和密码（代理要求时才填）", width.padding(top = 20.dp))
            FormField(username, width, placeholder = "用户名", keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next, autoCorrectEnabled = false))
            Spacer(Modifier.height(FIELD_GAP))
            PasswordField(password, width, placeholder = "密码", onKeyboardAction = save)
            Column(width.padding(top = 16.dp, bottom = 24.dp)) {
                FormResult(problem, done = null)
                Spacer(Modifier.height(8.dp))
                PrimaryButton("保存", save)
            }
        }
    }
}
