package ir.locket.locket

import android.Manifest
import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.content.ComponentName
import android.content.pm.PackageManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.os.PowerManager
import android.net.Uri
import android.provider.Settings
import android.os.Build
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private var smsPermissionResult: MethodChannel.Result? = null
    private var reminderPermissionResult: MethodChannel.Result? = null
    @Volatile private var destroyed = false

    // Audit R-096 L-16: SMS inbox decrypt/query work runs on a
    // single background thread, never the Android main thread;
    // results hop back to the UI thread for the channel reply.
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private fun runIo(result: MethodChannel.Result, block: () -> Any?) {
        ioExecutor.execute {
            try {
                val value = block()
                // R-097 M27: never reply into a destroyed engine.
                if (!destroyed) runOnUiThread {
                    if (!destroyed) result.success(value)
                }
            } catch (e: Exception) {
                if (!destroyed) runOnUiThread {
                    if (!destroyed) {
                        result.error("io_error", e.javaClass.simpleName, null)
                    }
                }
            }
        }
    }

    // Audit R-096 L-31: a second permission request must close
    // the previous pending result instead of leaking its Future.
    private fun claimSmsPermissionResult(result: MethodChannel.Result) {
        smsPermissionResult?.error("superseded", "replaced by a new request", null)
        smsPermissionResult = result
    }

    private fun claimReminderPermissionResult(result: MethodChannel.Result) {
        reminderPermissionResult?.error(
            "superseded", "replaced by a new request", null,
        )
        // R-097 H1: this was a self-call (infinite recursion ->
        // StackOverflowError crash on the first notification
        // permission request); assign like the SMS variant.
        reminderPermissionResult = result
    }

    override fun onDestroy() {
        // R-097 M27: close pending permission futures instead of
        // leaking them across recreation; stop IO replies.
        destroyed = true
        smsPermissionResult?.error("destroyed", "activity destroyed", null)
        smsPermissionResult = null
        reminderPermissionResult?.error(
            "destroyed", "activity destroyed", null,
        )
        reminderPermissionResult = null
        ioExecutor.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // FLAG_SECURE for the PIN and vault screens (design system
        // section 12): no screenshots, no recents preview. Dart side
        // is lib/core/secure_window.dart, which counts holders.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.locket.locket/secure_window",
        ).setMethodCallHandler { call, result ->
            if (call.method == "setSecure") {
                if (call.arguments as? Boolean == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        // Sensitive clipboard (audit C3): copy with
        // EXTRA_IS_SENSITIVE so Android 13+ hides the preview,
        // and clear without reading (Android 10+ blocks unfocused
        // reads, which made the Dart read-compare clear a no-op
        // once the user switched apps). Clear only touches the
        // clip when it still carries our label, so a newer user
        // copy survives.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.locket.locket/clipboard",
        ).setMethodCallHandler { call, result ->
            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE)
                as android.content.ClipboardManager
            when (call.method) {
                "copySensitive" -> {
                    val value = call.arguments as? String
                    if (value == null) {
                        result.error("bad_args", "copySensitive needs text", null)
                    } else {
                        val clip = android.content.ClipData.newPlainText(
                            CLIP_LABEL, value,
                        )
                        if (Build.VERSION.SDK_INT >= 33) {
                            clip.description.extras =
                                android.os.PersistableBundle().apply {
                                    putBoolean(
                                        android.content.ClipDescription
                                            .EXTRA_IS_SENSITIVE,
                                        true,
                                    )
                                }
                        }
                        clipboard.setPrimaryClip(clip)
                        result.success(null)
                    }
                }
                "clearSensitive" -> {
                    val label = clipboard.primaryClipDescription?.label
                    if (label?.toString() == CLIP_LABEL) {
                        if (Build.VERSION.SDK_INT >= 28) {
                            clipboard.clearPrimaryClip()
                        } else {
                            clipboard.setPrimaryClip(
                                android.content.ClipData.newPlainText("", ""),
                            )
                        }
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Bank-SMS bridge (step 5.2): permission status/request,
        // receiver preference mirror, encrypted inbox drain.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.locket.locket/sms",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(hasSmsPermission())
                "requestPermission" -> {
                    if (hasSmsPermission()) {
                        result.success(true)
                    } else {
                        claimSmsPermissionResult(result)
                        val wanted = mutableListOf(
                            Manifest.permission.RECEIVE_SMS,
                            Manifest.permission.READ_SMS,
                        )
                        if (Build.VERSION.SDK_INT >= 33) {
                            wanted.add(Manifest.permission.POST_NOTIFICATIONS)
                        }
                        ActivityCompat.requestPermissions(
                            this, wanted.toTypedArray(), SMS_REQUEST,
                        )
                    }
                }
                "setReceiverPrefs" -> {
                    val args = call.arguments as? Map<*, *>
                    SmsInboxStore.prefs(this).edit()
                        .putBoolean(
                            SmsInboxStore.PREF_TRACKING,
                            args?.get("trackingEnabled") as? Boolean ?: false,
                        )
                        .putBoolean(
                            SmsInboxStore.PREF_SILENT,
                            args?.get("silentNotifications") as? Boolean ?: true,
                        )
                        .putStringSet(
                            SmsInboxStore.PREF_NOTIFY_SENDERS,
                            (args?.get("notifySenderIds") as? List<*>)
                                ?.filterIsInstance<String>()
                                ?.toSet() ?: emptySet(),
                        )
                        .apply()
                    result.success(null)
                }
                "drainInbox" -> runIo(result) { SmsInboxStore.drain(this) }
                "ackInbox" -> {
                    val args = call.arguments as? Map<*, *>
                    val ids = (args?.get("ids") as? List<*>)
                        ?.filterIsInstance<String>()?.take(1000)
                        ?: emptyList()
                    runIo(result) {
                        SmsInboxStore.ack(this, ids)
                        null
                    }
                }
                "fetchInbox" -> {
                    // 3-month import (step 5.4): one page of the SMS
                    // inbox, oldest first. Raw bodies go to Dart
                    // memory only and are discarded after parsing.
                    val args = call.arguments as? Map<*, *>
                    val sinceMs = (args?.get("sinceMs") as? Number)?.toLong() ?: 0L
                    val offset = (args?.get("offset") as? Number)?.toInt() ?: 0
                    val limit = (args?.get("limit") as? Number)?.toInt() ?: 50
                    runIo(result) {
                        SmsInboxStore.queryInbox(this, sinceMs, offset, limit)
                    }
                }
                "countInbox" -> {
                    val args = call.arguments as? Map<*, *>
                    val sinceMs = (args?.get("sinceMs") as? Number)?.toLong() ?: 0L
                    runIo(result) { SmsInboxStore.countInbox(this, sinceMs) }
                }
                else -> result.notImplemented()
            }
        }
        // Onboarding permissions bridge (R-072): one status map
        // plus per-permission request/settings intents. SMS and
        // notifications are runtime permissions; exact alarm,
        // battery exemption and Xiaomi autostart live in system
        // settings, so those open the right screen and Dart
        // re-checks status on resume.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.locket.locket/permissions",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(permissionStatus())
                "requestSms" -> {
                    if (hasSmsPermission()) {
                        result.success(true)
                    } else {
                        claimSmsPermissionResult(result)
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(
                                Manifest.permission.RECEIVE_SMS,
                                Manifest.permission.READ_SMS,
                            ),
                            SMS_REQUEST,
                        )
                    }
                }
                "requestNotifications" -> {
                    if (hasNotificationPermission()) {
                        result.success(true)
                    } else if (Build.VERSION.SDK_INT >= 33) {
                        claimReminderPermissionResult(result)
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REMINDER_REQUEST,
                        )
                    } else {
                        result.success(true)
                    }
                }
                "openExactAlarmSettings" -> {
                    openExactAlarmSettings()
                    result.success(null)
                }
                "requestBatteryExemption" -> {
                    requestBatteryExemption()
                    result.success(null)
                }
                "openAutostartSettings" -> result.success(openAutostartSettings())
                // R-079/G05 persistent notification: Dart sends
                // these from the SMS-tracking toggle, onboarding
                // and shell entry; the handler lives in
                // PersistentNotification.kt (IMPORTANCE_MIN,
                // ongoing, silent, shade only on stock Android).
                "showPersistentNotification" -> {
                    PersistentNotification.setWanted(this, true)
                    result.success(null)
                }
                "hidePersistentNotification" -> {
                    PersistentNotification.setWanted(this, false)
                    result.success(null)
                }
                "openAppSettings" -> {
                    startActivity(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        ),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Reminder scheduling bridge (step 6.2, D-017): Dart
        // computes Jalali fire instants and mirrors them here;
        // titles are stored encrypted (ReminderStore).
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.locket.locket/reminders",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "syncReminders" -> {
                    val args = call.arguments as? Map<*, *>
                    // R-097 M28: bound the mirrored schedule.
                    val rawItems = (args?.get("items") as? List<*>)
                        ?.take(500) ?: emptyList<Any>()
                    val items = rawItems.mapNotNull { raw ->
                        val map = raw as? Map<*, *> ?: return@mapNotNull null
                        val id = map["id"] as? String ?: return@mapNotNull null
                        val fireAtMs = (map["fireAtMs"] as? Number)?.toLong()
                            ?: return@mapNotNull null
                        if (id.length > 256) return@mapNotNull null
                        ReminderStore.Item(
                            id = id,
                            fireAtMs = fireAtMs,
                            title = (map["title"] as? String ?: "")
                                .take(500),
                            body = (map["body"] as? String ?: "")
                                .take(2000),
                        )
                    }
                    runIo(result) {
                        ReminderStore.sync(this, items)
                        null
                    }
                }
                "hasPermission" -> result.success(hasNotificationPermission())
                "requestPermission" -> {
                    if (hasNotificationPermission()) {
                        result.success(true)
                    } else if (Build.VERSION.SDK_INT >= 33) {
                        claimReminderPermissionResult(result)
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REMINDER_REQUEST,
                        )
                    } else {
                        result.success(true)
                    }
                }
                "canScheduleExact" -> {
                    val alarmManager =
                        getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    result.success(
                        Build.VERSION.SDK_INT < 31 ||
                            alarmManager.canScheduleExactAlarms(),
                    )
                }
                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= 31) {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                        } catch (_: Exception) {
                            startActivity(
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                        }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun permissionStatus(): Map<String, Any> {
        val alarmManager =
            getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val powerManager =
            getSystemService(Context.POWER_SERVICE) as PowerManager
        val manufacturer = Build.MANUFACTURER ?: ""
        return mapOf(
            "sms" to hasSmsPermission(),
            "notifications" to hasNotificationPermission(),
            "exactAlarm" to (
                Build.VERSION.SDK_INT < 31 ||
                    alarmManager.canScheduleExactAlarms()
                ),
            "batteryExempt" to
                powerManager.isIgnoringBatteryOptimizations(packageName),
            "manufacturer" to manufacturer,
            "isXiaomi" to manufacturer.equals("Xiaomi", ignoreCase = true),
        )
    }

    private fun openExactAlarmSettings() {
        if (Build.VERSION.SDK_INT < 31) return
        try {
            startActivity(
                Intent(
                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                    Uri.parse("package:$packageName"),
                ),
            )
        } catch (_: Exception) {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                ),
            )
        }
    }

    private fun requestBatteryExemption() {
        val powerManager =
            getSystemService(Context.POWER_SERVICE) as PowerManager
        if (powerManager.isIgnoringBatteryOptimizations(packageName)) return
        try {
            startActivity(
                Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                ),
            )
        } catch (_: Exception) {
            try {
                startActivity(
                    Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
                )
            } catch (_: Exception) {
                startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName"),
                    ),
                )
            }
        }
    }

    /**
     * Xiaomi/MIUI autostart has no public API; try the known
     * MIUI security-center screens in order and report whether
     * one opened, so Dart can show honest manual guidance when
     * none did (R-072).
     */
    private fun openAutostartSettings(): Boolean {
        val candidates = listOf(
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.permissions.PermissionsEditorActivity",
            ),
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.appmanager.ApplicationsDetailsActivity",
            ),
        )
        for (component in candidates) {
            try {
                val intent = Intent().apply {
                    this.component = component
                    putExtra("package_name", packageName)
                    putExtra("package_label", "Locket")
                }
                startActivity(intent)
                return true
            } catch (_: Exception) {
                // Try the next known MIUI screen.
            }
        }
        return try {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                ),
            )
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(
                this, Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED

    private fun hasSmsPermission(): Boolean =
        ContextCompat.checkSelfPermission(
            this, Manifest.permission.RECEIVE_SMS,
        ) == PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(
                this, Manifest.permission.READ_SMS,
            ) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_REQUEST) {
            smsPermissionResult?.success(hasSmsPermission())
            smsPermissionResult = null
        }
        if (requestCode == REMINDER_REQUEST) {
            reminderPermissionResult?.success(hasNotificationPermission())
            reminderPermissionResult = null
        }
    }

    companion object {
        private const val CLIP_LABEL = "locket-secret"
        private const val SMS_REQUEST = 5202
        private const val REMINDER_REQUEST = 6202
    }
}
