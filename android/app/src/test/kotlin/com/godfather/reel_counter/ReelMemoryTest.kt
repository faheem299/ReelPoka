package com.godfather.reel_counter

import org.junit.Assert.assertEquals
import org.junit.Test

// Fingerprints as the Facebook reel viewer gives them: author | caption.
private const val ANA_SUNSET = "View Ana's reels|Sunset at the beach"
private const val ANA_COFFEE = "View Ana's reels|Morning coffee routine"
private const val BEN_DOG = "View Ben's reels|My dog learns a trick"

// Clock times are large in real life; start well after 0.
private const val T0 = 1_000_000L

class ReelMemoryTest {
    private val memory = ReelMemory()
    private var counted = 0

    // The service looks at the screen about 4 times a second.
    private fun see(sig: String?, at: Long, scrolled: Boolean = false) {
        if (memory.look(onReel = true, sig = sig, now = at, scrolled = scrolled)) counted++
    }

    private fun watch(sig: String, from: Long, to: Long) {
        var t = from
        while (t <= to) {
            see(sig, t)
            t += 250
        }
    }

    // The reel screen wasn't recognised: paused, comments open, notification
    // shade pulled down, or another app opened.
    private fun notRecognised(at: Long) {
        if (memory.look(onReel = false, sig = null, now = at)) counted++
    }

    // ---- What must keep working ----

    @Test
    fun aReelCountsOnceWhileItPlays() {
        watch(ANA_SUNSET, T0, T0 + 30_000)
        assertEquals(1, counted)
    }

    @Test
    fun theNextReelCounts() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        watch(BEN_DOG, T0 + 6_250, T0 + 12_000)
        assertEquals(2, counted)
    }

    @Test
    fun theNextReelBySameAuthorCounts() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        watch(ANA_COFFEE, T0 + 6_250, T0 + 12_000)
        assertEquals(2, counted)
    }

    @Test
    fun labelsFillingInAfterTheSwipeCountOnce() {
        see("View Ana's reels|", T0)
        watch(ANA_SUNSET, T0 + 400, T0 + 5_000)
        assertEquals(1, counted)
    }

    @Test
    fun aSwipeBeforeTheLabelsLoadCountsOnce() {
        see(null, T0, scrolled = true)
        see(null, T0 + 300, scrolled = true) // same swipe, still moving
        watch(ANA_SUNSET, T0 + 1_200, T0 + 6_000)
        assertEquals(1, counted)
    }

    @Test
    fun comingBackToAReelLaterAfterOthersCountsAgain() {
        watch(ANA_SUNSET, T0, T0 + 5_000)
        watch(BEN_DOG, T0 + 5_250, T0 + 20_000)
        watch(ANA_SUNSET, T0 + 20_250, T0 + 25_000) // 15 s later: watched again
        assertEquals(3, counted)
    }

    // ---- Facebook double counts ----

    @Test
    fun pausingOrOpeningCommentsThenComingBackCountsOnce() {
        watch(ANA_SUNSET, T0, T0 + 10_000)
        notRecognised(T0 + 10_250)
        notRecognised(T0 + 18_000)
        watch(ANA_SUNSET, T0 + 18_250, T0 + 25_000)
        assertEquals(1, counted)
    }

    @Test
    fun aMomentaryMissLongAfterTheReelStartedCountsOnce() {
        watch(ANA_SUNSET, T0, T0 + 12_000)
        notRecognised(T0 + 12_250)
        watch(ANA_SUNSET, T0 + 12_500, T0 + 20_000)
        assertEquals(1, counted)
    }

    @Test
    fun switchingAppsAndComingBackToTheSameReelCountsOnce() {
        watch(ANA_SUNSET, T0, T0 + 4_000)
        notRecognised(T0 + 4_250)
        watch(ANA_SUNSET, T0 + 64_000, T0 + 70_000)
        assertEquals(1, counted)
    }

    @Test
    fun authorLabelHidingAndComingBackCountsOnce() {
        watch(ANA_SUNSET, T0, T0 + 1_000)
        watch("|Sunset at the beach", T0 + 1_250, T0 + 9_000)
        watch(ANA_SUNSET, T0 + 9_250, T0 + 15_000)
        assertEquals(1, counted)
    }

    @Test
    fun swipingBackToTheReelJustWatchedDoesNotCountItAgain() {
        watch(ANA_SUNSET, T0, T0 + 10_000)
        watch(BEN_DOG, T0 + 10_250, T0 + 12_000)
        watch(ANA_SUNSET, T0 + 12_250, T0 + 15_000)
        assertEquals(2, counted)
    }

    // ---- Sharing a reel and coming back ----

    // Another app came to the front: the share sheet, WhatsApp, Messenger.
    private fun leftApp() = memory.leftApp()

    @Test
    fun backFromSharingWhileTheReelRedrawsCountsOnce() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        leftApp() // shared it to WhatsApp
        see("View Ana's reels|", T0 + 40_000) // back: the caption isn't drawn yet
        watch(ANA_SUNSET, T0 + 40_250, T0 + 46_000)
        assertEquals(1, counted)
    }

    @Test
    fun backFromSharingWithTheCaptionSlowToComeBackCountsOnce() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        leftApp()
        watch("View Ana's reels|", T0 + 40_000, T0 + 45_000)
        watch(ANA_SUNSET, T0 + 45_250, T0 + 50_000)
        assertEquals(1, counted)
    }

    @Test
    fun backFromSharingWithOtherTextNextToTheAuthorCountsOnce() {
        watch(YT_ANA, T0, T0 + 6_000)
        leftApp()
        see("@anacooks|Some other label on screen", T0 + 30_000) // for a moment
        watch(YT_ANA, T0 + 30_250, T0 + 36_000)
        assertEquals(1, counted)
    }

    @Test
    fun scrollingWhileTheAppRedrawsAfterSharingDoesNotCount() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        leftApp()
        see(null, T0 + 30_000, scrolled = true) // lists lay out again, no text yet
        watch(ANA_SUNSET, T0 + 30_500, T0 + 36_000)
        assertEquals(1, counted)
    }

    @Test
    fun closingTheShareSheetDoesNotCountTheReelAgain() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        notRecognised(T0 + 6_250) // the share sheet covers the reel
        notRecognised(T0 + 15_000)
        see(null, T0 + 15_250, scrolled = true) // closed: the reel lays out again
        watch(ANA_SUNSET, T0 + 15_500, T0 + 20_000)
        assertEquals(1, counted)
    }

    @Test
    fun aReelSwipedToRightAfterComingBackCounts() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        leftApp()
        watch(ANA_SUNSET, T0 + 30_000, T0 + 30_750)
        watch(BEN_DOG, T0 + 31_000, T0 + 36_000)
        assertEquals(2, counted)
    }

    @Test
    fun backToTheFeedThenAnotherReelBySameAuthorCounts() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        leftApp()
        notRecognised(T0 + 30_000) // the app came back on its feed
        watch(ANA_COFFEE, T0 + 31_000, T0 + 36_000)
        assertEquals(2, counted)
    }

    @Test
    fun anotherReelBySameAuthorFromTheirProfileCounts() {
        watch(ANA_SUNSET, T0, T0 + 6_000)
        notRecognised(T0 + 6_250) // Ana's profile
        see("View Ana's reels|", T0 + 10_000) // another of her reels, caption not drawn yet
        watch(ANA_COFFEE, T0 + 10_250, T0 + 16_000)
        assertEquals(2, counted)
    }

    // ---- The same reel reading differently while it plays ----

    @Test
    fun authorHidingLongAfterTheReelStartedCountsOnce() {
        watch(ANA_SUNSET, T0, T0 + 5_000)
        watch("|Sunset at the beach", T0 + 5_250, T0 + 9_000) // the controls faded out
        watch(ANA_SUNSET, T0 + 9_250, T0 + 15_000)
        assertEquals(1, counted)
    }

    @Test
    fun openingTheFullCaptionCountsOnce() {
        watch(IG_BALI_SHORT, T0, T0 + 5_000)
        watch(IG_BALI_FULL, T0 + 5_250, T0 + 12_000) // tapped "more"
        assertEquals(1, counted)
    }

    @Test
    fun aNewCaptionThatStartsTheSameWayCounts() {
        watch(IG_BALI_SHORT, T0, T0 + 5_000)
        watch(IG_LISBON, T0 + 5_250, T0 + 10_000)
        assertEquals(2, counted)
    }

    // ---- YouTube Shorts: the pager tells when it turned to another Short ----

    // The look right after a swipe settled. [startedAt]: when the swipe began.
    private fun swiped(sig: String?, startedAt: Long, at: Long) {
        if (memory.look(onReel = true, sig = sig, now = at, turnStartedAt = startedAt)) counted++
    }

    @Test
    fun shortsWithUnreadableTextCountOnEverySwipe() {
        see(null, T0) // just opened Shorts: nothing to go on yet
        swiped(null, T0 + 5_000, T0 + 5_300)
        see(null, T0 + 6_000)
        swiped(null, T0 + 9_000, T0 + 9_300)
        assertEquals(2, counted)
    }

    @Test
    fun shortsWhoseTextReadsTheSameEveryTimeCountOnEverySwipe() {
        watch("|Subscribe", T0, T0 + 5_000)
        swiped("|Subscribe", T0 + 5_000, T0 + 5_300)
        watch("|Subscribe", T0 + 5_500, T0 + 9_000)
        swiped("|Subscribe", T0 + 9_000, T0 + 9_300)
        assertEquals(3, counted)
    }

    @Test
    fun shortCountedByItsTextMidSwipeIsNotCountedAgainWhenTheSwipeEnds() {
        watch(YT_ANA, T0, T0 + 5_000)
        see(YT_BEN, T0 + 5_150) // the next Short's text, mid-swipe
        swiped(YT_BEN, T0 + 5_000, T0 + 5_400)
        watch(YT_BEN, T0 + 5_650, T0 + 9_000)
        assertEquals(2, counted)
    }

    @Test
    fun shortCountedByTheSwipeIsNotCountedAgainWhenItsTextLoads() {
        watch(YT_ANA, T0, T0 + 5_000)
        swiped(YT_ANA, T0 + 5_000, T0 + 5_300) // old text still up
        watch(YT_BEN, T0 + 6_500, T0 + 12_000)
        assertEquals(2, counted)
    }

    @Test
    fun swipingBackToTheShortJustWatchedDoesNotCountItAgain() {
        watch(YT_ANA, T0, T0 + 5_000)
        swiped(YT_BEN, T0 + 5_000, T0 + 5_300)
        watch(YT_BEN, T0 + 5_550, T0 + 8_000)
        swiped(YT_ANA, T0 + 8_000, T0 + 8_300) // back up
        watch(YT_ANA, T0 + 8_550, T0 + 10_000)
        assertEquals(2, counted)
    }
}

// Fingerprints as YouTube gives them: @handle | title.
private const val YT_ANA = "@anacooks|Five minute pasta"
private const val YT_BEN = "@bentravels|Night train to Kyoto"

// Fingerprints as Instagram gives them: the two longest texts, each cut to 50.
private const val IG_BALI_SHORT = "|ana.travels · Original audio|Packing for Bali… more"
private const val IG_BALI_FULL =
    "|Packing for Bali with only a carry-on. Here's ever|ana.travels · Original audio"
private const val IG_LISBON = "|ana.travels · Original audio|Packing for Lisbon in winter"
