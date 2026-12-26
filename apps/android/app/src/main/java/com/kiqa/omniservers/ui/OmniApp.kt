package com.kiqa.omniservers.ui

import android.content.res.AssetManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.kiqa.omniservers.data.AppViewModel
import com.kiqa.omniservers.data.Screen
import com.kiqa.omniservers.design.LocalStill
import com.kiqa.omniservers.design.OmniColor
import com.kiqa.omniservers.design.OmniToast
import com.kiqa.omniservers.design.rememberStill

/** Which "page" a screen is: moving between pages animates, updates within a page don't. */
private fun pageKey(s: Screen): Any = if (s is Screen.Detail) s.serverId else s

@Composable
fun OmniApp(
    vm: AppViewModel,
    version: String,
    filesDir: java.io.File,
    assets: AssetManager,
    nativeLibraryDir: String,
) {
    val state by vm.state.collectAsStateWithLifecycle()

    BackHandler(enabled = state.screen is Screen.Detail || state.screen is Screen.Settings) { vm.back() }

    CompositionLocalProvider(
        LocalStill provides rememberStill(),
        LocalTextSelectionColors provides TextSelectionColors(handleColor = OmniColor.accent, backgroundColor = OmniColor.accentMuted),
    ) {
        Box(Modifier.fillMaxSize().background(OmniColor.bg)) {
            val change = pageChange()
            AnimatedContent(
                targetState = state.screen,
                contentKey = { pageKey(it) },
                transitionSpec = { change },
                label = "screen",
            ) { screen ->
                when (screen) {
                    Screen.Connect -> ConnectScreen(onConnect = { vm.connect(it) }, onDemo = { vm.connectDemo() })
                    Screen.Servers -> ServersScreen(
                        state, onOpen = { vm.open(it.id) }, onToggle = vm::toggle,
                        onSettings = { vm.show(Screen.Settings) }, onRetry = vm::retryNow,
                    )
                    is Screen.Detail -> DetailScreen(
                        server = state.servers.firstOrNull { it.id == screen.serverId },
                        console = state.console, players = state.players,
                        onBack = { vm.back() }, onToggle = vm::toggle,
                        onSend = { vm.sendCommand(screen.serverId, it) }, onToast = vm::toast,
                    )
                    Screen.Settings -> SettingsScreen(
                        state, version, onBack = { vm.back() }, onDisconnect = vm::disconnect,
                        onProbeGuestRuntime = { vm.probeGuestRuntime(filesDir, assets, nativeLibraryDir) },
                    )
                }
            }
            OmniToast(
                message = state.toast, onDone = vm::toastShown,
                modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 8.dp),
            )
        }
    }
}
