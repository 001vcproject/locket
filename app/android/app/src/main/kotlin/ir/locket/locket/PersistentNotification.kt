package ir.locket.locket

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * R-079/G05: the persistent, silent "Locket is active"
 * notification the owner asked for. It is an ongoing
 * notification on an IMPORTANCE_MIN channel: on stock Android
 * that means no status-bar icon and no sound/vibration/badge;
 * it only appears when the notification shade is pulled down.
 * MIUI/Xiaomi may still show an icon depending on its own
 * notification settings; that is outside the app's control and
 * the owner was told so.
 *
 * Dart drives it through the permissions channel
 * (showPersistentNotification / hidePersistentNotification in
 * lib/features/onboarding/permissions.dart), tied to the bank-SMS
 * tracking toggle: shown while tracking is on, cancelled when
 * the owner turns tracking off. The wanted state is remembered
 * here so the boot receiver can restore it after a restart or
 * an app update without waiting for the next unlock. The
 * notification is static: it is posted/cancelled only on state
 * change, so it costs no battery between changes. It never
 * touches the passive SMS receiver.
 */
object PersistentNotification {
    private const val CHANNEL_ID = "locket_status_v2"
    private const val OLD_CHANNEL_ID = "locket_status"
    private const val NOTIFICATION_ID = 7901
    private const val PREFS = "locket_persistent_notification"
    private const val PREF_WANTED = "wanted"

    /** R-093: bank-SMS notifications group under this ongoing
     * status notification (it is the group summary/parent), so
     * the shade shows one Locket stack, not separate entries. */
    const val GROUP_KEY = "ir.locket.locket.STATUS_GROUP"

    fun setWanted(context: Context, wanted: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(PREF_WANTED, wanted)
            .apply()
        if (wanted) show(context) else hide(context)
    }

    /** Boot / package-replaced restore (ReminderBootReceiver). */
    fun restoreIfWanted(context: Context) {
        val wanted = context
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(PREF_WANTED, false)
        if (wanted) show(context)
    }

    private fun show(context: Context) {
        // Without the notifications permission (Android 13+) the
        // system drops the post silently; check first so the
        // wanted state simply takes effect once granted and the
        // app next calls setWanted.
        if (!NotificationManagerCompat.from(context)
                .areNotificationsEnabled()
        ) {
            return
        }
        val manager = context.getSystemService(
            Context.NOTIFICATION_SERVICE,
        ) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "وضعیت لاکت",
                NotificationManager.IMPORTANCE_MIN,
            ).apply {
                description =
                    "اعلان ثابت و بی‌صدای فعال بودن ردیابی پیامک بانکی"
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            // R-093: channel importance is immutable once
            // created, so the shade-only behaviour ships on a
            // fresh IMPORTANCE_MIN channel and the v1.2.0
            // channel is deleted on existing installs.
            manager.deleteNotificationChannel(OLD_CHANNEL_ID)
            manager.createNotificationChannel(channel)
        }
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or
                PendingIntent.FLAG_IMMUTABLE,
        )
        // R-093: own component (logo tile + one line) and a
        // real monochrome small icon; the full-colour launcher
        // raster rendered as an empty square. IMPORTANCE_MIN +
        // PRIORITY_MIN keep it out of the status bar on stock
        // Android (shade only, like a media player); MIUI may
        // still surface an icon by its own settings.
        val content = RemoteViews(
            context.packageName,
            R.layout.notification_status,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_locket)
            .setContentTitle("لاکت فعال است")
            .setCustomContentView(content)
            .setCustomBigContentView(content)
            .setColor(0xFF2148C9.toInt())
            .setOngoing(true)
            .setGroup(GROUP_KEY)
            .setGroupSummary(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(contentIntent)
            .build()
        try {
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Permission revoked between the check and the post;
            // the wanted state stays saved for the next grant.
        }
    }

    private fun hide(context: Context) {
        val manager = context.getSystemService(
            Context.NOTIFICATION_SERVICE,
        ) as NotificationManager
        manager.cancel(NOTIFICATION_ID)
    }
}
