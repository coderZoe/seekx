package com.coderzoe.seekx.feature.home

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.coderzoe.seekx.core.Category
import com.coderzoe.seekx.ui.drawerSurface
import com.coderzoe.seekx.ui.selectedRow

private val DRAWER_WIDTH = 280.dp
private val DRAWER_SHAPE = RoundedCornerShape(topEnd = 22.dp, bottomEnd = 22.dp)
private val ROW_SHAPE = RoundedCornerShape(12.dp)
private val ROW_HEIGHT = 48.dp
private val ICON_SIZE = 22.dp

/** 分区的图标，和网页侧边栏一样。站点新增了这里没有的分区时不显示图标 */
private val ICONS = mapOf(
    "daily" to R.drawable.ic_category_daily,
    "tech" to R.drawable.ic_category_tech,
    "info" to R.drawable.ic_category_info,
    "review" to R.drawable.ic_category_review,
    "trade" to R.drawable.ic_category_trade,
    "carpool" to R.drawable.ic_category_carpool,
    "promotion" to R.drawable.ic_category_promotion,
    "life" to R.drawable.ic_category_life,
    "dev" to R.drawable.ic_category_dev,
    "photo-share" to R.drawable.ic_category_photo_share,
    "expose" to R.drawable.ic_category_expose,
    "inside" to R.drawable.ic_category_inside,
    "meaningless" to R.drawable.ic_category_meaningless,
    "sandbox" to R.drawable.ic_category_sandbox,
)

/** 分区抽屉，照苹果 iPad 上邮件、备忘录的侧边栏：每个分区一行，当前的分区铺一层淡主色、字和图标变主色，不显示管理员专用分区；滑出、压暗、关掉交给组件库的抽屉，这里只画面板 */
@Composable
internal fun CategoryDrawer(categories: List<Category>, selected: Category?, onSelect: (Category?) -> Unit) {
    Column(
        Modifier
            .fillMaxHeight()
            .width(DRAWER_WIDTH)
            .clip(DRAWER_SHAPE)
            .background(MaterialTheme.colorScheme.drawerSurface)
            .verticalScroll(rememberScrollState())
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Vertical + WindowInsetsSides.Start))
            .padding(12.dp),
    ) {
        DrawerRow("全部", R.drawable.ic_category_all, selected == null) { onSelect(null) }
        categories.forEach { category ->
            DrawerRow(category.name, ICONS[category.key], selected?.key == category.key) { onSelect(category) }
        }
    }
}

@Composable
private fun DrawerRow(name: String, @DrawableRes icon: Int?, selected: Boolean, onClick: () -> Unit) {
    val scheme = MaterialTheme.colorScheme
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = ROW_HEIGHT)
            .clip(ROW_SHAPE)
            .then(if (selected) Modifier.background(scheme.selectedRow) else Modifier)
            .selectable(selected = selected, role = Role.Tab, onClick = onClick)
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(painterResource(icon), contentDescription = null, tint = if (selected) scheme.primary else scheme.onSurfaceVariant, modifier = Modifier.size(ICON_SIZE))
        } else {
            Spacer(Modifier.size(ICON_SIZE))
        }
        Text(
            name,
            style = MaterialTheme.typography.bodyLarge,
            color = if (selected) scheme.primary else scheme.onSurface,
            fontWeight = if (selected) FontWeight.SemiBold else null,
        )
    }
}
