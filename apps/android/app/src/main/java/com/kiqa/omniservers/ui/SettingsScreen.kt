package com.kiqa.omniservers.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import com.kiqa.omniservers.data.UiState
import com.kiqa.omniservers.design.ButtonKind
import com.kiqa.omniservers.design.Icon
import com.kiqa.omniservers.design.LinkNotice
import com.kiqa.omniservers.design.OmniButton
import com.kiqa.omniservers.design.OmniCard
import com.kiqa.omniservers.design.OmniColor
import com.kiqa.omniservers.design.OmniIcon
import com.kiqa.omniservers.design.OmniIconButton
import com.kiqa.omniservers.design.OmniText
import com.kiqa.omniservers.design.OmniType

@Composable
fun SettingsScreen(
    state: UiState,
    version: String,
    onBack: () -> Unit,
    onDisconnect: () -> Unit,
    onProbeGuestRuntime: () -> Unit,
) {
    Column(Modifier.statusBarsPadding().navigationBarsPadding().page()) {
        Row(
            Modifier.fillMaxWidth().padding(start = 8.dp, end = 16.dp, top = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            OmniIconButton(OmniIcon.Back, onBack, label = "Back")
            OmniText("Settings", style = OmniType.section)
        }
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            SettingsCard(OmniIcon.Link, "Connection") {
                LinkNotice(state.link, state.connectionLabel, state.demo, boxed = false)
                OmniText(
                    if (state.demo) "You're looking at made-up servers. Disconnect to pair with your own computer."
                    else "Disconnecting forgets this pairing. You can pair again with the code from OMNIServers on your computer.",
                    style = OmniType.body, color = OmniColor.inkDim,
                )
                OmniButton(if (state.demo) "Leave demo" else "Disconnect", onDisconnect, Modifier.fillMaxWidth(), kind = ButtonKind.Secondary, compact = true)
            }
            SettingsCard(OmniIcon.Info, "About") {
                OmniText("OMNIServers for Android $version", style = OmniType.body, color = OmniColor.inkDim)
                OmniText(
                    "Free and open source (GPL-3.0). Remote control for OMNIServers on Mac for now; Windows and Linux support comes with their Remote API.",
                    style = OmniType.description,
                )
            }
            SettingsCard(OmniIcon.Cpu, "Local server runtime") {
                OmniText(
                    state.guestRuntime?.message
                        ?: "Android's built-in ART is not guest Java 21. Probe an app-packaged JVM before attempting a local Paper server.",
                    style = OmniType.body, color = OmniColor.inkDim,
                )
                OmniButton("Probe guest Java", onProbeGuestRuntime, Modifier.fillMaxWidth(), kind = ButtonKind.Secondary, compact = true)
            }
        }
    }
}

/** A plain icon and a title, then what belongs to it. */
@Composable
private fun SettingsCard(icon: ImageVector, title: String, content: @Composable () -> Unit) {
    OmniCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(icon, OmniColor.ink, size = 18.dp)
                OmniText(title, style = OmniType.cardTitle)
            }
            content()
        }
    }
}
