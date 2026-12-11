package com.godfather.reel_counter

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Apps installed from these (or by a computer over USB) are never restricted.
private val APP_STORES = setOf(
    "com.android.vending",               // Play Store
    "com.sec.android.app.samsungapps",   // Galaxy Store
    "com.xiaomi.mipicks",
    "com.xiaomi.market",
    "com.huawei.appmarket",
    "com.heytap.market",                 // OPPO, realme, OnePlus
    "com.oppo.market",
    "com.bbk.appstore",                  // vivo
    "com.amazon.venezia",
    "com.android.shell"                  // adb / flutter install
)

class MainActivity : FlutterActivity() {
    private val channelName = "reel_counter/native"

    private fun prefs() =
        getSharedPreferences(ReelAccessibilityService.PREFS, Context.MODE_PRIVATE)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getTodayCount" ->
                        result.success(prefs().getInt(ReelAccessibilityService.todayKey(), 0))

                    "getLimit" ->
                        result.success(
                            prefs().getInt(
                                ReelAccessibilityService.LIMIT_KEY,
                                ReelAccessibilityService.DEFAULT_LIMIT
                            )
                        )

                    "setLimit" -> {
                        val limit = call.argument<Int>("limit")
                            ?: ReelAccessibilityService.DEFAULT_LIMIT
                        prefs().edit().putInt(ReelAccessibilityService.LIMIT_KEY, limit).apply()
                        result.success(null)
                    }

                    "getLimitEnabled" ->
                        result.success(
                            prefs().getBoolean(ReelAccessibilityService.LIMIT_ENABLED_KEY, false)
                        )

                    "setLimitEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        prefs().edit()
                            .putBoolean(ReelAccessibilityService.LIMIT_ENABLED_KEY, enabled)
                            .apply()
                        result.success(null)
                    }

                    "getHistory" -> {
                        val days = call.argument<Int>("days") ?: 7
                        val list = (days - 1 downTo 0).map {
                            prefs().getInt(ReelAccessibilityService.keyForDaysAgo(it), 0)
                        }
                        result.success(list)
                    }

                    "isServiceEnabled" -> result.success(isServiceEnabled())

                    "getSetupInfo" -> result.success(setupInfo())

                    "openAccessibilitySettings" -> {
                        openAccessibilitySettings()
                        result.success(null)
                    }

                    "openAppInfo" -> {
                        tryStart(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null)
                            ),
                            fresh = true
                        )
                        result.success(null)
                    }

                    // A web, mailto: or other link, in whatever app handles it.
                    // False if no app can.
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        result.success(
                            url != null && tryStart(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        )
                    }

                    "getVersion" -> result.success(
                        try {
                            packageManager.getPackageInfo(packageName, 0).versionName
                        } catch (e: Exception) {
                            null
                        }
                    )

                    "getDistanceStats" -> {
                        val p = prefs()
                        val today =
                            p.getFloat(ReelAccessibilityService.todayDistKey(), 0f).toDouble()
                        val week = (0..6).sumOf {
                            p.getFloat(ReelAccessibilityService.distKeyForDaysAgo(it), 0f)
                                .toDouble()
                        }
                        val total = p.all
                            .filterKeys { it.startsWith("dist_") }
                            .values
                            .sumOf { ((it as? Float) ?: 0f).toDouble() }
                        result.success(mapOf("today" to today, "week" to week, "total" to total))
                    }

                    "getDistanceHistory" -> {
                        val days = call.argument<Int>("days") ?: 7
                        val list = (days - 1 downTo 0).map {
                            prefs().getFloat(ReelAccessibilityService.distKeyForDaysAgo(it), 0f)
                                .toDouble()
                        }
                        result.success(list)
                    }

                    "getTheme" -> result.success(prefs().getString("theme_id", "default"))

                    "setTheme" -> {
                        val id = call.argument<String>("id") ?: "default"
                        prefs().edit().putString("theme_id", id).apply()
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    // What the setup guide needs to know about this phone.
    private fun setupInfo(): Map<String, Any> {
        val installer = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                packageManager.getInstallSourceInfo(packageName).installingPackageName
            } else {
                @Suppress("DEPRECATION")
                packageManager.getInstallerPackageName(packageName)
            }
        } catch (e: Exception) {
            null
        }
        return mapOf(
            "brand" to Build.MANUFACTURER,
            "sdk" to Build.VERSION.SDK_INT,
            // Android 13+ greys out the switch for apps installed from a file
            // (not an app store) until "Allow restricted settings" is tapped.
            "mayBeRestricted" to
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && installer !in APP_STORES)
        )
    }

    private fun openAccessibilitySettings() {
        val service = ComponentName(this, ReelAccessibilityService::class.java).flattenToString()
        // Straight to Reelpoka's own switch, on phones that support it.
        val details = Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS")
            .putExtra(Intent.EXTRA_COMPONENT_NAME, service)
        if (tryStart(details, fresh = true)) return
        // Otherwise the list, with Reelpoka highlighted where the phone supports it.
        val highlight = Bundle().apply { putString(":settings:fragment_args_key", service) }
        tryStart(
            Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                .putExtra(":settings:fragment_args_key", service)
                .putExtra(":settings:show_fragment_args", highlight),
            fresh = true
        )
    }

    // fresh: build the Settings page anew. Otherwise Android brings back a
    // Settings screen left open earlier, as it was: an App info page opened
    // before the switch was tried lacks "Allow restricted settings", and the
    // switch's own button would land on App info instead of the switch.
    private fun tryStart(intent: Intent, fresh: Boolean = false): Boolean = try {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (fresh) intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TASK)
        startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    }

    private fun isServiceEnabled(): Boolean {
        val enabled = Settings.Secure.getString(
            contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        val me = ComponentName(this, ReelAccessibilityService::class.java)
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == me }
    }
}