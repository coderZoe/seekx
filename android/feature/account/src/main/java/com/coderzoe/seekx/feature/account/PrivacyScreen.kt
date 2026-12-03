package com.coderzoe.seekx.feature.account

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.platform.LocalResources
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** 条文里以它开头的一段是小标题 */
private const val HEADING_MARK = "## "

/** 隐私政策：条文在 res/raw/privacy_policy.txt，空行分段，"## " 开头的一段是小标题，最后一段是更新日期，排在正文后面靠右 */
@Composable
fun PrivacyScreen(onBack: () -> Unit) {
    val resources = LocalResources.current
    val paragraphs by produceState<List<String>?>(null) {
        value = withContext(Dispatchers.IO) {
            resources.openRawResource(R.raw.privacy_policy).bufferedReader().use { it.readText() }
                .split(Regex("\n\\s*\n")).map(String::trim).filter(String::isNotEmpty)
        }
    }
    val blocks = paragraphs?.dropLast(1)?.map {
        if (it.startsWith(HEADING_MARK)) TextBlock(it.removePrefix(HEADING_MARK), heading = true) else TextBlock(it)
    }
    TextPage("隐私政策", blocks, onBack, footnote = paragraphs?.lastOrNull())
}
