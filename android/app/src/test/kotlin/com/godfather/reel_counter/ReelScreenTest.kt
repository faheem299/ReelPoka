package com.godfather.reel_counter

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

// Screen of the Galaxy M14: 1080 x 2408.
private const val W = 1080
private const val H = 2408

class ReelScreenTest {
    @Test
    fun reelsTabOpen_counts() {
        assertTrue(pagerCoversScreen(true, 0, 0, W, H, W, H))
    }

    @Test
    fun reelsTabKeptLoadedNextToHome_doesNotCount() {
        // Instagram keeps the Reels tab ready one swipe away: same view, off screen.
        assertFalse(pagerCoversScreen(false, W, 0, 2 * W, H, W, H))
    }

    @Test
    fun claimsVisibleButLiesOutsideTheScreen_doesNotCount() {
        assertFalse(pagerCoversScreen(true, W, 0, 2 * W, H, W, H))
    }

    @Test
    fun barelyPeekingInDuringATabSwipe_doesNotCount() {
        assertFalse(pagerCoversScreen(true, W - 150, 0, 2 * W - 150, H, W, H))
    }

    @Test
    fun mostlySwipedIn_counts() {
        assertTrue(pagerCoversScreen(true, 200, 0, W + 200, H, W, H))
    }

    @Test
    fun smallPreviewInsideAnotherScreen_doesNotCount() {
        assertFalse(pagerCoversScreen(true, 0, 900, W, 1500, W, H))
    }

    @Test
    fun reelUnderStatusAndNavigationBars_counts() {
        assertTrue(pagerCoversScreen(true, 0, -80, W, H + 140, W, H))
    }
}
