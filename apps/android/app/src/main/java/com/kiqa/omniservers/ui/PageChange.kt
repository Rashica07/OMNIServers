package com.kiqa.omniservers.ui

import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.snap
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import com.kiqa.omniservers.design.LocalStill
import com.kiqa.omniservers.design.Motion

/** A new page fades in as it rises 10 dp; the old one leaves at once. With "Remove animations" it is simply there. */
@Composable
internal fun pageChange(): ContentTransform {
    val rise = with(LocalDensity.current) { Motion.PageRiseDp.dp.roundToPx() }
    val enter = if (LocalStill.current) EnterTransition.None
    else fadeIn(Motion.standard()) + slideInVertically(Motion.standard()) { rise }
    val exit = if (LocalStill.current) ExitTransition.None else fadeOut(snap())
    return ContentTransform(enter, exit, sizeTransform = null)
}
