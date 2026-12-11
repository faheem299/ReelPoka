package com.godfather.reel_counter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// Scroll events from YouTube's Shorts pager say which Shorts are on screen:
// fromIndex..toIndex. Two while a swipe is under way, one once it settles.
class PageTurnsTest {
    private val pages = PageTurns()

    @Test
    fun swipeToTheNextShortIsATurn() {
        assertNull(pages.scrolled(4, 4, 100)) // showing Short 4
        assertNull(pages.scrolled(4, 5, 200)) // 4 and 5 both on screen
        assertNull(pages.scrolled(4, 5, 300))
        assertEquals(200L, pages.scrolled(5, 5, 400)) // settled on 5; began at 200
    }

    @Test
    fun swipeBackIsATurn() {
        pages.scrolled(5, 5, 100)
        pages.scrolled(4, 5, 200)
        assertEquals(200L, pages.scrolled(4, 4, 400))
    }

    @Test
    fun swipeThatSnapsBackIsNotATurn() {
        pages.scrolled(4, 4, 100)
        pages.scrolled(4, 5, 200)
        assertNull(pages.scrolled(4, 4, 400))
    }

    @Test
    fun settlingAgainOnTheSameShortIsNotATurn() {
        pages.scrolled(4, 4, 100)
        assertNull(pages.scrolled(4, 4, 200))
    }

    @Test
    fun numberChangingWithoutASwipeIsNotATurn() {
        // e.g. Shorts added above the one on screen
        pages.scrolled(4, 4, 100)
        assertNull(pages.scrolled(5, 5, 200))
    }

    @Test
    fun swipeBeforeAnyShortSettledIsNotATurnButTheNextOneIs() {
        assertNull(pages.scrolled(4, 5, 100))
        assertNull(pages.scrolled(5, 5, 300))
        pages.scrolled(5, 6, 1_000)
        assertEquals(1_000L, pages.scrolled(6, 6, 1_200))
    }

    @Test
    fun rangeAwayFromTheShortOnScreenIsNotATurn() {
        pages.scrolled(4, 4, 100)
        assertNull(pages.scrolled(7, 8, 200))
        assertNull(pages.scrolled(8, 8, 300))
    }

    @Test
    fun pagerThatDoesNotSayWhichShortIsShowingNeverTurns() {
        assertNull(pages.scrolled(-1, -1, 100))
        assertNull(pages.scrolled(-1, -1, 200))
        assertNull(pages.scrolled(-1, -1, 300))
    }
}
