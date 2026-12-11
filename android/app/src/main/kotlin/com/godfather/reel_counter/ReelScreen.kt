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

/**
 * Did the reel pager turn to another reel?
 *
 * The pager's scroll events say which reels are on screen (fromIndex..toIndex):
 * two while a swipe is under way, one once it settles. Only a swipe that
 * settles on a different reel is a turn. A swipe that snaps back, a number
 * that changes without a swipe, or a pager that doesn't say (-1) is not.
 * YouTube's Shorts pager works like this, and its text isn't always readable.
 */
internal class PageTurns {
    private var page = -1       // the reel it last settled on
    private var turnFrom = -1   // where the swipe under way started, -1 = none
    private var turnStartedAt = 0L

    /** One scroll event. Returns when the finished turn began, or null. */
    fun scrolled(fromIndex: Int, toIndex: Int, now: Long): Long? {
        if (fromIndex < 0 || toIndex < fromIndex) return null
        if (fromIndex != toIndex) {
            if (turnFrom < 0 && page in fromIndex..toIndex) {
                turnFrom = page
                turnStartedAt = now
            }
            return null
        }
        val from = turnFrom
        page = fromIndex
        turnFrom = -1
        return if (from >= 0 && fromIndex != from) turnStartedAt else null
    }
}
