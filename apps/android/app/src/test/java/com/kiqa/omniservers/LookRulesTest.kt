package com.kiqa.omniservers

import com.kiqa.omniservers.data.ServerStatus
import com.kiqa.omniservers.design.CornerGame
import com.kiqa.omniservers.design.Corners
import com.kiqa.omniservers.design.Motion
import com.kiqa.omniservers.design.buttonBesideName
import com.kiqa.omniservers.design.fitsSideBySide
import com.kiqa.omniservers.design.powerWord
import com.kiqa.omniservers.design.quickCommandRows
import com.kiqa.omniservers.design.runningLine
import com.kiqa.omniservers.design.statusWord
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same tables as the Mac app's `HomeRulesTests.swift`, then the words and movement rules. */
class LookRulesTest {
    @Test fun cardsShareTheRowsOut() {
        val table = listOf(
            Triple(1, 830f, listOf(1)), Triple(2, 830f, listOf(2)), Triple(3, 830f, listOf(3)), Triple(4, 830f, listOf(2, 2)),
            Triple(5, 830f, listOf(3, 2)), Triple(7, 830f, listOf(3, 2, 2)), Triple(3, 787f, listOf(2, 1)), Triple(3, 788f, listOf(3)),
            Triple(3, 200f, listOf(1, 1, 1)), Triple(0, 830f, emptyList()), Triple(3, 5000f, listOf(3)),
        )
        for ((count, width, rows) in table) assertEquals("$count in $width", rows, CornerGame.rows(count, width, least = 260f, most = 3))
    }

    @Test fun aPhoneShowsTheTilesTwoByTwo() {
        // 320 and 411 dp wide phones less the 16 dp at each side, then a wide screen.
        assertEquals(listOf(2, 2), CornerGame.rows(4, 288f, least = 140f, most = 4))
        assertEquals(listOf(2, 2), CornerGame.rows(4, 379f, least = 140f, most = 4))
        assertEquals(listOf(4), CornerGame.rows(4, 728f, least = 140f, most = 4))
    }

    private fun list(c: Corners) = listOf(c.topStart, c.topEnd, c.bottomEnd, c.bottomStart).map { it.toInt() }

    @Test fun onlyTheBlocksOwnCornersAreLarge() {
        fun corners(vararg rows: Int) = CornerGame.block(rows.toList()).map(::list)
        assertEquals(listOf(listOf(24, 24, 24, 24)), corners(1))
        assertEquals(listOf(listOf(24, 6, 6, 24), listOf(6, 6, 6, 6), listOf(6, 24, 24, 6)), corners(3))
        assertEquals(
            listOf(listOf(24, 6, 6, 6), listOf(6, 6, 6, 6), listOf(6, 24, 6, 6), listOf(6, 6, 6, 24), listOf(6, 6, 24, 6)),
            corners(3, 2),
        )
        assertEquals(listOf(listOf(24, 24, 6, 6), listOf(6, 6, 24, 24)), corners(1, 1))
    }

    @Test fun theChosenButtonOfAGroupIsAPill() {
        fun group(chosen: Int?) = (0 until 3).map { list(CornerGame.row(it, 3, chosen)) }
        assertEquals(listOf(listOf(20, 20, 20, 20), listOf(14, 6, 6, 14), listOf(6, 20, 20, 6)), group(0))
        assertEquals(listOf(listOf(20, 14, 14, 20), listOf(20, 20, 20, 20), listOf(14, 20, 20, 14)), group(1))
        assertEquals(listOf(listOf(20, 6, 6, 20), listOf(6, 6, 6, 6), listOf(6, 20, 20, 6)), group(null))
    }

    @Test fun statusWordsAreTheMacAppsWords() {
        assertEquals(listOf("Stopped", "Starting", "Running", "Stopping", "Crashed"), ServerStatus.entries.map(::statusWord))
    }

    @Test fun theBigButtonSaysWhatItWillDo() {
        assertEquals("Start", powerWord(ServerStatus.Stopped))
        assertEquals("Start", powerWord(ServerStatus.Crashed))
        assertEquals("Stop", powerWord(ServerStatus.Running))
        assertEquals("Starting…", powerWord(ServerStatus.Starting))
        assertEquals("Stopping…", powerWord(ServerStatus.Stopping))
    }

    @Test fun theRunningLineCountsServers() {
        assertEquals("1 of 3 servers running", runningLine(1, 3))
        assertEquals("0 of 1 server running", runningLine(0, 1))
    }

    @Test fun quickCommandsGoTwoByTwoWhenTextIsLargeOrTheScreenNarrow() {
        assertEquals(listOf(4), quickCommandRows(328f, 1f))
        assertEquals(listOf(2, 2), quickCommandRows(328f, 1.3f))
        assertEquals(listOf(2, 2), quickCommandRows(288f, 1f))
        // A 384 dp phone with slightly larger text: "weather clear" would be cut off in one row.
        assertEquals(listOf(2, 2), quickCommandRows(352f, 1.15f))
    }

    @Test fun buttonsShareARowOnlyWhenTheWidestFits() {
        assertTrue(fitsSideBySide(listOf(100, 80), width = 208, gap = 8))
        assertFalse(fitsSideBySide(listOf(101, 80), width = 208, gap = 8))
        assertTrue(fitsSideBySide(emptyList(), width = 0, gap = 8))
    }

    @Test fun startGoesUnderTheNameWithLargeText() {
        assertTrue(buttonBesideName(360f, 1f))
        assertTrue(buttonBesideName(411f, 1.15f))
        assertFalse(buttonBesideName(360f, 1.3f))
        assertFalse(buttonBesideName(320f, 1f))
    }

    @Test fun removeAnimationsStopsThePressShrink() {
        assertTrue(Motion.removed(0f))
        assertFalse(Motion.removed(1f))
        assertFalse(Motion.removed(0.5f))
        assertEquals(0.98f, Motion.pressedScale(pressed = true, enabled = true, still = false))
        assertEquals(1f, Motion.pressedScale(pressed = true, enabled = true, still = true))
        assertEquals(1f, Motion.pressedScale(pressed = true, enabled = false, still = false))
        assertEquals(1f, Motion.pressedScale(pressed = false, enabled = true, still = false))
    }
}
