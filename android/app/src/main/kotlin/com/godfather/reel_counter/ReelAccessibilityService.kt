package com.godfather.reel_counter

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.abs

private const val YOUTUBE = "com.google.android.youtube"
private const val INSTAGRAM = "com.instagram.android"
private const val MESSENGER = "com.facebook.orca"
private const val FACEBOOK = "com.facebook.katana"
private const val YT_PAGER_ID = "com.google.android.youtube:id/reel_recycler"
private const val IG_PAGER_ID = "com.instagram.android:id/clips_viewer_view_pager"

// The Shorts player's view ids differ between YouTube versions, so any of
// these will do (the pager first: its texts make the fingerprint). The pager
// id is also used by the Shorts shelf on Home; the full-screen check skips that.
private val YT_PLAYER_IDS = listOf(
    YT_PAGER_ID,
    "com.google.android.youtube:id/reel_watch_fragment_root",
    "com.google.android.youtube:id/reel_player_page_container",
    "com.google.android.youtube:id/reel_watch_player"
)

private enum class Mode { PAGER, BROWSER, IN_APP, LABELS }

// How to recognise and fingerprint a reel screen in one app.
private class Profile(
    val mode: Mode,
    val pagerIds: List<String> = emptyList(), // PAGER: view ids that exist only on the reel screen
    val textCount: Int = 1,                   // PAGER: how many long texts go into the fingerprint
    val scrollFallback: Boolean = false,      // count on scroll if no fingerprint could be read
    val header: String? = null,               // LABELS/BROWSER/IN_APP: "Reels" title at the top
    val turnIds: Set<String> = emptySet()     // pagers whose scroll events say when they turn (PageTurns)
)

private class Inspect(
    val onReel: Boolean,
    val sig: String?  // fingerprint of the reel on screen
)

// Each app keeps its own memory so apps never interfere with each other.
private class AppState {
    var lastCheckAt = 0L
    var onReel = false
    var loggedSig: String? = null
    val memory = ReelMemory()
    val pages = PageTurns()
    var turnStartedAt: Long? = null  // the pager turned to another reel; not looked at yet
}

private val PROFILES = mapOf(
    YOUTUBE to Profile(Mode.PAGER, YT_PLAYER_IDS, 1, turnIds = setOf(YT_PAGER_ID)),
    INSTAGRAM to Profile(Mode.PAGER, listOf(IG_PAGER_ID), 2, scrollFallback = true),
    FACEBOOK to Profile(Mode.LABELS, scrollFallback = true, header = "Reels"),
    "com.android.chrome" to Profile(Mode.BROWSER, scrollFallback = true, header = "Reels"),
    "com.sec.android.app.sbrowser" to Profile(Mode.BROWSER, scrollFallback = true, header = "Reels"),
    MESSENGER to Profile(Mode.IN_APP, scrollFallback = true, header = "Reels")
)

private val TARGET_PACKAGES = PROFILES.keys

// Chat apps: scrolling here never counts as distance and never triggers the distance limit.
private val MESSAGING_PACKAGES = setOf(
    "com.whatsapp",
    "com.whatsapp.w4b",
    "org.telegram.messenger",
    "org.telegram.messenger.web",
    "org.thunderdog.challegram",
    "com.google.android.apps.messaging",
    "com.samsung.android.messaging"
)

// Parts of Instagram view ids that only exist on the DM screens.
private val IG_CHAT_ID_PARTS = listOf(
    "direct_thread", "row_thread", "thread_composer", "direct_inbox", "inbox_refreshable"
)

// Labels that belong to buttons and navigation, not to the reel itself.
private val UI_LABEL_PARTS = listOf(
    "button", "tab ", "notification", "double tap", "search", "menu", "react to",
    "reactions", "comments", "shares", " views"
)

private fun isUiLabel(s: String): Boolean {
    val l = s.lowercase()
    return UI_LABEL_PARTS.any { l.contains(it) }
}

// Windows that open over an app without leaving it: the notification shade, keyboards.
private fun isOverlay(pkg: String): Boolean =
    pkg == "com.android.systemui" ||
        pkg.contains("inputmethod", ignoreCase = true) ||
        pkg.contains("honeyboard", ignoreCase = true) ||
        pkg.contains("keyboard", ignoreCase = true)

class ReelAccessibilityService : AccessibilityService() {

    companion object {
        const val TAG = "ReelCounter"
        const val PREFS = "reel_prefs"
        const val LIMIT_KEY = "daily_limit"
        const val LIMIT_ENABLED_KEY = "limit_enabled"
        const val DEFAULT_LIMIT = 50
        const val DIST_LIMIT_KEY = "dist_limit_m"
        const val DIST_LIMIT_ENABLED_KEY = "dist_limit_enabled"
        const val DEFAULT_DIST_LIMIT_M = 100

        private const val BLOCK_THROTTLE_MS = 500L
        private const val DIST_BLOCK_THROTTLE_MS = 1500L
        private const val CHECK_MS = 250L
        private const val FLUSH_MS = 2000L
        private const val CONTEXT_CACHE_MS = 600L

        // The "Reels" title sits near the top; web pages get a little more room
        // because the browser's own bar pushes the page down.
        private const val APP_HEADER_FRACTION = 0.2f
        private const val WEB_HEADER_FRACTION = 0.3f

        private val REEL_URL_PARTS = listOf(
            "facebook.com/reel",
            "instagram.com/reel",
            "youtube.com/shorts",
            "fb.watch"
        )

        private fun dayKey(prefix: String, daysAgo: Int): String {
            val cal = Calendar.getInstance()
            cal.add(Calendar.DAY_OF_YEAR, -daysAgo)
            return prefix + SimpleDateFormat("yyyy-MM-dd", Locale.US).format(cal.time)
        }

        fun todayKey(): String = "count_" + SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        fun keyForDaysAgo(daysAgo: Int): String = dayKey("count_", daysAgo)
        fun distKeyForDaysAgo(daysAgo: Int): String = dayKey("dist_", daysAgo)
        fun todayDistKey(): String = distKeyForDaysAgo(0)
    }

    private val handler = Handler(Looper.getMainLooper())
    private var blocking = false
    private var lastBlockAt = 0L
    private var lastDistBlockAt = 0L
    private var lastDumpAt = 0L
    private val states = HashMap<String, AppState>()

    // Scroll distance tracking
    private var pendingCm = 0f
    private var lastFlushAt = 0L
    private val lastScrollY = HashMap<String, Int>()

    // Short-lived answers to "is this the chat part of the app?"
    private val ctxCache = HashMap<String, Pair<Long, Boolean>>()

    // Apps where scrolling must never close anything (system, phone, keyboards, launchers, us).
    private val distExempt = setOf(
        "com.android.systemui",
        "com.android.settings",
        "com.android.phone",
        "com.android.incallui",
        "com.android.dialer",
        "com.google.android.dialer",
        "com.samsung.android.dialer",
        "com.samsung.android.incallui",
        "com.android.emergency"
    )

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val type = event.eventType
        val pkg = event.packageName?.toString() ?: return

        // Another app came to the front (sharing to WhatsApp, the home screen...):
        // the reel apps behind it were left, and redraw their reel when back.
        if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && !isOverlay(pkg)) {
            for ((app, s) in states) if (app != pkg) s.memory.leftApp()
        }

        // Scroll distance and distance limit.
        // Not for this app, not for chat screens. Distance is not recorded while a reel is on screen.
        if (type == AccessibilityEvent.TYPE_VIEW_SCROLLED &&
            pkg != packageName &&
            countsForDistance(pkg)
        ) {
            if (states[pkg]?.onReel != true) recordScroll(event, pkg)
            checkDistanceLimit(pkg)
        }

        if (blocking) return
        if (type != AccessibilityEvent.TYPE_VIEW_SCROLLED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        ) return

        val profile = PROFILES[pkg] ?: return
        val st = states.getOrPut(pkg) { AppState() }

        val now = System.currentTimeMillis()
        // Read before the check below skips events, so the end of a swipe is never missed.
        if (type == AccessibilityEvent.TYPE_VIEW_SCROLLED && profile.turnIds.isNotEmpty()) {
            noteTurn(event, profile, st, now)
        }
        if (now - st.lastCheckAt < CHECK_MS) return
        st.lastCheckAt = now

        val root = rootInActiveWindow ?: return
        // Only the app's own window shows its reels. Its events can arrive while
        // another window is in front (coming back from WhatsApp, the shade down).
        val front = root.packageName?.toString()
        if (front != null && front != pkg) return
        val ins = inspect(profile, root, now)
        st.onReel = ins.onReel
        val turnStartedAt = st.turnStartedAt
        st.turnStartedAt = null

        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val limitEnabled = prefs.getBoolean(LIMIT_ENABLED_KEY, false)
        val limit = prefs.getInt(LIMIT_KEY, DEFAULT_LIMIT)
        val count = prefs.getInt(todayKey(), 0)

        // Limit reached: block reel screens, stop counting.
        if (limitEnabled && limit > 0 && count >= limit) {
            if (ins.onReel && now - lastBlockAt >= BLOCK_THROTTLE_MS) {
                lastBlockAt = now
                block(count, limit)
            }
            return
        }

        val counted = st.memory.look(
            ins.onReel, ins.sig, now,
            scrolled = profile.scrollFallback && type == AccessibilityEvent.TYPE_VIEW_SCROLLED,
            turnStartedAt = turnStartedAt
        )
        if (ins.sig != null && ins.sig != st.loggedSig) {
            st.loggedSig = ins.sig
            Log.d(TAG, "sig: ${ins.sig}")
        }
        if (!counted) return

        val newCount = count + 1
        prefs.edit().putInt(todayKey(), newCount).apply()
        val how = when {
            turnStartedAt != null -> " (swiped)"
            ins.sig == null -> " (scrolled)"
            else -> ""
        }
        Log.d(TAG, "Reel #$newCount / $limit ($pkg)$how")
    }

    // A scroll event from a reel pager: remember it if the pager turned to another reel.
    private fun noteTurn(event: AccessibilityEvent, profile: Profile, st: AppState, now: Long) {
        val id = event.source?.viewIdResourceName ?: return
        if (id !in profile.turnIds) return
        val startedAt = st.pages.scrolled(event.fromIndex, event.toIndex, now) ?: return
        st.turnStartedAt = startedAt
        Log.d(TAG, "pager turned to ${event.fromIndex} (${event.packageName})")
    }

    // ---------- Per-app inspection ----------

    private fun inspect(profile: Profile, root: AccessibilityNodeInfo, now: Long): Inspect =
        when (profile.mode) {
            Mode.PAGER -> {
                // The viewer can be loaded but off screen (Instagram keeps the
                // Reels tab ready next to Home), so it must actually be showing.
                // Ids are tried in order; most of the time the first one is found.
                var pager: AccessibilityNodeInfo? = null
                var offScreen: AccessibilityNodeInfo? = null
                for (id in profile.pagerIds) {
                    val found = root.findAccessibilityNodeInfosByViewId(id)
                    pager = found.firstOrNull { isOnScreen(it) }
                    if (pager != null) break
                    if (offScreen == null) offScreen = found.firstOrNull()
                }
                if (pager == null) {
                    offScreen?.let { n ->
                        val r = Rect().also { n.getBoundsInScreen(it) }
                        dump("reel viewer off screen", listOf("visible=${n.isVisibleToUser}", r.toShortString()), now)
                    }
                    Inspect(false, null)
                } else {
                    Inspect(true, signatureOf(visibleTexts(pager, 200), profile.textCount))
                }
            }
            Mode.BROWSER -> inspectBrowser(profile, root, now)
            Mode.IN_APP -> inspectInApp(profile, root, now)
            Mode.LABELS -> inspectLabels(profile, root, now, APP_HEADER_FRACTION)
        }

    private fun isOnScreen(node: AccessibilityNodeInfo): Boolean {
        val r = Rect()
        node.getBoundsInScreen(r)
        val dm = resources.displayMetrics
        return pagerCoversScreen(
            node.isVisibleToUser, r.left, r.top, r.right, r.bottom,
            dm.widthPixels, dm.heightPixels
        )
    }

    // Chrome / Samsung Internet.
    // A reel URL is enough. On Facebook, reels opened from the feed keep a normal
    // URL, so there the page is recognised by its "Reels" header instead.
    private fun inspectBrowser(profile: Profile, root: AccessibilityNodeInfo, now: Long): Inspect {
        val url = findUrl(root, false)
        return when {
            isReelUrl(url) -> Inspect(true, url)
            isFacebookUrl(url) -> inspectLabels(profile, root, now, WEB_HEADER_FRACTION)
            else -> Inspect(false, null)
        }
    }

    // Messenger: chats are never reels. Only its built-in browser (a WebView) can be
    // a reel screen, either by a reel link or by the Facebook "Reels" header.
    private fun inspectInApp(profile: Profile, root: AccessibilityNodeInfo, now: Long): Inspect {
        if (findWebView(root) == null) return Inspect(false, null)
        val url = findUrl(root, true)
        if (url != null) return Inspect(true, url)
        return inspectLabels(profile, root, now, WEB_HEADER_FRACTION)
    }

    // The reel is identified by the longest author/caption labels on screen.
    // The Reels tab has a big "Reels" title at the top. Reels opened from the feed
    // have no title, but show the full-screen reel viewer instead.
    private fun inspectLabels(
        profile: Profile,
        root: AccessibilityNodeInfo,
        now: Long,
        topFraction: Float
    ): Inspect {
        val header = profile.header ?: return Inspect(false, null)
        val screenH = resources.displayMetrics.heightPixels
        val labels = labelsWithTop(root, 400)

        val viewer = looksLikeReelViewer(labels, screenH)
        val hasHeader = labels.any {
            it.first.equals(header, ignoreCase = true) && it.second < screenH * topFraction
        }
        if (!hasHeader && !viewer) {
            dumpScreen(root, now)
            return Inspect(false, null)
        }

        if (viewer) {
            val vs = viewerSignature(labels, screenH)
            if (vs != null) return Inspect(true, vs)
        }

        val body = labels.map { it.first }
            .filter { it.length >= 8 && !isUiLabel(it) }
            .distinct()
            .sortedByDescending { it.length }
            .take(2)

        if (body.isEmpty()) {
            dump("reels labels", labels.map { it.first }, now)
            return Inspect(true, null)
        }
        return Inspect(true, body.joinToString("|") { it.take(50) })
    }

    // Facebook's full-screen reel viewer (opened from the feed, Video tab or Reels tab).
    private fun looksLikeReelViewer(labels: List<Pair<String, Int>>, screenH: Int): Boolean {
        val topLimit = screenH * 0.1f
        val fullScreenVideo = labels.any {
            it.first.startsWith("Tap to show video controls", ignoreCase = true) &&
                it.second < topLimit
        }
        val reelMarker = labels.any {
            it.first.equals("Reel", ignoreCase = true) ||
                it.first.startsWith("Reel. Swipe up", ignoreCase = true)
        }
        val likeButton = labels.any { it.first.startsWith("Like button", ignoreCase = true) }
        val back = labels.any { it.first.equals("Back", ignoreCase = true) }
        return fullScreenVideo && reelMarker && likeButton && back
    }

    // Author + caption only. Comment previews, like counts and share counts change
    // while the reel plays and must stay out of the fingerprint.
    private fun viewerSignature(labels: List<Pair<String, Int>>, screenH: Int): String? {
        val author = labels.map { it.first }
            .firstOrNull { it.startsWith("View ") && it.endsWith("reels") }
            ?.take(40)
        val caption = labels.firstOrNull {
            it.second <= screenH * 0.03f &&
                !it.first.equals("Reel", ignoreCase = true) &&
                !it.first.startsWith("Tap to show", ignoreCase = true)
        }?.first?.take(50)
        if (author == null && caption == null) return null
        return "${author ?: ""}|${caption ?: ""}"
    }

    // Fingerprint: channel handle (text starting with @) + the longest text(s).
    private fun signatureOf(texts: List<String>, n: Int): String? {
        val handle = texts.firstOrNull { it.startsWith("@") }?.take(40)
        val longest = texts
            .filter { it.length >= 8 }
            .distinct()
            .sortedByDescending { it.length }
            .take(n)
        if (handle == null && longest.isEmpty()) return null
        return "${handle ?: ""}|" + longest.joinToString("|") { it.take(50) }
    }

    private fun visibleTexts(start: AccessibilityNodeInfo, maxNodes: Int): List<String> {
        val out = mutableListOf<String>()
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(start)
        var visited = 0
        while (queue.isNotEmpty() && visited < maxNodes) {
            val node = queue.removeFirst()
            visited++
            if (!node.isVisibleToUser) continue
            val label = node.text?.toString()
            if (!label.isNullOrBlank()) out.add(label)
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it) }
            }
        }
        return out
    }

    // Visible labels (text, or description if there is no text) with their top edge on screen.
    private fun labelsWithTop(start: AccessibilityNodeInfo, maxNodes: Int): List<Pair<String, Int>> {
        val out = mutableListOf<Pair<String, Int>>()
        val rect = Rect()
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(start)
        var visited = 0
        while (queue.isNotEmpty() && visited < maxNodes) {
            val node = queue.removeFirst()
            visited++
            if (!node.isVisibleToUser) continue
            val label = (node.text?.toString()?.takeIf { it.isNotBlank() }
                ?: node.contentDescription?.toString())?.trim()
            if (!label.isNullOrEmpty()) {
                node.getBoundsInScreen(rect)
                out.add(label to rect.top)
            }
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it) }
            }
        }
        return out
    }

    private fun isReelUrl(url: String?): Boolean =
        url != null && REEL_URL_PARTS.any { url.contains(it, ignoreCase = true) }

    private fun isFacebookUrl(url: String?): Boolean =
        url != null && (url.contains("facebook.com", ignoreCase = true) ||
            url.contains("fb.com", ignoreCase = true) ||
            url.contains("fb.watch", ignoreCase = true))

    // Browsers: the address bar (an EditText).
    // Loose mode (in-app browsers): any visible text that contains a reel link.
    private fun findUrl(root: AccessibilityNodeInfo, loose: Boolean): String? {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        while (queue.isNotEmpty() && visited < 400) {
            val node = queue.removeFirst()
            visited++
            val t = node.text?.toString()
            if (node.className?.toString() == "android.widget.EditText") {
                if (!t.isNullOrBlank() && t.contains('.')) return t
            }
            if (loose) {
                if (isReelUrl(t)) return t
                val d = node.contentDescription?.toString()
                if (isReelUrl(d)) return d
            }
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it) }
            }
        }
        return null
    }

    private fun findWebView(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        while (queue.isNotEmpty() && visited < 400) {
            val node = queue.removeFirst()
            visited++
            if (node.className?.toString() == "android.webkit.WebView") return node
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it) }
            }
        }
        return null
    }

    // Debug: log what the screen exposes when we couldn't make a fingerprint.
    private fun dump(what: String, texts: List<String>, now: Long) {
        if (now - lastDumpAt < 2000) return
        lastDumpAt = now
        Log.d(TAG, "$what: ${texts.take(14).map { it.take(60) }}")
    }

    // Debug only: shows what the Facebook reel viewer exposes. Remove once fixed.
    private fun dumpScreen(root: AccessibilityNodeInfo, now: Long) {
        if (now - lastDumpAt < 2000) return
        lastDumpAt = now
        val rect = Rect()
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        val lines = mutableListOf<String>()
        while (queue.isNotEmpty() && visited < 250 && lines.size < 45) {
            val node = queue.removeFirst()
            visited++
            if (node.isVisibleToUser) {
                val label = (node.text?.toString()?.takeIf { it.isNotBlank() }
                    ?: node.contentDescription?.toString())?.take(30)
                val id = node.viewIdResourceName?.substringAfter(":id/")
                val cls = node.className?.toString()?.substringAfterLast('.')
                if (label != null || id != null || cls?.contains("Video") == true) {
                    node.getBoundsInScreen(rect)
                    lines.add("$cls|$id|$label|${rect.top}-${rect.bottom}")
                }
            }
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it) }
            }
        }
        Log.d(TAG, "fb screen: $lines")
    }

    // ---------- Where does scrolling count? ----------

    private fun cached(key: String, compute: () -> Boolean): Boolean {
        val now = System.currentTimeMillis()
        val hit = ctxCache[key]
        if (hit != null && now - hit.first < CONTEXT_CACHE_MS) return hit.second
        val value = compute()
        ctxCache[key] = now to value
        return value
    }

    // Messenger counts only while its built-in browser (a WebView) is open.
    private fun messengerBrowserOpen(): Boolean = cached(MESSENGER) {
        val root = rootInActiveWindow
        root != null && findWebView(root) != null
    }

    // Instagram DMs are recognised by their view ids.
    private fun instagramChatOpen(): Boolean = cached(INSTAGRAM) {
        val root = rootInActiveWindow ?: return@cached false
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        var found: String? = null
        val ids = mutableListOf<String>()
        while (queue.isNotEmpty() && visited < 300 && found == null) {
            val node = queue.removeFirst()
            visited++
            val id = node.viewIdResourceName
            if (id != null) {
                if (ids.size < 14) ids.add(id.substringAfter(":id/"))
                if (IG_CHAT_ID_PARTS.any { id.contains(it, ignoreCase = true) }) found = id
            }
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it) }
            }
        }
        if (found != null) {
            Log.d(TAG, "IG chat screen: $found")
        } else {
            dump("ig ids", ids, System.currentTimeMillis())
        }
        found != null
    }

    private fun countsForDistance(pkg: String): Boolean = when {
        pkg in MESSAGING_PACKAGES -> false
        pkg == MESSENGER -> messengerBrowserOpen()
        pkg == INSTAGRAM -> !instagramChatOpen()
        else -> true
    }

    // ---------- Scroll distance ----------

    private fun recordScroll(event: AccessibilityEvent, pkg: String) {
        val dm = resources.displayMetrics
        var dy = 0
        var dx = 0
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            dy = abs(event.scrollDeltaY)
            dx = abs(event.scrollDeltaX)
        }
        if (dy == 0 && dx == 0 && event.scrollY >= 0) {
            val prev = lastScrollY[pkg]
            if (prev != null) dy = abs(event.scrollY - prev)
            lastScrollY[pkg] = event.scrollY
        }
        if (dy == 0 && dx == 0) return

        val maxPx = dm.heightPixels * 3
        if (dy > maxPx || dx > maxPx) return

        addDistanceCm(pxToCmY(dy.toFloat()) + pxToCmX(dx.toFloat()))
    }

    private fun pxToCmY(px: Float): Float {
        val dm = resources.displayMetrics
        val dpi = if (dm.ydpi > 0f) dm.ydpi else dm.densityDpi.toFloat()
        return px / dpi * 2.54f
    }

    private fun pxToCmX(px: Float): Float {
        val dm = resources.displayMetrics
        val dpi = if (dm.xdpi > 0f) dm.xdpi else dm.densityDpi.toFloat()
        return px / dpi * 2.54f
    }

    private fun addDistanceCm(cm: Float) {
        pendingCm += cm
        val now = System.currentTimeMillis()
        if (now - lastFlushAt >= FLUSH_MS) flushDistance(now)
    }

    private fun flushDistance(now: Long = System.currentTimeMillis()) {
        lastFlushAt = now
        if (pendingCm <= 0f) return
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val key = todayDistKey()
        prefs.edit().putFloat(key, prefs.getFloat(key, 0f) + pendingCm).apply()
        Log.d(TAG, "dist +${"%.1f".format(pendingCm)} cm")
        pendingCm = 0f
    }

    // ---------- Distance limit ----------

    private fun isDistExempt(pkg: String): Boolean =
        pkg == packageName ||
            pkg in distExempt ||
            pkg.contains("launcher", ignoreCase = true) ||
            pkg.contains("inputmethod", ignoreCase = true) ||
            pkg.contains("honeyboard", ignoreCase = true)

    private fun checkDistanceLimit(pkg: String) {
        if (isDistExempt(pkg)) return
        val now = System.currentTimeMillis()
        if (now - lastDistBlockAt < DIST_BLOCK_THROTTLE_MS) return

        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(DIST_LIMIT_ENABLED_KEY, false)) return
        val limitCm = prefs.getInt(DIST_LIMIT_KEY, DEFAULT_DIST_LIMIT_M) * 100f
        val usedCm = prefs.getFloat(todayDistKey(), 0f) + pendingCm
        if (limitCm <= 0f || usedCm < limitCm) return

        lastDistBlockAt = now
        flushDistance(now)
        Toast.makeText(
            this,
            "Scroll limit reached (${(usedCm / 100f).toInt()} m)",
            Toast.LENGTH_SHORT
        ).show()
        Log.d(TAG, "Distance limit hit in $pkg")
        performGlobalAction(GLOBAL_ACTION_HOME)
    }

    // ---------- Reel blockade ----------

    private fun block(count: Int, limit: Int) {
        if (blocking) return
        blocking = true
        Toast.makeText(this, "Reel limit reached ($count/$limit)", Toast.LENGTH_SHORT).show()
        Log.d(TAG, "Blocked at $count / $limit")
        exitApp(0)
    }

    private fun exitApp(attempt: Int) {
        val pkg = rootInActiveWindow?.packageName?.toString()
        if (pkg !in TARGET_PACKAGES) {
            blocking = false
            return
        }
        if (attempt >= 6) {
            performGlobalAction(GLOBAL_ACTION_HOME)
            blocking = false
            return
        }
        performGlobalAction(GLOBAL_ACTION_BACK)
        handler.postDelayed({ exitApp(attempt + 1) }, 350)
    }

    override fun onInterrupt() {
        flushDistance()
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        flushDistance()
        return super.onUnbind(intent)
    }
}