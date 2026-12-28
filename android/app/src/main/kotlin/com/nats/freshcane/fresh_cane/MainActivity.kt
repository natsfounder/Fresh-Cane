package com.nats.freshcane.fresh_cane

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.nats.freshcane.fresh_cane/app_icon"
    private val prefsName = "fresh_cane_icon_prefs"
    private val keyPendingAlias = "pending_alias"

    private val allAliases = listOf(
        "LauncherDefault",
        "LauncherDiwali",
        "LauncherPongal",
        "LauncherChristmas",
        "LauncherNewYear",
        "LauncherEid",
        "LauncherIndependenceDay"
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setPendingAppIcon" -> {
                        val alias = call.argument<String>("alias")
                        if (alias != null && allAliases.contains(alias)) {
                            getSharedPreferences(prefsName, Context.MODE_PRIVATE)
                                .edit()
                                .putString(keyPendingAlias, alias)
                                .apply()
                            result.success(true)
                        } else {
                            result.error("INVALID_ALIAS", "Unknown icon alias: $alias", null)
                        }
                    }
                    "getCurrentAppIcon" -> {
                        result.success(getCurrentlyEnabledAlias())
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onStop() {
        super.onStop()
        applyPendingAliasIfNeeded()
    }

    private fun getCurrentlyEnabledAlias(): String {
        val pm = packageManager
        val pkg = packageName
        for (alias in allAliases) {
            val component = ComponentName(pkg, "$pkg.$alias")
            val state = pm.getComponentEnabledSetting(component)
            if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                return alias
            }
        }
        return "LauncherDefault"
    }

    private fun applyPendingAliasIfNeeded() {
        val prefs = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val pendingAlias = prefs.getString(keyPendingAlias, null) ?: return
        if (!allAliases.contains(pendingAlias)) return

        val currentAlias = getCurrentlyEnabledAlias()
        if (pendingAlias == currentAlias) {
            prefs.edit().remove(keyPendingAlias).apply()
            return
        }

        try {
            val pm = packageManager
            val pkg = packageName

            // Enable target alias first so there is always an active launcher entry
            pm.setComponentEnabledSetting(
                ComponentName(pkg, "$pkg.$pendingAlias"),
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )

            // Disable all other aliases
            for (alias in allAliases) {
                if (alias != pendingAlias) {
                    pm.setComponentEnabledSetting(
                        ComponentName(pkg, "$pkg.$alias"),
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                }
            }

            prefs.edit().remove(keyPendingAlias).apply()
        } catch (_: Exception) {
            // Keep pending alias so it can safely retry on next background transition
        }
    }
}
