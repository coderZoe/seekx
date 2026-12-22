package com.coderzoe.seekx.feature.account

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.coderzoe.seekx.core.SignInRecord
import com.coderzoe.seekx.data.AccountSecurity
import com.coderzoe.seekx.data.Forum
import com.coderzoe.seekx.data.userMessage
import com.coderzoe.seekx.ui.GroupCard
import com.coderzoe.seekx.ui.GroupTitle
import com.coderzoe.seekx.ui.GroupedPage
import com.coderzoe.seekx.ui.SettingDivider
import com.coderzoe.seekx.ui.SettingStatus
import com.coderzoe.seekx.ui.ValueRow
import com.coderzoe.seekx.ui.Work
import com.coderzoe.seekx.ui.relativeTime

/** 最近登录页：照网页设置页"最近登录的ip地址"，每行一个地址和多久以前登录的 */
@Composable
fun SignInHistoryScreen(forum: Forum, onBack: () -> Unit) {
    val vm: SignInHistoryViewModel = viewModel { SignInHistoryViewModel(forum.accountSecurity) }
    val scroll = rememberScrollState()
    GroupedPage("最近登录", onBack, scroll) { padding ->
        Column(Modifier.padding(padding).fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            GroupTitle("最近登录的ip地址")
            GroupCard {
                val records = vm.records
                if (records == null) {
                    SettingStatus(vm.failure, vm::load)
                } else {
                    records.forEachIndexed { index, record ->
                        if (index > 0) SettingDivider()
                        ValueRow(record.ip, relativeTime(record.time))
                    }
                }
            }
        }
    }
}

/** 最近登录页的数据：打开时取一次，取不到时写原因、能重试 */
internal class SignInHistoryViewModel(private val security: AccountSecurity) : ViewModel() {
    /** 取到的登录记录，还没取到时为 null */
    var records by mutableStateOf<List<SignInRecord>?>(null)
        private set

    /** 取不到时给用户看的原因 */
    var failure by mutableStateOf<String?>(null)
        private set

    private val loading = Work(viewModelScope, Throwable::userMessage) { failure = it }

    init {
        load()
    }

    fun load() {
        failure = null
        loading.restart { records = security.signInHistory() }
    }
}
