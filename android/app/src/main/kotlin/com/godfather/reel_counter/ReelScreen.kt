package com.godfather.reel_counter

/**
 * Is a reel viewer really what the user is looking at?
 *
 * Instagram keeps its Reels tab loaded next to Home (one swipe away), so the
 * reel viewer exists even while the user scrolls the feed. It only counts when
 * it is shown and covers at least half the screen both ways. That also skips a
 * tab that is only peeking in during a swipe.
 */
internal fun pagerCoversScreen(
    visibleToUser: Boolean,
    left: Int,
    top: Int,
    right: Int,
    bottom: Int,
    screenW: Int,
    screenH: Int
): Boolean {
    if (!visibleToUser || screenW <= 0 || screenH <= 0) return false
    val shownW = minOf(right, screenW) - maxOf(left, 0)
    val shownH = minOf(bottom, screenH) - maxOf(top, 0)
    return shownW * 2 >= screenW && shownH * 2 >= screenH
}
