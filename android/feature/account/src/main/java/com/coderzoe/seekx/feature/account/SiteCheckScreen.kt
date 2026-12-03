package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.coderzoe.seekx.data.CheckedSite
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.HostCheck
import com.coderzoe.seekx.data.SiteStatus
import com.coderzoe.seekx.data.StepResult
import com.coderzoe.seekx.ui.BackButton
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.SETTING_ICON_SIZE
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingRow
import com.coderzoe.seekx.ui.TopBar
import com.coderzoe.seekx.ui.destructive
import com.coderzoe.seekx.ui.gained
import com.coderzoe.seekx.ui.groupedBackground
import com.coderzoe.seekx.ui.onAccent

private val MARK_SIZE = 22.dp
private val MARK_GLYPH = 16.dp

/** 一个站点上次测出来的每一步：每个域名一组，组名是域名，下面是走到的每一步，通的打绿勾、卡住的打红叉 */
@Composable
fun SiteCheckScreen(forum: Forum, site: CheckedSite, onBack: () -> Unit) {
    val sites by forum.network.sites.collectAsStateWithLifecycle()
    val hosts = (sites.getValue(site) as? SiteStatus.Checked)?.hosts.orEmpty()
    val scroll = rememberScrollState()

    Scaffold(
        topBar = {
            TopBar(
                title = { Text(site.label) },
                navigation = { BackButton(onBack) },
                lined = scroll.canScrollBackward,
                color = MaterialTheme.colorScheme.groupedBackground,
            )
        },
        containerColor = MaterialTheme.colorScheme.groupedBackground,
    ) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            hosts.forEach { HostSteps(it) }
            Spacer(Modifier.height(16.dp))
        }
    }
}

@Composable
private fun HostSteps(host: HostCheck) {
    GroupTitle(host.host)
    GroupCard {
        host.steps.forEachIndexed { index, step ->
            if (index > 0) SettingDivider(indented = true)
            val failed = step is StepResult.Failed
            SettingRow(step.step.title, icon = { StepMark(passed = !failed) }, subtitle = host.detail(step), warning = failed) {}
        }
    }
}

/** 一步前面的圆：通了绿底白勾，没通红底白叉；占的宽度和设置行的图标一样 */
@Composable
private fun StepMark(passed: Boolean) {
    val scheme = MaterialTheme.colorScheme
    Box(Modifier.size(SETTING_ICON_SIZE), contentAlignment = Alignment.Center) {
        Box(Modifier.size(MARK_SIZE).background(if (passed) scheme.gained else scheme.destructive, CircleShape), contentAlignment = Alignment.Center) {
            Icon(if (passed) Icons.Filled.Check else Icons.Filled.Close, contentDescription = if (passed) "通" else "没通", tint = scheme.onAccent, modifier = Modifier.size(MARK_GLYPH))
        }
    }
}
