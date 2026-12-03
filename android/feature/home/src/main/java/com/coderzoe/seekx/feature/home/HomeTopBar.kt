package com.coderzoe.seekx.feature.home

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import com.coderzoe.seekx.core.Sort
import com.coderzoe.seekx.ui.PlainIconButton
import com.coderzoe.seekx.ui.TopBar

/** 顶栏：分区抽屉入口、当前分区、排序菜单、搜索；canSearch 为 false 时（没登录）没有搜索；lined 见 [TopBar] */
@Composable
internal fun HomeTopBar(
    title: String,
    sort: Sort,
    canSearch: Boolean,
    lined: Boolean,
    onOpenDrawer: () -> Unit,
    onSelectSort: (Sort) -> Unit,
    onOpenSearch: () -> Unit,
) {
    TopBar(
        title = { SortedTitle(title, sort, afterButton = true, onSelectSort) },
        navigation = { PlainIconButton(onClick = onOpenDrawer) { Icon(Icons.Filled.Menu, contentDescription = "选择分区") } },
        actions = {
            if (canSearch) PlainIconButton(onClick = onOpenSearch) { Icon(Icons.Filled.Search, contentDescription = "搜索") }
        },
        centered = false,
        lined = lined,
    )
}
