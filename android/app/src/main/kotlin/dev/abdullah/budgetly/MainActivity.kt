package dev.abdullah.budgetly

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity (not FlutterActivity) is required by local_auth —
// the biometric prompt silently fails ("cancelled") without it.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "budgetly/capture")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEnabled" -> result.success(listenerEnabled())
                    "setAvailable" -> {
                        setListenerAvailable(call.argument<Boolean>("available")!!)
                        result.success(null)
                    }
                    "openSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                        result.success(null)
                    }
                    "getPending" -> result.success(CaptureQueue.of(this).pending())
                    "removePending" -> {
                        val saved = requireNotNull(call.argument<List<String>>("texts"))
                        CaptureQueue.of(this).remove(saved.toSet())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun listenerEnabled(): Boolean {
        val flat = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        return flat.split(":").any { it.contains(packageName) }
    }

    // A disabled component is never bound, so it cannot read notifications.
    private fun setListenerAvailable(available: Boolean) {
        packageManager.setComponentEnabledSetting(
            ComponentName(this, CaptureListener::class.java),
            if (available) {
                PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            },
            PackageManager.DONT_KILL_APP,
        )
    }
}
