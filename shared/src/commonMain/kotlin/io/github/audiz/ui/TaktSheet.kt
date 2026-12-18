package io.github.audiz.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

internal val LocalTaktStyle = staticCompositionLocalOf { false }

// Keep the existing dialog controls and gesture handlers inside the iOS sheet.
@Composable
internal fun TaktSheet(
    onDismissRequest: () -> Unit,
    properties: DialogProperties,
    content: @Composable () -> Unit
) {
    if (!LocalTaktStyle.current) {
        Dialog(onDismissRequest = onDismissRequest, properties = properties) { content() }
        return
    }
    Dialog(onDismissRequest = onDismissRequest, properties = properties) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
            Box(Modifier.matchParentSize().clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null, onClickLabel = "Закрыть", onClick = onDismissRequest
            ))
            Surface(
                modifier = Modifier.widthIn(max = 680.dp).fillMaxWidth()
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
                    .padding(top = 12.dp),
                shape = RoundedCornerShape(topStart = 26.dp, topEnd = 26.dp),
                color = MaterialTheme.colorScheme.surface
            ) {
                Column(Modifier.fillMaxWidth().navigationBarsPadding().imePadding(),
                    horizontalAlignment = Alignment.CenterHorizontally) {
                    Spacer(Modifier.padding(vertical = 9.dp).size(36.dp, 5.dp)
                        .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.22f), RoundedCornerShape(3.dp)))
                    Box(Modifier.weight(1f, fill = false).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
                        content()
                    }
                }
            }
        }
    }
}
