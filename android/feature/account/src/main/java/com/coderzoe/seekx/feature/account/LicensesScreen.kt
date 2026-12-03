package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GROUP_CARD_GAP
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.groupedBackground
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** 开源许可页：app 用到的开源代码和图标，每行写它的许可证，点了看原文 */
@Composable
fun LicensesScreen(onBack: () -> Unit, onOpen: (String) -> Unit) {
    LicensesPage("开源许可", onBack) {
        GroupCard {
            OPEN_SOURCE.forEachIndexed { index, item ->
                if (index > 0) SettingDivider()
                ValueRow(item.name, item.license) { onOpen(item.name) }
            }
        }
    }
}

/** 一项的许可证原文：标题是项目名，正文先写项目的版权声明，下面是许可证；name 是开源许可页上的名字 */
@Composable
fun LicenseScreen(name: String, onBack: () -> Unit) {
    val item = OPEN_SOURCE.first { it.name == name }
    val resources = LocalResources.current
    val paragraphs by produceState<List<String>?>(null, item) {
        value = withContext(Dispatchers.IO) {
            listOfNotNull(item.notice) + licenseParagraphs(resources.openRawResource(item.text).bufferedReader().use { it.readText() })
        }
    }
    TextPage(item.name, paragraphs?.map { TextBlock(it) }, onBack)
}

/** 开源许可页的样子：标题栏下面一张卡，内容长了能滚 */
@Composable
private fun LicensesPage(title: String, onBack: () -> Unit, content: @Composable () -> Unit) {
    val scroll = rememberScrollState()
    Scaffold(
        topBar = {
            TopBar(
                title = { Text(title) },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(
            Modifier.padding(padding).fillMaxSize().verticalScroll(scroll).padding(top = 12.dp, bottom = GROUP_CARD_GAP),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            content()
        }
    }
}

/** 许可证原文按空行分段，段里折好的行接成一行、去掉开头的缩进；只由 = 或 - 组成的行是标题下的横线和分隔线，在那里分段，不显示 */
private fun licenseParagraphs(text: String): List<String> {
    val paragraphs = mutableListOf<String>()
    val lines = mutableListOf<String>()
    fun endParagraph() {
        if (lines.isNotEmpty()) paragraphs += lines.joinToString(" ")
        lines.clear()
    }
    text.lineSequence().map(String::trim).forEach { line ->
        if (line.isEmpty() || line.all { it == '=' || it == '-' }) endParagraph() else lines += line
    }
    endParagraph()
    return paragraphs
}
