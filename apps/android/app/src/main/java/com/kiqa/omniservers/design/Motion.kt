package com.kiqa.omniservers.design

import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** Movement (docs/design.md, section 4): 0.35 s on one curve that slows at the end. */
object Motion {
    const val Millis = 350
    val Curve = CubicBezierEasing(0.16f, 1f, 0.3f, 1f)
    const val PressedScale = 0.98f

    /** A new page rises this far while it fades in. */
    const val PageRiseDp = 10

    fun <T> standard(): FiniteAnimationSpec<T> = tween(Millis, easing = Curve)

    /** Android's "Remove animations" sets the animator duration scale to 0. */
    fun removed(animatorScale: Float): Boolean = animatorScale == 0f

    fun pressedScale(pressed: Boolean, enabled: Boolean, still: Boolean): Float =
        if (pressed && enabled && !still) PressedScale else 1f
}

/** True while the system asks for no animations: nothing moves, turns or shrinks. */
val LocalStill = compositionLocalOf { false }

/** Follows the system's "Remove animations" switch. Reading it needs no permission. */
@Composable
fun rememberStill(): Boolean {
    val resolver = LocalContext.current.contentResolver
    fun read() = Motion.removed(Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f))
    var still by remember { mutableStateOf(read()) }
    DisposableEffect(resolver) {
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) { still = read() }
        }
        resolver.registerContentObserver(Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE), false, observer)
        still = read()
        onDispose { resolver.unregisterContentObserver(observer) }
    }
    return still
}

/**
 * The keyboard focus ring: 2 dp of white, [gap] away, with the corners of the thing itself. With a gap of 0 it lies on
 * the edge, for things that stand only a few dp apart.
 */
fun Modifier.focusRing(show: Boolean, corners: Corners, gap: Dp = 2.dp): Modifier =
    if (!show) this else drawWithContent {
        drawContent()
        val width = 2.dp.toPx()
        // How far the middle of the line stands outside the thing (negative: inside).
        val out = if (gap > 0.dp) gap.toPx() + width / 2 else -width / 2
        val outline = corners.grown(out / density).shape()
            .createOutline(Size(size.width + 2 * out, size.height + 2 * out), layoutDirection, this)
        translate(-out, -out) { drawOutline(outline, OmniColor.focus, style = Stroke(width)) }
    }

/**
 * Makes something a control: it shrinks to 98% while pressed, shows the focus ring under the keyboard, can be pressed
 * with Enter, and is announced to TalkBack. [interaction] lets the caller colour itself while pressed.
 */
fun Modifier.pressable(
    enabled: Boolean = true,
    haptic: Boolean = false,
    role: Role = Role.Button,
    onClickLabel: String? = null,
    corners: Corners = Corners.Pill,
    ringGap: Dp = 2.dp,
    interaction: MutableInteractionSource? = null,
    onClick: () -> Unit,
): Modifier = composed {
    val haptics = LocalHapticFeedback.current
    val still = LocalStill.current
    val source = interaction ?: remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val focused by source.collectIsFocusedAsState()
    val scale by animateFloatAsState(Motion.pressedScale(pressed, enabled, still), Motion.standard(), label = "press")
    this
        .graphicsLayer { scaleX = scale; scaleY = scale }
        .focusRing(focused, corners, ringGap)
        .clickable(interactionSource = source, indication = null, enabled = enabled, onClickLabel = onClickLabel, role = role) {
            if (haptic) haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
            onClick()
        }
}
