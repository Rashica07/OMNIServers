package com.kiqa.omniservers.design

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.kiqa.omniservers.R
import com.kiqa.omniservers.data.LinkState
import com.kiqa.omniservers.data.ServerStatus
import kotlinx.coroutines.delay

// ───────────────────────────── Surfaces ─────────────────────────────

/** A card or row: a thin tint on the pane. Pass [onClick] to make the whole card a tap target. */
@Composable
fun OmniCard(
    modifier: Modifier = Modifier,
    corners: Corners = Corners.Card,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val fill by animateColorAsState(if (pressed) OmniColor.surface3 else OmniColor.surface2, Motion.standard(), label = "cardFill")
    val line by animateColorAsState(if (pressed) OmniColor.lineStrong else OmniColor.line, Motion.standard(), label = "cardLine")
    val shape = corners.shape()
    Box(
        modifier
            // The ring lies on the edge: cards of one block stand only 4 dp apart.
            .then(if (onClick != null) Modifier.pressable(corners = corners, ringGap = 0.dp, interaction = source, onClick = onClick) else Modifier)
            .clip(shape)
            .background(fill)
            .border(1.dp, line, shape),
        propagateMinConstraints = true,
    ) { content() }
}

/** What a state looks like. Colour never carries it alone: there is always a word or an icon. */
enum class Tone(val fg: Color, val bg: Color, val line: Color) {
    Neutral(OmniColor.inkDim, OmniColor.surface3, OmniColor.line),
    Ok(OmniColor.okSoft, OmniColor.okMuted, OmniColor.ok.copy(alpha = 0.3f)),
    Warn(OmniColor.warnSoft, OmniColor.warnMuted, OmniColor.warn.copy(alpha = 0.3f)),
    Bad(OmniColor.badSoft, OmniColor.badMuted, OmniColor.bad.copy(alpha = 0.3f)),
}

/** just UI's Alert and Notice: what happened, what to do, and if needed the buttons to do it. */
@Composable
fun Notice(
    message: String,
    modifier: Modifier = Modifier,
    title: String? = null,
    tone: Tone = Tone.Neutral,
    actions: (@Composable () -> Unit)? = null,
) {
    Column(
        modifier.fillMaxWidth().clip(OmniShape.alert).background(tone.bg).border(1.dp, tone.line, OmniShape.alert).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(if (tone == Tone.Neutral || tone == Tone.Ok) OmniIcon.Info else OmniIcon.Alert, tone.fg, size = 18.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                if (title != null) OmniText(title, style = OmniType.cardTitle, color = tone.fg)
                OmniText(message, style = OmniType.body, color = OmniColor.inkDim)
            }
        }
        actions?.invoke()
    }
}

/** The empty state: a dashed box that says what goes here. */
@Composable
fun EmptyBox(icon: ImageVector, title: String, message: String, modifier: Modifier = Modifier) {
    Column(
        modifier
            .fillMaxWidth()
            .drawBehind {
                val w = 1.dp.toPx()
                drawRoundRect(
                    OmniColor.lineStrong, topLeft = Offset(w / 2, w / 2), size = Size(size.width - w, size.height - w),
                    cornerRadius = CornerRadius(24.dp.toPx()),
                    style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                )
            }
            .padding(28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(icon, OmniColor.inkFaint, size = 28.dp)
        OmniText(title, style = OmniType.cardTitle)
        OmniText(message, style = OmniType.body.copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = OmniColor.inkDim)
    }
}

/** Loading a list: grey bars where the rows will be. */
@Composable
fun SkeletonList(modifier: Modifier = Modifier, rows: Int = 3) {
    val corners = CornerGame.block(List(rows) { 1 })
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp)) {
        corners.forEach { c ->
            OmniCard(Modifier.fillMaxWidth(), corners = c) {
                Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.width(160.dp).height(14.dp).clip(OmniShape.pill).background(OmniColor.surface4))
                    Box(Modifier.width(96.dp).height(10.dp).clip(OmniShape.pill).background(OmniColor.surface3))
                    Box(Modifier.fillMaxWidth().height(40.dp).clip(OmniShape.pill).background(OmniColor.surface3))
                }
            }
        }
    }
}

// ───────────────────────────── Buttons ─────────────────────────────

/** Crimson for the one main action, grey for the rest, a red tint for what takes something away. */
enum class ButtonKind { Primary, Secondary, Danger }

/**
 * A pill. [busy] shows a turning ring before the words and stops a second press without fading the button;
 * [enabled] = false fades it to 40%.
 */
@Composable
fun OmniButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    kind: ButtonKind = ButtonKind.Primary,
    icon: ImageVector? = null,
    enabled: Boolean = true,
    busy: Boolean = false,
    haptic: Boolean = true,
    compact: Boolean = false,
    onClickLabel: String? = null,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val (fill, fg, stroke) = when (kind) {
        ButtonKind.Primary -> Triple(if (pressed) OmniColor.accentPress else OmniColor.accent, OmniColor.onAccent, Color.Transparent)
        ButtonKind.Secondary -> Triple(if (pressed) OmniColor.surface4 else OmniColor.surface3, OmniColor.ink, if (pressed) OmniColor.lineStrong else OmniColor.line)
        ButtonKind.Danger -> Triple(if (pressed) OmniColor.dangerHover else OmniColor.danger, OmniColor.onDanger, OmniColor.dangerLine)
    }
    val background by animateColorAsState(fill, Motion.standard(), label = "btnFill")
    Row(
        modifier
            .pressable(enabled = enabled && !busy, haptic = haptic, onClickLabel = onClickLabel, interaction = source, onClick = onClick)
            .alpha(if (enabled || busy) 1f else 0.4f)
            .defaultMinSize(minHeight = if (compact) 40.dp else 44.dp)
            .clip(OmniShape.pill)
            .background(background)
            .border(1.dp, stroke, OmniShape.pill)
            .padding(horizontal = if (compact) 14.dp else 20.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (busy) {
            Spinner(fg, 16.dp)
            Spacer(Modifier.width(8.dp))
        } else if (icon != null) {
            Icon(icon, fg, size = 18.dp)
            Spacer(Modifier.width(8.dp))
        }
        OmniText(text, style = if (kind == ButtonKind.Primary) OmniType.mainButton else OmniType.label, color = fg)
    }
}

/**
 * Buttons side by side, equally wide, filling the row. When a label would not fit its part (large text, a narrow phone)
 * they stand one under the other, each across the full width.
 */
@Composable
fun EvenButtons(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Layout(content, modifier.fillMaxWidth()) { measurables, constraints ->
        val gap = 8.dp.roundToPx()
        val widest = measurables.map { it.maxIntrinsicWidth(Constraints.Infinity) }
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else (widest.maxOrNull() ?: 0) * widest.size + gap * (widest.size - 1)
        val side = fitsSideBySide(widest, width, gap)
        val each = if (side) (width - gap * (measurables.size - 1)) / measurables.size.coerceAtLeast(1) else width
        val placed = measurables.map { it.measure(Constraints.fixedWidth(each.coerceAtLeast(0))) }
        val height = if (side) placed.maxOfOrNull { it.height } ?: 0 else placed.sumOf { it.height } + gap * (placed.size - 1)
        layout(width, height) {
            var x = 0
            var y = 0
            placed.forEach {
                it.placeRelative(x, y)
                if (side) x += it.width + gap else y += it.height + gap
            }
        }
    }
}

/** A round icon-only button (back, settings). 48 dp to tap, 40 dp to see. */
@Composable
fun OmniIconButton(icon: ImageVector, onClick: () -> Unit, label: String, modifier: Modifier = Modifier) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val fill by animateColorAsState(if (pressed) OmniColor.surface4 else OmniColor.surface3, Motion.standard(), label = "iconFill")
    Box(
        modifier
            .pressable(onClickLabel = label, ringGap = 0.dp, interaction = source, onClick = onClick)
            .size(48.dp),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.size(40.dp).clip(CircleShape).background(fill).border(1.dp, OmniColor.line, CircleShape),
            contentAlignment = Alignment.Center,
        ) { Icon(icon, OmniColor.ink, size = 20.dp, description = label) }
    }
}

/** Start or Stop one server: crimson to start, grey to stop, turning while it is on its way. */
@Composable
fun PowerButton(status: ServerStatus, onClick: () -> Unit, modifier: Modifier = Modifier, compact: Boolean = false) {
    val off = status == ServerStatus.Stopped || status == ServerStatus.Crashed
    OmniButton(
        powerWord(status), onClick, modifier,
        kind = if (off) ButtonKind.Primary else ButtonKind.Secondary,
        icon = if (off) OmniIcon.Play else OmniIcon.Stop,
        busy = status.isBusy,
        compact = compact,
        onClickLabel = if (off) "Start server" else "Stop server",
    )
}

// ───────────────────────────── Status ─────────────────────────────

fun statusTone(s: ServerStatus): Tone = when (s) {
    ServerStatus.Running -> Tone.Ok
    ServerStatus.Starting, ServerStatus.Stopping -> Tone.Warn
    ServerStatus.Crashed -> Tone.Bad
    ServerStatus.Stopped -> Tone.Neutral
}

private fun statusColor(s: ServerStatus) = when (s) {
    ServerStatus.Running -> OmniColor.ok
    ServerStatus.Starting, ServerStatus.Stopping -> OmniColor.warn
    ServerStatus.Crashed -> OmniColor.bad
    ServerStatus.Stopped -> OmniColor.inkGhost
}

/** OMNI's status marker: a small block, like the game's own, instead of a round dot. A lit one glows softly. */
@Composable
fun StatusSquare(color: Color, modifier: Modifier = Modifier, lit: Boolean = false, size: Dp = 9.dp) {
    Canvas(modifier.size(size)) {
        val corner = this.size.width * 0.25f
        if (lit) {
            listOf(3.dp.toPx() to 0.08f, 2.dp.toPx() to 0.12f, 1.dp.toPx() to 0.18f).forEach { (spread, alpha) ->
                drawRoundRect(
                    color.copy(alpha = alpha), topLeft = Offset(-spread, -spread),
                    size = Size(this.size.width + 2 * spread, this.size.height + 2 * spread),
                    cornerRadius = CornerRadius(corner + spread),
                )
            }
        }
        drawRoundRect(color, cornerRadius = CornerRadius(corner))
    }
}

@Composable
fun StatusSquare(status: ServerStatus, modifier: Modifier = Modifier) =
    StatusSquare(statusColor(status), modifier, lit = status == ServerStatus.Running)

/** just UI's StatusPill: the state as a word on its colour. */
@Composable
fun StatePill(status: ServerStatus, modifier: Modifier = Modifier) {
    val tone = statusTone(status)
    Box(
        modifier.clip(OmniShape.pill).background(tone.bg).border(1.dp, tone.line, OmniShape.pill).padding(horizontal = 8.dp, vertical = 3.dp),
    ) { OmniText(statusWord(status), style = OmniType.small, color = tone.fg, maxLines = 1) }
}

/** How the app is linked to the computer: a square and a few words across the full width. */
@Composable
fun LinkNotice(link: LinkState, label: String, demo: Boolean, modifier: Modifier = Modifier, boxed: Boolean = true) {
    val (color, text) = when {
        demo -> OmniColor.warn to "Demo mode · sample servers"
        link == LinkState.Online -> OmniColor.ok to "Connected · $label"
        link == LinkState.Connecting -> OmniColor.warn to "Connecting…"
        link == LinkState.Rejected -> OmniColor.bad to "Pairing code rejected"
        else -> OmniColor.bad to "Can't reach your computer"
    }
    val box = if (boxed) {
        Modifier.clip(OmniShape.alert).background(OmniColor.surface2).border(1.dp, OmniColor.line, OmniShape.alert).padding(horizontal = 14.dp, vertical = 10.dp)
    } else Modifier
    Row(modifier.fillMaxWidth().then(box), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        StatusSquare(color, lit = link == LinkState.Online && !demo)
        OmniText(text, Modifier.weight(1f), style = OmniType.body, color = OmniColor.inkDim, maxLines = 2)
    }
}

/** A ring that goes round once in 0.8 s. With "Remove animations" on it stands still. */
@Composable
fun Spinner(color: Color, size: Dp, modifier: Modifier = Modifier) {
    val angle = if (LocalStill.current) 0f else {
        val turning by rememberInfiniteTransition(label = "spin")
            .animateFloat(0f, 360f, infiniteRepeatable(tween(800, easing = LinearEasing)), label = "spinAngle")
        turning
    }
    Canvas(modifier.size(size)) {
        val w = 2.dp.toPx()
        val topLeft = Offset(w / 2, w / 2)
        val arc = Size(this.size.width - w, this.size.height - w)
        drawArc(color.copy(alpha = 0.2f), 0f, 360f, false, topLeft, arc, style = Stroke(w))
        drawArc(color, angle - 45f, 90f, false, topLeft, arc, style = Stroke(w))
    }
}

// ───────────────────────────── Controls ─────────────────────────────

/**
 * just UI's ButtonGroup: buttons of equal width filling the row, 4 apart. The chosen one is a pill and its neighbours
 * round slightly towards it.
 */
@Composable
fun ButtonGroup(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(CornerGame.Gap.dp)) {
        options.forEachIndexed { i, text ->
            val on = i == selected
            val target = CornerGame.row(i, options.size, selected)
            val left by animateDpAsState(target.topStart.dp, Motion.standard(), label = "groupLeft")
            val right by animateDpAsState(target.topEnd.dp, Motion.standard(), label = "groupRight")
            val corners = Corners(left.value, right.value, right.value, left.value)
            val source = remember { MutableInteractionSource() }
            val pressed by source.collectIsPressedAsState()
            val fill by animateColorAsState(
                if (on) OmniColor.surface4 else if (pressed) OmniColor.surface3 else OmniColor.surface2, Motion.standard(), label = "groupFill",
            )
            Box(
                Modifier.weight(1f)
                    .pressable(role = Role.Tab, corners = corners, ringGap = 0.dp, interaction = source) { onSelect(i) }
                    .semantics { this.selected = on }
                    .defaultMinSize(minHeight = 40.dp)
                    .clip(corners.shape())
                    .background(fill)
                    .padding(horizontal = 2.dp, vertical = 8.dp),
                contentAlignment = Alignment.Center,
            ) {
                OmniText(
                    text, style = if (on) OmniType.label.copy(fontWeight = OmniType.section.fontWeight) else OmniType.label,
                    color = if (on) OmniColor.ink else OmniColor.inkDim, maxLines = 1,
                )
            }
        }
    }
}

/** just UI's Input. [error] turns the line red; the words that say what is wrong go under it. */
@Composable
fun OmniField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    mono: Boolean = false,
    error: Boolean = false,
    keyboardType: KeyboardType = KeyboardType.Text,
    imeAction: ImeAction = ImeAction.Default,
    onImeAction: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    var focused by remember { mutableStateOf(false) }
    val line by animateColorAsState(if (error) OmniColor.bad else OmniColor.line, Motion.standard(), label = "fieldLine")
    val style = if (mono) OmniType.code.copy(fontSize = OmniType.body.fontSize, color = OmniColor.ink) else OmniType.body
    Row(
        modifier
            .focusRing(focused, Corners.Field)
            .defaultMinSize(minHeight = 48.dp)
            .clip(OmniShape.field)
            .background(OmniColor.field)
            .border(1.dp, line, OmniShape.field)
            .padding(horizontal = 14.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.weight(1f).padding(vertical = 10.dp)) {
            if (value.isEmpty()) OmniText(placeholder, style = style, color = OmniColor.ink.copy(alpha = 0.6f), maxLines = 1)
            BasicTextField(
                value = value, onValueChange = onValueChange, singleLine = true, textStyle = style,
                cursorBrush = SolidColor(OmniColor.ink),
                keyboardOptions = KeyboardOptions(keyboardType = keyboardType, imeAction = imeAction),
                keyboardActions = KeyboardActions(onAny = { onImeAction?.invoke() }),
                modifier = Modifier.fillMaxWidth().onFocusChanged { focused = it.isFocused },
            )
        }
        if (trailing != null) { Spacer(Modifier.width(8.dp)); trailing() }
    }
}

// ───────────────────────────── Feedback ─────────────────────────────

/** A message that drops in from the top, stays a moment, and leaves. Pass null to hide. */
@Composable
fun OmniToast(message: String?, onDone: () -> Unit, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(message) {
        if (message != null) {
            shown = message
            delay(3200)
            onDone()
        }
    }
    val still = LocalStill.current
    AnimatedVisibility(
        visible = message != null,
        enter = fadeIn(Motion.standard()) + slideInVertically(Motion.standard()) { if (still) 0 else -it / 2 },
        exit = fadeOut(Motion.standard()),
        modifier = modifier,
    ) {
        Row(
            // Words scroll under a toast, so it is nearly solid: the overlay colour.
            Modifier.padding(horizontal = 16.dp).clip(OmniShape.card).background(OmniColor.overlay.compositeOver(OmniColor.bg))
                .border(1.dp, OmniColor.lineStrong, OmniShape.card).padding(horizontal = 18.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(OmniIcon.Info, OmniColor.inkDim, size = 18.dp)
            Spacer(Modifier.width(10.dp))
            OmniText(shown.orEmpty(), style = OmniType.label, maxLines = 3)
        }
    }
}

/** A player's first letter on grey. */
@Composable
fun PlayerAvatar(name: String, modifier: Modifier = Modifier) {
    Box(modifier.size(40.dp).clip(CircleShape).background(OmniColor.surface4), contentAlignment = Alignment.Center) {
        OmniText(name.take(1).uppercase(), style = OmniType.cardTitle)
    }
}

/** The OMNI cube. It is the brand, so it stays crimson and does not move. */
@Composable
fun OmniMark(modifier: Modifier = Modifier, size: Dp = 120.dp) {
    Image(painterResource(R.drawable.omni_mark), contentDescription = null, modifier = modifier.size(size))
}
