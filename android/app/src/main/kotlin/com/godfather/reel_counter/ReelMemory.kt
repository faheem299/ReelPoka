package com.godfather.reel_counter

private const val SAME_REEL_MS = 2500L   // labels still filling in after a swipe
private const val SEEN_WINDOW_MS = 8000L
private const val MIN_GAP_MS = 700L
private const val SCROLL_DEBOUNCE_MS = 900L
private const val TURN_CLAIM_MS = 10_000L // a Short's text loads within this after a swipe
private const val RETURN_GRACE_MS = 3000L // the app redraws the reel after being away

/**
 * One app's memory of the reel on screen. Decides when what the service sees
 * is a new reel. Plain Kotlin, so it can be tested on the computer.
 *
 * A reel is recognised by its fingerprint (author, caption and so on). While
 * one reel plays, its fingerprint can change (labels load late, the author
 * hides with the controls, the caption opens), and the reel screen can stop
 * being recognised for a while (paused, comments open, share sheet, another
 * app). It still counts once: the reel is remembered until a different one
 * replaces it, and a fingerprint that shows nothing new is the same reel.
 */
internal class ReelMemory {
    private var lastSig: String? = null
    private val current = HashSet<String>()     // every fingerprint the reel on screen has shown
    private val seen = HashMap<String, Long>()  // fingerprint -> last time it was on screen
    private var lastCountAt = 0L
    // A swipe counted the reel on screen before its fingerprint was read.
    // Until this time, the next new fingerprint is that reel's.
    private var claimUntil = 0L

    // Away from the reel screen: another app in front, or this app showing
    // something else (a share sheet, comments, another screen).
    private var leftForApp = false
    private var offReel = false
    private var backAt = Long.MIN_VALUE / 2  // when the reel screen came back
    // Back from another app straight to the reel. Until this time, a
    // fingerprint that shares a part with the reel is that reel, redrawn.
    private var lenientUntil = 0L

    /** Another app came to the front (the share sheet, WhatsApp, Messenger...). */
    fun leftApp() {
        leftForApp = true
    }

    /**
     * One look at the screen. True when it shows a new reel to count.
     * [sig] is the reel's fingerprint, null if none could be read.
     * [scrolled]: the app scrolled, maybe to a new reel (used without a fingerprint).
     * [turnStartedAt]: the reel pager just turned to another reel (see [PageTurns]);
     * when that swipe began.
     */
    fun look(
        onReel: Boolean,
        sig: String?,
        now: Long,
        scrolled: Boolean = false,
        turnStartedAt: Long? = null
    ): Boolean {
        if (!onReel) {
            offReel = true
            leftForApp = false // the app came back to something else first
            return false
        }
        if (leftForApp || offReel) {
            backAt = now
            if (leftForApp) lenientUntil = now + RETURN_GRACE_MS
            leftForApp = false
            offReel = false
        }
        // A swipe to another reel counts it, unless its fingerprint already did
        // while the swipe was under way, or it's the reel the user just left.
        val turned = turnStartedAt != null &&
            lastCountAt < turnStartedAt &&
            !justLeft(sig, now)
        if (turned) countSwipe(now, TURN_CLAIM_MS)
        if (sig != null) return isNewReel(sig, now) || turned
        // No fingerprint: a scroll may be a swipe to a new reel. Not just after
        // the reel screen came back, while the app lays it out again.
        if (!turned && scrolled &&
            now - lastCountAt > SCROLL_DEBOUNCE_MS &&
            now - backAt > RETURN_GRACE_MS
        ) {
            countSwipe(now, SAME_REEL_MS)
            return true
        }
        return turned
    }

    // Swiped back to a reel that was on screen moments ago.
    private fun justLeft(sig: String?, now: Long): Boolean {
        if (sig == null || sig in current) return false
        val seenAt = seen[sig] ?: return false
        return now - seenAt <= SEEN_WINDOW_MS
    }

    private fun countSwipe(now: Long, claimMs: Long) {
        lastCountAt = now
        claimUntil = now + claimMs
    }

    private fun isNewReel(sig: String, now: Long): Boolean {
        val seenAt = seen[sig]
        seen[sig] = now
        if (sig in current) {
            lastSig = sig
            return false
        }
        val prev = lastSig
        lastSig = sig
        forgetOld(now)

        // Nothing the reel hasn't shown already: part of its text (the rest not
        // drawn yet, or hidden with the controls), or its caption opened.
        if (nothingNew(sig)) {
            current.add(sig)
            return false
        }
        // Redrawn after coming back from another app, a little differently.
        if (now < lenientUntil && current.any { sharesPart(it, sig) }) {
            current.add(sig)
            return false
        }
        // A swipe already counted this reel before its text had loaded.
        if (now < claimUntil) {
            claimUntil = 0L
            startReel(sig)
            return false
        }
        // The labels filled in after the swipe (author first, caption later).
        if (prev != null &&
            now - lastCountAt < SAME_REEL_MS &&
            sharesPart(prev, sig)
        ) {
            current.add(sig)
            return false
        }
        startReel(sig)
        // On screen moments ago (swiped back to it), or flicked past too fast.
        if (seenAt != null && now - seenAt <= SEEN_WINDOW_MS) return false
        if (now - lastCountAt <= MIN_GAP_MS) return false
        lastCountAt = now
        return true
    }

    // Every part of [sig] is one the reel on screen has shown, maybe cut short.
    private fun nothingNew(sig: String): Boolean {
        val parts = partsOf(sig)
        if (parts.isEmpty()) return false
        val known = current.flatMap { partsOf(it) }
        return parts.all { p -> known.any { samePart(p, it) } }
    }

    private fun startReel(sig: String) {
        current.clear()
        current.add(sig)
    }

    private fun forgetOld(now: Long) {
        if (seen.size <= 30) return
        val iter = seen.entries.iterator()
        while (iter.hasNext()) {
            if (now - iter.next().value > SEEN_WINDOW_MS) iter.remove()
        }
    }
}

private fun sharesPart(a: String, b: String): Boolean {
    val pa = a.split('|').filter { it.length >= 6 }
    val pb = b.split('|').filter { it.length >= 6 }
    return pa.any { it in pb }
}

// The texts a fingerprint is made of (author, caption...), without empty ones.
private fun partsOf(sig: String): List<String> =
    sig.split('|').map { it.trim() }.filter { it.isNotEmpty() }

// The same text, maybe cut short: "Packing for Bali… more" is the start of the
// full caption, and the service cuts long texts at 50 characters.
private fun samePart(a: String, b: String): Boolean {
    if (a == b) return true
    val x = beforeEllipsis(a)
    val y = beforeEllipsis(b)
    val shorter = if (x.length <= y.length) x else y
    val longer = if (x.length <= y.length) y else x
    return shorter.length >= 8 && longer.startsWith(shorter)
}

private fun beforeEllipsis(s: String): String {
    val cut = listOf(s.indexOf('…'), s.indexOf("...")).filter { it >= 0 }.minOrNull()
    return if (cut == null) s else s.substring(0, cut).trimEnd()
}
