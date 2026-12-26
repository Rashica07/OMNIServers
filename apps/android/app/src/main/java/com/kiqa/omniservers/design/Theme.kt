package com.kiqa.omniservers.design

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.kiqa.omniservers.R

// The look of the justOS family on a phone (docs/design.md): solid colours, Allo and the corner game.
// The colours are in DesignTokens.kt, written from docs/design-tokens.json. Dark only, on purpose.

/** Corner radii of things that stand alone. Groups take theirs from [CornerGame]. */
object OmniShape {
    val field = RoundedCornerShape(12.dp)
    val alert = RoundedCornerShape(14.dp)
    val card = RoundedCornerShape(24.dp)
    val pill = RoundedCornerShape(percent = 50)
}

/** Allo for everything that is read; the system's fixed-width font for code and the console. */
object OmniType {
    private val allo = FontFamily(
        Font(R.font.allo_regular, FontWeight.Normal),
        Font(R.font.allo_medium, FontWeight.Medium),
        Font(R.font.allo_semibold, FontWeight.SemiBold),
        Font(R.font.allo_bold, FontWeight.Bold),
    )
    val mono = FontFamily.Monospace

    private fun style(size: Int, line: Int, weight: FontWeight, color: Color = OmniColor.ink) =
        TextStyle(fontFamily = allo, fontWeight = weight, fontSize = size.sp, lineHeight = line.sp, color = color)

    /** View title. */
    val title = style(32, 36, FontWeight.SemiBold).copy(letterSpacing = (-0.03).em)
    /** Section title, and the server's name in its header. */
    val section = style(24, 28, FontWeight.SemiBold)
    /** Card and row title. */
    val cardTitle = style(16, 21, FontWeight.Bold)
    val body = style(14, 20, FontWeight.Normal)
    /** Buttons and short labels. */
    val label = style(14, 19, FontWeight.Medium)
    val mainButton = style(14, 19, FontWeight.Bold)
    /** The second line of a row. */
    val description = style(12, 17, FontWeight.Normal, OmniColor.inkFaint)
    /** The word in a state pill and other small print. */
    val small = style(11, 15, FontWeight.SemiBold, OmniColor.inkDim)
    /** Big numbers, with digits of equal width. */
    val number = style(26, 30, FontWeight.SemiBold).copy(fontFeatureSettings = "tnum")
    val code = TextStyle(fontFamily = mono, fontSize = 12.sp, lineHeight = 18.sp, color = OmniColor.consoleDim)
}

@Composable
fun OmniText(
    text: String,
    modifier: Modifier = Modifier,
    style: TextStyle = OmniType.body,
    color: Color = Color.Unspecified,
    maxLines: Int = Int.MAX_VALUE,
    softWrap: Boolean = true,
) {
    BasicText(
        text = text,
        modifier = modifier,
        style = if (color == Color.Unspecified) style else style.copy(color = color),
        maxLines = maxLines,
        softWrap = softWrap,
        overflow = if (maxLines == Int.MAX_VALUE) TextOverflow.Clip else TextOverflow.Ellipsis,
    )
}
