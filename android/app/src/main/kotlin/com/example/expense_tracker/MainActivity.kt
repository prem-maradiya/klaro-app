package com.example.expense_tracker

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Battery optimisation without REQUEST_IGNORE_BATTERY_OPTIMIZATIONS.
        // Google Play restricts that permission to a short list of app types
        // (finance trackers are not on it). Reading the current state needs no
        // permission, and the settings list lets the user decide themselves.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "klaro/battery")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isIgnoring" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }
                    "openSettings" -> result.success(openBatterySettings())
                    else -> result.notImplemented()
                }
            }
    }

    // Some phone brands remove the standard battery list; fall back to this
    // app's own settings page, where battery options also live.
    private fun openBatterySettings(): Boolean {
        val intents = listOf(
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.fromParts("package", packageName, null)),
        )
        for (intent in intents) {
            try {
                startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
                // try the next one
            }
        }
        return false
    }
}
