package com.kiqa.omniservers.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import com.kiqa.omniservers.data.ConsoleLine
import com.kiqa.omniservers.data.LogLevel
import com.kiqa.omniservers.data.PlayerList
import com.kiqa.omniservers.data.ServerStatus
import com.kiqa.omniservers.data.ServerSummary
import com.kiqa.omniservers.data.formatUptime
import com.kiqa.omniservers.design.ButtonGroup
import com.kiqa.omniservers.design.ButtonKind
import com.kiqa.omniservers.design.CornerGame
import com.kiqa.omniservers.design.Corners
import com.kiqa.omniservers.design.EmptyBox
import com.kiqa.omniservers.design.EvenButtons
import com.kiqa.omniservers.design.Icon
import com.kiqa.omniservers.design.Motion
import com.kiqa.omniservers.design.Notice
import com.kiqa.omniservers.design.OmniButton
import com.kiqa.omniservers.design.OmniCard
import com.kiqa.omniservers.design.OmniColor
import com.kiqa.omniservers.design.OmniField
import com.kiqa.omniservers.design.OmniIcon
import com.kiqa.omniservers.design.OmniIconButton
import com.kiqa.omniservers.design.OmniShape
import com.kiqa.omniservers.design.OmniText
import com.kiqa.omniservers.design.OmniType
import com.kiqa.omniservers.design.PlayerAvatar
import com.kiqa.omniservers.design.PowerButton
import com.kiqa.omniservers.design.StatePill
import com.kiqa.omniservers.design.Tone
import com.kiqa.omniservers.design.buttonBesideName
import com.kiqa.omniservers.design.pressable
import com.kiqa.omniservers.design.quickCommandRows
import com.kiqa.omniservers.design.statusWord

private val Tabs = listOf("Overview", "Console", "Players")

@Composable
fun DetailScreen(
    server: ServerSummary?,
    console: List<ConsoleLine>,
    players: PlayerList,
    onBack: () -> Unit,
    onToggle: (ServerSummary) -> Unit,
    onSend: (String) -> Unit,
    onToast: (String) -> Unit,
) {
    var tab by rememberSaveable { mutableIntStateOf(0) }
    Column(Modifier.statusBarsPadding().navigationBarsPadding().imePadding().page()) {
        DetailHeader(server, onBack, onToggle)
        Spacer(Modifier.height(16.dp))
        ButtonGroup(Tabs, tab, { tab = it }, Modifier.padding(horizontal = 16.dp))
        Spacer(Modifier.height(12.dp))

        if (server == null) {
            EmptyBox(OmniIcon.Server, "Server not found", "This server isn't on your computer any more.", Modifier.padding(horizontal = 16.dp))
        } else {
            val change = pageChange()
            AnimatedContent(targetState = tab, transitionSpec = { change }, label = "tab", modifier = Modifier.weight(1f)) { t ->
                when (t) {
                    0 -> OverviewTab(server, players)
                    1 -> ConsoleTab(server, console, onSend, onToast)
                    else -> PlayersTab(server, players, onSend, onToast)
                }
            }
        }
    }
}

/** Back, the name and state, and Start / Stop at the top right, or below them where there is no room beside. */
@Composable
private fun DetailHeader(server: ServerSummary?, onBack: () -> Unit, onToggle: (ServerSummary) -> Unit) {
    val fontScale = LocalDensity.current.fontScale
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val beside = buttonBesideName(maxWidth.value, fontScale)
        Column(Modifier.padding(start = 8.dp, end = 16.dp, top = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OmniIconButton(OmniIcon.Back, onBack, label = "Back")
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    OmniText(server?.name ?: "Server", style = OmniType.section, maxLines = 2)
                    if (server != null) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        StatePill(server.status)
                        uptime(server)?.let { OmniText(it, style = OmniType.description, maxLines = 1) }
                    }
                }
                if (server != null && beside) PowerButton(server.status, { onToggle(server) }, Modifier.widthIn(min = 112.dp))
            }
            if (server != null && !beside) PowerButton(server.status, { onToggle(server) }, Modifier.fillMaxWidth().padding(start = 8.dp))
        }
    }
}

// ───────────────────────────── Overview ─────────────────────────────

/** One block in the corner game: the players ring across the top, the four tiles under it. */
@Composable
private fun OverviewTab(server: ServerSummary, players: PlayerList) {
    val running = server.status == ServerStatus.Running
    val up = uptime(server) ?: statusWord(server.status)
    val tiles = listOf(
        Triple(OmniIcon.Cpu, "Memory", server.ramLabel),
        Triple(OmniIcon.Box, "Software", server.software),
        Triple(OmniIcon.Clock, "Uptime", up),
        Triple(OmniIcon.Users, "Capacity", if (players.max > 0) "${players.max} players" else "—"),
    )
    BoxWithConstraints(Modifier.fillMaxSize()) {
        // Two by two on a phone, four in a row on a wide screen.
        val rows = CornerGame.rows(tiles.size, width = maxWidth.value - 32f, least = 140f, most = 4)
        val corners = CornerGame.block(listOf(1) + rows)
        val starts = rows.runningFold(0, Int::plus)
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp),
        ) {
            if (server.needsEula) {
                Notice(
                    title = "One thing before the first start",
                    message = "Accept the Minecraft EULA in OMNIServers on your computer, then start it from here.",
                    tone = Tone.Warn, modifier = Modifier.padding(bottom = 8.dp),
                )
            }
            PlayerRing(online = if (running) players.online else 0, max = players.max, running = running, corners = corners[0])
            rows.forEachIndexed { r, count ->
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp)) {
                    repeat(count) { i ->
                        val (icon, label, value) = tiles[starts[r] + i]
                        Stat(icon, label, value, corners[1 + starts[r] + i], Modifier.weight(1f).fillMaxHeight())
                    }
                }
            }
        }
    }
}

/** The one rich moment on this screen: a ring that fills as players join. */
@Composable
private fun PlayerRing(online: Int, max: Int, running: Boolean, corners: Corners) {
    val target = if (max > 0) (online.toFloat() / max).coerceIn(0f, 1f) else 0f
    val sweep by animateFloatAsState(target, Motion.standard(), label = "ring")
    OmniCard(Modifier.fillMaxWidth(), corners = corners) {
        Column(Modifier.fillMaxWidth().padding(vertical = 24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.size(164.dp), contentAlignment = Alignment.Center) {
                Canvas(Modifier.fillMaxSize()) {
                    val w = 12.dp.toPx()
                    val tl = Offset(w / 2, w / 2); val sz = Size(size.width - w, size.height - w)
                    drawArc(OmniColor.surface4, 0f, 360f, false, tl, sz, style = Stroke(w))
                    if (running) {
                        // A minimum sliver so "1 of 20" is still visible as a ring, not a dot.
                        val deg = if (online > 0) maxOf(sweep * 360f, 14f) else 0f
                        drawArc(OmniColor.ink, -90f, deg, false, tl, sz, style = Stroke(w, cap = StrokeCap.Round))
                    }
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    OmniText(if (running) "$online" else "—", style = OmniType.number)
                    OmniText(
                        if (running) (if (max > 0) "of $max players" else "players") else "server is off",
                        style = OmniType.description,
                    )
                }
            }
        }
    }
}

@Composable
private fun Stat(icon: ImageVector, label: String, value: String, corners: Corners, modifier: Modifier = Modifier) {
    OmniCard(modifier, corners = corners) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(icon, OmniColor.inkFaint, size = 18.dp)
            Column {
                OmniText(label, style = OmniType.description)
                OmniText(value, style = OmniType.cardTitle, maxLines = 2)
            }
        }
    }
}

// ───────────────────────────── Console ─────────────────────────────

private val QuickCommands = listOf("list", "save-all", "weather clear", "time set day")

@Composable
private fun ConsoleTab(server: ServerSummary, lines: List<ConsoleLine>, onSend: (String) -> Unit, onToast: (String) -> Unit) {
    val running = server.status == ServerStatus.Running
    val listState = rememberLazyListState()
    val atBottom by remember { derivedStateOf { !listState.canScrollForward } }
    var input by rememberSaveable { mutableStateOf("") }

    // Follow new output only if the reader is already at the end; never yank them away from older lines.
    LaunchedEffect(lines.size) {
        if (lines.isNotEmpty() && !listState.canScrollForward) listState.scrollToItem(lines.lastIndex)
    }
    // First time the tab opens, start at the end.
    LaunchedEffect(Unit) { if (lines.isNotEmpty()) listState.scrollToItem(lines.lastIndex) }

    fun send(text: String) {
        if (!running) { onToast("Start the server first"); return }
        onSend(text)
    }

    fun sendInput() { if (input.isNotBlank()) { send(input); input = "" } }

    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        Box(Modifier.weight(1f).fillMaxWidth().clip(OmniShape.alert).background(OmniColor.console).border(1.dp, OmniColor.consoleLine, OmniShape.alert)) {
            if (lines.isEmpty()) {
                OmniText("Nothing printed yet.", style = OmniType.code, color = OmniColor.consoleFaint, modifier = Modifier.padding(16.dp))
            }
            LazyColumn(Modifier.fillMaxSize(), state = listState, contentPadding = PaddingValues(12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                itemsIndexed(lines) { _, l ->
                    OmniText(
                        l.text, style = OmniType.code,
                        color = when (l.level) {
                            LogLevel.Error -> OmniColor.consoleBad
                            LogLevel.Warn -> OmniColor.consoleWarn
                            LogLevel.Command -> OmniColor.consoleAccent
                            LogLevel.Info -> OmniColor.consoleDim
                        },
                    )
                }
            }
            JumpButton(!atBottom && lines.isNotEmpty(), listState, lines.lastIndex, Modifier.align(Alignment.BottomCenter).padding(bottom = 12.dp))
        }
        Spacer(Modifier.height(8.dp))
        QuickCommandBar(running, ::send)
        Spacer(Modifier.height(8.dp))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OmniField(
                input, { input = it }, if (running) "Type a command" else "Server is off", Modifier.weight(1f), mono = true,
                imeAction = ImeAction.Send, onImeAction = ::sendInput,
            )
            OmniButton(
                "Send", ::sendInput, kind = if (running) ButtonKind.Primary else ButtonKind.Secondary,
                icon = OmniIcon.Send, enabled = input.isNotBlank(),
            )
        }
        if (!running) OmniText("Start the server to send commands.", style = OmniType.description, modifier = Modifier.padding(top = 6.dp))
        Spacer(Modifier.height(12.dp))
    }
}

/**
 * The quick commands as one group across the full width. With the server off they look switched off; pressing one says
 * why.
 */
@Composable
private fun QuickCommandBar(running: Boolean, onSend: (String) -> Unit) {
    val fontScale = LocalDensity.current.fontScale
    BoxWithConstraints(Modifier.fillMaxWidth().alpha(if (running) 1f else 0.4f)) {
        val rows = quickCommandRows(maxWidth.value, fontScale)
        val corners = CornerGame.block(rows, outer = CornerGame.Outer)
        val starts = rows.runningFold(0, Int::plus)
        Column(verticalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp)) {
            rows.forEachIndexed { r, count ->
                Row(horizontalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp)) {
                    repeat(count) { i ->
                        val command = QuickCommands[starts[r] + i]
                        val c = corners[starts[r] + i]
                        Box(
                            // A longer command gets a wider button, so all four fit in one row.
                            Modifier.weight(if (rows.size == 1) command.length + 4f else 1f)
                                .pressable(haptic = true, corners = c, ringGap = 0.dp) { onSend(command) }
                                .defaultMinSize(minHeight = 36.dp)
                                .clip(c.shape()).background(OmniColor.surface3)
                                .padding(horizontal = 2.dp, vertical = 8.dp),
                            contentAlignment = Alignment.Center,
                        ) { OmniText(command, style = OmniType.code, maxLines = 1) }
                    }
                }
            }
        }
    }
}

@Composable
private fun JumpButton(visible: Boolean, state: androidx.compose.foundation.lazy.LazyListState, last: Int, modifier: Modifier) {
    AnimatedVisibility(
        visible = visible,
        modifier = modifier,
        enter = fadeIn(Motion.standard()) + slideInVertically(Motion.standard()) { it / 2 },
        exit = fadeOut(Motion.standard()),
    ) { JumpToLatest(state, last) }
}

@Composable
private fun JumpToLatest(state: androidx.compose.foundation.lazy.LazyListState, last: Int) {
    var go by remember { mutableStateOf(false) }
    LaunchedEffect(go) { if (go) { state.animateScrollToItem(last.coerceAtLeast(0)); go = false } }
    Row(
        // Output scrolls under it, so it is nearly solid: the overlay colour.
        Modifier.pressable { go = true }.clip(OmniShape.pill).background(OmniColor.overlay.compositeOver(OmniColor.bg))
            .border(1.dp, OmniColor.lineStrong, OmniShape.pill).padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(OmniIcon.Down, OmniColor.ink, size = 16.dp)
        Spacer(Modifier.width(6.dp))
        OmniText("Latest", style = OmniType.label)
    }
}

// ───────────────────────────── Players ─────────────────────────────

@Composable
private fun PlayersTab(server: ServerSummary, players: PlayerList, onSend: (String) -> Unit, onToast: (String) -> Unit) {
    val running = server.status == ServerStatus.Running
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmOp by rememberSaveable { mutableStateOf<String?>(null) }

    if (!running || players.players.isEmpty()) {
        Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
            EmptyBox(
                OmniIcon.Users, if (running) "Nobody online" else "Server is off",
                if (running) "Players show up here the moment they join." else "Start the server to see who's playing.",
            )
        }
        return
    }

    val corners = CornerGame.block(List(players.players.size) { 1 })
    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp),
    ) {
        itemsIndexed(players.players, key = { _, n -> n }) { i, name ->
            val expanded = open == name
            OmniCard(Modifier.fillMaxWidth(), corners = corners[i], onClick = { open = if (expanded) null else name; confirmOp = null }) {
                Column(Modifier.animateContentSize(Motion.standard()).padding(14.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        PlayerAvatar(name)
                        OmniText(name, style = OmniType.cardTitle, maxLines = 1, modifier = Modifier.weight(1f))
                        Icon(OmniIcon.Chevron, OmniColor.inkFaint, Modifier.rotate(if (expanded) 90f else 0f), size = 16.dp)
                    }
                    if (expanded) {
                        Spacer(Modifier.height(12.dp))
                        EvenButtons {
                            OmniButton(
                                if (confirmOp == name) "Tap again to make op" else "Make op",
                                onClick = {
                                    if (confirmOp == name) { onSend("op $name"); confirmOp = null; onToast("$name is now an operator") } else confirmOp = name
                                },
                                kind = ButtonKind.Secondary, compact = true,
                            )
                            OmniButton(
                                "Kick", onClick = { onSend("kick $name"); open = null },
                                kind = ButtonKind.Danger, compact = true,
                            )
                        }
                    }
                }
            }
        }
    }
}
