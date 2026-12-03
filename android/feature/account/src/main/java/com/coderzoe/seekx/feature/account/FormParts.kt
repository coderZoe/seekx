package com.coderzoe.seekx.feature.account

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.ui.ButtonSize
import com.coderzoe.seekx.ui.CapsuleButton
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.gained
import com.coderzoe.seekx.ui.solidButton

private val DONE_ICON = 14.dp

/** 表单里一组输入框上面的小标题，和输入框左边对齐 */
@Composable
internal fun FormCaption(text: String, modifier: Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = modifier.padding(start = 4.dp, bottom = 8.dp),
    )
}

/** 表单里交不了的原因，红色小字 */
@Composable
internal fun ErrorText(message: String, modifier: Modifier = Modifier) {
    Text(
        text = message,
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.destructive,
        modifier = modifier.padding(start = 4.dp, top = 4.dp),
    )
}

/** 表单里的一行字，按先后取一个：没做成时是红字的原因，做成了是绿勾灰字，再没有时是灰字的说明 note，都没有时收起 */
@Composable
internal fun FormResult(error: String?, done: String?, modifier: Modifier = Modifier, note: String? = null) {
    val line = error?.let { FormLine(it, FormLineKind.Failed) } ?: done?.let { FormLine(it, FormLineKind.Done) } ?: note?.let { FormLine(it, FormLineKind.Note) }
    AnimatedContent(line, modifier, transitionSpec = { fadeIn() togetherWith fadeOut() using SizeTransform(clip = false) }, label = "form line") { shown ->
        when (shown?.kind) {
            null -> Unit
            FormLineKind.Failed -> ErrorText(shown.message)
            FormLineKind.Done -> DoneText(shown.message)
            FormLineKind.Note -> NoteText(shown.message)
        }
    }
}

private enum class FormLineKind { Failed, Done, Note }

/** 一行字：说的话和是哪一种 */
private data class FormLine(val message: String, val kind: FormLineKind)

/** 灰色小字的说明，和 [ErrorText] 在同一个位置 */
@Composable
private fun NoteText(message: String) {
    Text(message, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(start = 4.dp, top = 4.dp))
}

/** 做成了的结果：绿色对勾加灰色小字，和 [ErrorText] 在同一个位置 */
@Composable
private fun DoneText(message: String, modifier: Modifier = Modifier) {
    Row(modifier.padding(start = 4.dp, top = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = MaterialTheme.colorScheme.gained, modifier = Modifier.padding(top = 1.dp).size(DONE_ICON))
        Text(message, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** 表单最下面整行宽的主按钮，working 时转圈、点了没反应，enabled 为 false 时换成不能点的颜色 */
@Composable
internal fun PrimaryButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, working: Boolean = false, enabled: Boolean = true) {
    CapsuleButton(text, onClick, modifier.fillMaxWidth(), size = ButtonSize.Large, look = MaterialTheme.colorScheme.solidButton, enabled = enabled, busy = working)
}
