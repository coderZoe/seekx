package com.coderzoe.seekx.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Block
import com.coderzoe.seekx.core.CodeRun
import com.coderzoe.seekx.core.CodeToken


/** 代码块：上面是语言和复制按钮，代码横向滚动，站点标出来的词照网页上色（[codeToken]）。复制后交给 onToast 一条提示 */
@Composable
internal fun CodeBlock(code: Block.Code, onToast: (Toast) -> Unit, modifier: Modifier) {
    val terminal = code.terminal
    val scheme = MaterialTheme.colorScheme
    val line = scheme.hairline
    val background = if (terminal) scheme.terminalBackground else scheme.fill
    val textColor = if (terminal) scheme.terminalText else scheme.onSurface
    val text = remember(code, scheme) { styled(code.runs, scheme::codeToken) }
    Column(
        modifier
            .fillMaxWidth()
            .clip(BOX_SHAPE)
            .background(background)
            .border(1.dp, line, BOX_SHAPE),
    ) {
        CodeHeader(if (terminal) "终端输出" else code.language ?: "代码", text.text, textColor, onToast)
        HorizontalDivider(color = line)
        Text(
            text = text,
            style = MaterialTheme.typography.code,
            color = textColor,
            softWrap = false,
            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(12.dp),
        )
    }
}

@Composable
private fun CodeHeader(label: String, code: String, color: Color, onToast: (Toast) -> Unit) {
    val copy = rememberCopyText(onToast)
    Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.faded(color), modifier = Modifier.weight(1f))
        PlainIconButton(
            onClick = { copy(label, code) },
            modifier = Modifier.size(32.dp),
        ) {
            Icon(
                painter = painterResource(R.drawable.ic_copy),
                contentDescription = "复制代码",
                tint = MaterialTheme.colorScheme.faded(color),
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

/** 代码文字的样子：终端输出用控制符给的颜色，别的代码里站点标出来的词用 tokenColor 给的颜色 */
private fun styled(runs: List<CodeRun>, tokenColor: (CodeToken) -> Color): AnnotatedString = buildAnnotatedString {
    runs.forEach { run ->
        val style = SpanStyle(
            color = run.token?.let(tokenColor) ?: terminalColor(run.rgb),
            background = terminalColor(run.background),
            fontWeight = if (run.bold) FontWeight.Bold else null,
            fontStyle = if (run.italic) FontStyle.Italic else null,
            textDecoration = if (run.underline) TextDecoration.Underline else null,
        )
        withStyle(style) { append(run.text) }
    }
}

private fun terminalColor(rgb: Int?) = rgb?.let { Color(0xFF000000 or it.toLong()) } ?: Color.Unspecified
