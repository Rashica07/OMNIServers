package com.kiqa.omniservers.design

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.unit.dp

/** The four corner radii of one thing, in dp. Plain numbers, so the corner rules can be tested. */
data class Corners(val topStart: Float, val topEnd: Float, val bottomEnd: Float, val bottomStart: Float) {
    fun shape() = RoundedCornerShape(topStart.dp, topEnd.dp, bottomEnd.dp, bottomStart.dp)

    /** The corners of a ring that stands [by] dp outside this thing. */
    fun grown(by: Float) = Corners(topStart + by, topEnd + by, bottomEnd + by, bottomStart + by)

    companion object {
        fun all(radius: Float) = Corners(radius, radius, radius, radius)

        /** Larger than any control is high: Compose scales it down to fully round ends. */
        val Pill = all(999f)
        val Card = all(24f)
        val Alert = all(14f)
        val Field = all(12f)
    }
}

/**
 * The corner game (docs/design.md, section 4): things that belong together stand [Gap] apart, corners on the outside of
 * the group are large, corners that touch a neighbour are small, and the chosen one is a pill.
 * The same rules as `CPCorners` and `CPBlock` in the Mac app, tested with the same numbers.
 */
object CornerGame {
    const val Outer = 20f
    const val Touching = 6f
    const val NearChosen = 14f
    const val CardOuter = 24f
    const val Gap = 4

    /** Item [i] of [count] buttons standing side by side. */
    fun row(i: Int, count: Int, chosen: Int?): Corners {
        if (i == chosen) return Corners.all(Outer)
        val left = if (i == 0) Outer else if (i - 1 == chosen) NearChosen else Touching
        val right = if (i == count - 1) Outer else if (i + 1 == chosen) NearChosen else Touching
        return Corners(left, right, right, left)
    }

    /** A block of cards, [rows] saying how many stand in each row. Large corners only where the block itself ends. */
    fun block(rows: List<Int>, outer: Float = CardOuter): List<Corners> =
        rows.flatMapIndexed { row, count ->
            (0 until count).map { i ->
                val first = i == 0
                val last = i == count - 1
                fun corner(atEnd: Boolean) = if (atEnd) outer else Touching
                Corners(
                    topStart = corner(row == 0 && first),
                    topEnd = corner(row == 0 && last),
                    bottomEnd = corner(row == rows.lastIndex && last),
                    bottomStart = corner(row == rows.lastIndex && first),
                )
            }
        }

    /**
     * Shares [count] things out over rows: as many beside each other as fit at [least] dp or wider, never more than
     * [most], and every row full. Four with room for three become 2 and 2, five become 3 and 2.
     */
    fun rows(count: Int, width: Float, least: Float, most: Int): List<Int> {
        if (count <= 0) return emptyList()
        val fit = ((width + Gap) / (least + Gap)).toInt().coerceIn(1, most)
        val rows = (count + fit - 1) / fit
        return (0 until rows).map { count / rows + if (it < count % rows) 1 else 0 }
    }
}
