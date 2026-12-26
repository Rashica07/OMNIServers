package com.kiqa.omniservers

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import com.kiqa.omniservers.design.OmniColor
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.math.roundToInt

class DesignTokensTest {
    private val json = JSONObject(File("../../../docs/design-tokens.json").readText())

    /** The panes Android paints solid (docs/design.md, section 7). */
    private val solid = setOf("backdrop", "bg", "surface", "overlay", "solid")

    private fun argb(value: String, opaque: Boolean = false): Int {
        val parts = value.split(" ")
        val alpha = if (opaque || parts.size == 1) 255 else (parts[1].removeSuffix("%").toDouble() / 100 * 255).roundToInt()
        return (alpha shl 24) or parts[0].removePrefix("#").toInt(16)
    }

    private fun wanted(): Map<String, Int> = buildMap {
        listOf(
            json.getJSONObject("themes").getJSONObject("dark"),
            json.getJSONObject("fixed"),
            json.getJSONObject("accents").getJSONObject("crimson").getJSONObject("dark"),
        ).forEach { group ->
            group.keys().asSequence().filterNot { it.startsWith("_") }.forEach { put(it, argb(group.getString(it), opaque = it in solid)) }
        }
    }

    @Test fun everyColourIsTheOneInTheTokens() {
        assertEquals(wanted(), OmniColor.all.associate { (name, colour) -> name to colour.toArgb() })
    }

    @Test fun theSystemColoursMatchTheTokens() {
        val xml = File("src/main/res/values/colors.xml").readText()
        fun value(name: String) = Regex("""name="$name">#([0-9A-Fa-f]{6})<""").find(xml)!!.groupValues[1].toInt(16)
        assertEquals(OmniColor.bg.toArgb() and 0xFFFFFF, value("omni_bg"))
        assertEquals(OmniColor.accent.toArgb() and 0xFFFFFF, value("omni_accent"))
    }

    private fun contrast(text: Color, on: Color): Float {
        val a = text.luminance() + 0.05f
        val b = on.luminance() + 0.05f
        return maxOf(a, b) / minOf(a, b)
    }

    private fun assertReadable(name: String, text: Color, on: Color) =
        assertTrue("$name ${contrast(text.compositeOver(on), on)}", contrast(text.compositeOver(on), on) >= 4.5f)

    @Test fun textIsReadableOnEverySurface() {
        val card = OmniColor.surface2.compositeOver(OmniColor.bg)
        val surfaces = mapOf(
            "pane" to OmniColor.bg, "card" to card, "pressed card" to OmniColor.surface3.compositeOver(OmniColor.bg),
            "toast" to OmniColor.overlay.compositeOver(OmniColor.bg), "field" to OmniColor.field.compositeOver(card),
        )
        val texts = mapOf("ink" to OmniColor.ink, "inkDim" to OmniColor.inkDim, "inkFaint" to OmniColor.inkFaint)
        for ((surface, on) in surfaces) for ((name, text) in texts) assertReadable("$name on $surface", text, on)
    }

    @Test fun stateWordsAndButtonsAreReadable() {
        val card = OmniColor.surface2.compositeOver(OmniColor.bg)
        assertReadable("running", OmniColor.okSoft, OmniColor.okMuted.compositeOver(card))
        assertReadable("busy", OmniColor.warnSoft, OmniColor.warnMuted.compositeOver(card))
        assertReadable("crashed", OmniColor.badSoft, OmniColor.badMuted.compositeOver(card))
        assertReadable("stopped", OmniColor.inkDim, OmniColor.surface3.compositeOver(card))
        assertReadable("main button", OmniColor.onAccent, OmniColor.accent)
        assertReadable("main button pressed", OmniColor.onAccent, OmniColor.accentPress)
        assertReadable("second button", OmniColor.ink, OmniColor.surface3.compositeOver(card))
        assertReadable("danger button", OmniColor.onDanger, OmniColor.danger.compositeOver(card))
        for (text in listOf(OmniColor.consoleDim, OmniColor.consoleFaint, OmniColor.consoleBad, OmniColor.consoleWarn, OmniColor.consoleAccent)) {
            assertReadable("console", text, OmniColor.console)
        }
    }
}
