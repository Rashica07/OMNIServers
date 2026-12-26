package com.kiqa.omniservers.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.kiqa.omniservers.data.LinkState
import com.kiqa.omniservers.data.ServerStatus
import com.kiqa.omniservers.data.ServerSummary
import com.kiqa.omniservers.data.UiState
import com.kiqa.omniservers.design.ButtonKind
import com.kiqa.omniservers.design.CornerGame
import com.kiqa.omniservers.design.Corners
import com.kiqa.omniservers.design.EmptyBox
import com.kiqa.omniservers.design.EvenButtons
import com.kiqa.omniservers.design.LinkNotice
import com.kiqa.omniservers.design.Notice
import com.kiqa.omniservers.design.OmniButton
import com.kiqa.omniservers.design.OmniCard
import com.kiqa.omniservers.design.OmniColor
import com.kiqa.omniservers.design.OmniIcon
import com.kiqa.omniservers.design.OmniIconButton
import com.kiqa.omniservers.design.OmniMark
import com.kiqa.omniservers.design.OmniText
import com.kiqa.omniservers.design.OmniType
import com.kiqa.omniservers.design.PowerButton
import com.kiqa.omniservers.design.SkeletonList
import com.kiqa.omniservers.design.StatePill
import com.kiqa.omniservers.design.StatusSquare
import com.kiqa.omniservers.design.Tone
import com.kiqa.omniservers.design.runningLine

@Composable
fun ServersScreen(
    state: UiState,
    onOpen: (ServerSummary) -> Unit,
    onToggle: (ServerSummary) -> Unit,
    onSettings: () -> Unit,
    onRetry: () -> Unit,
) {
    val broken = state.link == LinkState.Offline || state.link == LinkState.Rejected
    Column(Modifier.statusBarsPadding().navigationBarsPadding().page(most = 1180.dp)) {
        Row(
            Modifier.fillMaxWidth().padding(start = 16.dp, end = 12.dp, top = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            OmniMark(size = 32.dp)
            OmniText("OMNIServers", Modifier.weight(1f), style = OmniType.cardTitle, maxLines = 1)
            OmniIconButton(OmniIcon.Sliders, onSettings, label = "Settings")
        }
        Column(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Column {
                OmniText("Servers", style = OmniType.title)
                if (state.loaded && state.servers.isNotEmpty()) {
                    OmniText(
                        runningLine(state.servers.count { it.status == ServerStatus.Running }, state.servers.size),
                        style = OmniType.body, color = OmniColor.inkDim,
                    )
                }
            }
            // When the link is broken the alert below says so, with what to do about it.
            if (!broken) LinkNotice(state.link, state.connectionLabel, state.demo)
        }

        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val rows = CornerGame.rows(state.servers.size, width = maxWidth.value - 32f, least = 260f, most = 3)
            val corners = CornerGame.block(rows)
            val starts = rows.runningFold(0, Int::plus)

            LazyColumn(
                Modifier.fillMaxWidth(),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp),
            ) {
                if (broken) item(key = "offline") { OfflineAlert(state.link, onRetry, onSettings, Modifier.padding(bottom = 12.dp)) }
                if (!state.loaded && state.link == LinkState.Connecting) item(key = "loading") { SkeletonList() }
                itemsIndexed(rows, key = { r, count -> state.servers.subList(starts[r], starts[r] + count).joinToString("|") { it.id } }) { r, count ->
                    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp)) {
                        repeat(count) { i ->
                            val server = state.servers[starts[r] + i]
                            ServerCard(
                                server, corners[starts[r] + i],
                                onOpen = { onOpen(server) }, onToggle = { onToggle(server) },
                                modifier = Modifier.weight(1f).fillMaxHeight(),
                            )
                        }
                    }
                }
                if (state.loaded && state.servers.isEmpty() && state.link == LinkState.Online) {
                    item(key = "empty") {
                        EmptyBox(OmniIcon.Server, "No servers yet", "Create one in OMNIServers on your computer and it will show up here.")
                    }
                }
            }
        }
    }
}

/** As the Mac's Overview card: square, name, state, what it is; then Start or Stop beside Open, sharing the width. */
@Composable
private fun ServerCard(server: ServerSummary, corners: Corners, onOpen: () -> Unit, onToggle: () -> Unit, modifier: Modifier = Modifier) {
    OmniCard(modifier, corners = corners, onClick = onOpen) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    StatusSquare(server.status)
                    OmniText(server.name, Modifier.weight(1f), style = OmniType.cardTitle, maxLines = 2)
                    StatePill(server.status)
                }
                val time = uptime(server)
                OmniText(
                    listOfNotNull("${server.software} · ${server.ramLabel}", time?.let { "up $it" }).joinToString(" · "),
                    style = OmniType.description, maxLines = 2,
                )
            }
            if (server.needsEula) Notice("Accept the EULA on your computer first", tone = Tone.Warn)
            EvenButtons {
                PowerButton(server.status, onToggle, compact = true)
                OmniButton("Open", onOpen, kind = ButtonKind.Secondary, compact = true)
            }
        }
    }
}

@Composable
private fun OfflineAlert(link: LinkState, onRetry: () -> Unit, onSettings: () -> Unit, modifier: Modifier = Modifier) {
    Notice(
        title = if (link == LinkState.Rejected) "Your computer doesn't recognise this pairing" else "Can't reach your computer",
        message = if (link == LinkState.Rejected) "The pairing code was changed or switched off. Pair again from OMNIServers → Settings → Remote API."
        else "Check that OMNIServers is open on your computer, that “Allow other devices” is on, and that both are on the same Wi-Fi.",
        tone = Tone.Bad,
        modifier = modifier,
    ) {
        EvenButtons {
            OmniButton("Try again", onRetry, compact = true)
            OmniButton("Connection", onSettings, kind = ButtonKind.Secondary, compact = true)
        }
    }
}
