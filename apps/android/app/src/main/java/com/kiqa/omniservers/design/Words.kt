package com.kiqa.omniservers.design

import com.kiqa.omniservers.data.ServerStatus

/** One word per state, the same as the Mac app (`ServerStatus.word`). The colour never stands alone. */
fun statusWord(s: ServerStatus): String = s.name

/** The word on the big Start / Stop button. While a server is busy the button turns and can't be pressed. */
fun powerWord(s: ServerStatus): String = when (s) {
    ServerStatus.Stopped, ServerStatus.Crashed -> "Start"
    ServerStatus.Running -> "Stop"
    ServerStatus.Starting -> "Starting…"
    ServerStatus.Stopping -> "Stopping…"
}

/** "1 of 3 servers running", as on the Mac's Overview. */
fun runningLine(running: Int, total: Int): String = "$running of $total server${if (total == 1) "" else "s"} running"

/** Buttons share a row only when the widest of them fits its equal part; [widest] and the rest are in pixels. */
fun fitsSideBySide(widest: List<Int>, width: Int, gap: Int): Boolean =
    widest.isEmpty() || widest.max() <= (width - gap * (widest.size - 1)) / widest.size

/** Whether Start / Stop has room beside the server's name, or goes below it across the full width. */
fun buttonBesideName(widthDp: Float, fontScale: Float): Boolean = widthDp >= 340f * fontScale

/**
 * How the four quick commands stand: all in one row when the longest still fits its share, otherwise two by two.
 * [fontScale] is the system's text size setting.
 */
fun quickCommandRows(widthDp: Float, fontScale: Float): List<Int> = if (widthDp >= 320f * fontScale) listOf(4) else listOf(2, 2)
