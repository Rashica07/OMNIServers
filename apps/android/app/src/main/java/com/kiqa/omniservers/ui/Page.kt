package com.kiqa.omniservers.ui

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.kiqa.omniservers.data.ServerStatus
import com.kiqa.omniservers.data.ServerSummary
import com.kiqa.omniservers.data.formatUptime
import kotlinx.coroutines.delay

/** One column in the middle of a wide screen (tablet, sideways), the whole width of a phone. */
internal fun Modifier.page(most: Dp = 760.dp): Modifier =
    fillMaxSize().wrapContentWidth().widthIn(max = most).fillMaxSize()

/** "2h 14m", ticking once a second while the server runs; null when it doesn't. */
@Composable
internal fun uptime(server: ServerSummary): String? {
    var now by remember { mutableLongStateOf(System.currentTimeMillis() / 1000) }
    val started = server.startedAt?.takeIf { server.status == ServerStatus.Running } ?: return null
    LaunchedEffect(started) { while (true) { now = System.currentTimeMillis() / 1000; delay(1000) } }
    return formatUptime(now - started)
}
