package ir.locket.locket

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.provider.Telephony
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.app.Notification
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.util.Calendar
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Background bank-SMS capture (step 5.2, R-028/R-043/R-047).
 *
 * The encrypted database key is unavailable while the app is locked
 * or killed, so the receiver encrypts each raw message with a
 * dedicated Android Keystore AES-256-GCM key (not auth-bound, so
 * background delivery works; separate from the PIN/biometric slots)
 * into an on-device inbox directory. Raw SMS text is never stored
 * in plaintext and never leaves the phone. After the next unlock
 * Dart drains the inbox through the method channel, parses, and
 * queues pending-review items; sender approval is step 5.3.
 */
object SmsInboxStore {
    // R-097 M25: one lock for key creation + store/drain/ack.
    // Two receiver threads could both miss the key and generate
    // it; the second generation overwrote the alias and made
    // the first message undecryptable.
    private val lock = Any()
    private const val KEY_ALIAS = "locket_sms_inbox"
    private const val PREFS = "locket_sms"
    const val PREF_TRACKING = "tracking_enabled"
    const val PREF_SILENT = "silent_notifications"

    // Approved sender IDs Dart mirrors here (phase-5 audit): the
    // silent notification may only announce these senders, so a
    // personal SMS never poses as a bank message. Per-card
    // notification mutes are already folded into this list.
    const val PREF_NOTIFY_SENDERS = "notify_sender_ids"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun key(): SecretKey = synchronized(lock) { keyLocked() }

    private fun keyLocked(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let {
            return it.secretKey
        }
        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore",
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    private fun dir(context: Context): File =
        File(context.filesDir, "sms_inbox").apply { mkdirs() }

    // Audit R-096 L-17: bounded retention for the encrypted
    // inbox -- at most 500 entries, none older than 30 days.
    // The catch-up inbox scan covers anything pruned here.
    private fun prune(context: Context) {
        val files = dir(context).listFiles()
            ?.filter { it.name.endsWith(".enc") }
            ?.sortedBy { it.lastModified() }
            ?: return
        val cutoff = System.currentTimeMillis() - 30L * 24 * 60 * 60 * 1000
        val alive = files.filter { file ->
            if (file.lastModified() < cutoff) {
                file.delete()
                false
            } else {
                true
            }
        }
        // Keep room for the entry about to be written.
        alive.dropLast(499).forEach { it.delete() }
    }

    /**
     * Conservative native filter (audit R-096 L-17): store only
     * approved senders (mirrored by Dart), known bank sender IDs,
     * OTP-shaped messages (needed for purchase enrichment,
     * R-030), or messages with a digit plus a bank word. Personal
     * messages never touch disk.
     */
    fun shouldStore(
        sender: String,
        body: String,
        approvedSenders: Set<String>,
    ): Boolean {
        if (sender in approvedSenders) return true
        val senderLower = sender.lowercase()
        val bankSenders = listOf(
            "bank", "blu", "melli", "mellat", "tejarat", "sepah",
            "refah", "saderat", "parsian", "pasargad", "saman",
            "shahr", "ayandeh", "dey", "maskan", "keshavarzi",
            "karafarin", "sina", "resalat", "mehr", "dima",
            "بانک", "بلو", "ملی", "ملت", "تجارت", "سپه", "رفاه",
            "صادرات", "پارسیان", "پاسارگاد", "سامان", "شهر",
            "آینده", "مسکن", "کشاورزی", "کارآفرین", "سینا",
            "رسالت", "مهر",
        )
        // Exact-ish sender match: a personal mobile number or an
        // unrelated alpha ID containing a substring must not pass
        // on sender alone unless it looks like a bank ID.
        val senderIsBank = bankSenders.any { token ->
            senderLower == token ||
                senderLower.startsWith(token) ||
                senderLower.endsWith(token)
        }
        val normalized = body.map { ch ->
            when (ch) {
                in '۰'..'۹' -> '0' + (ch - '۰')
                in '٠'..'٩' -> '0' + (ch - '٠')
                else -> ch
            }
        }.joinToString("")
        val hasDigit = normalized.any { it.isDigit() }
        if (!hasDigit) return senderIsBank
        val otpWords = listOf(
            "رمز پویا", "رمز یکبار", "رمز یک بار", "رمز یک‌بار",
            "کد تایید", "کد تأیید", "کد فعالسازی", "کد فعال‌سازی",
            "کد خرید", "رمز دوم",
        )
        if (otpWords.any { body.contains(it) }) return true
        if (Regex("رمز[:：\\s]*[0-9]{4,}").containsMatchIn(normalized)) {
            return true
        }
        if (senderIsBank) return true
        val bankWords = listOf(
            "واریز", "برداشت", "موجودی", "مانده", "حساب", "کارت",
            "خرید", "پرداخت", "انتقال", "کارمزد", "بانک", "ریال",
            "تومان", "سپرده", "قسط", "چک", "تراکنش", "پایانه",
            "شبا", "ساتنا", "پایا", "پل",
        )
        return bankWords.any { body.contains(it) }
    }

    /** Encrypts one assembled message; envelope is iv.ciphertext. */
    fun store(context: Context, sender: String, body: String, receivedAt: Long) =
        synchronized(lock) { storeLocked(context, sender, body, receivedAt) }

    private fun storeLocked(
        context: Context, sender: String, body: String, receivedAt: Long,
    ) {
        // R-097 M25 bounds: a multipart flood cannot fill disk
        // or memory; a real bank SMS is far below these.
        val safeSender = sender.take(64)
        val safeBody = body.take(10000)
        prune(context)
        val payload = JSONObject()
            .put("sender", safeSender)
            .put("body", safeBody)
            .put("receivedAt", receivedAt)
            .toString()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val sealed = cipher.doFinal(payload.toByteArray(Charsets.UTF_8))
        val envelope = Base64.encodeToString(cipher.iv, Base64.NO_WRAP) +
            "." + Base64.encodeToString(sealed, Base64.NO_WRAP)
        // Audit M9: atomic write (tmp + rename) so a kill
        // mid-write never leaves a partial .enc behind.
        val id = UUID.randomUUID().toString()
        val tmp = File(dir(context), "$id.tmp")
        tmp.writeText(envelope)
        if (!tmp.renameTo(File(dir(context), "$id.enc"))) {
            tmp.delete()
            throw IllegalStateException("inbox rename failed")
        }
    }

    /**
     * Decrypts every inbox entry (oldest first) WITHOUT deleting
     * it (audit M9 two-phase drain): Dart acks ids after the
     * messages are processed and stored, so a crash or Dart error
     * redelivers instead of losing a bank SMS. Entries that fail
     * to decrypt are quarantined as .bad (capped) rather than
     * deleted, so a transient Keystore failure is not data loss.
     */
    fun drain(context: Context): List<Map<String, Any>> =
        synchronized(lock) { drainLocked(context) }

    private fun drainLocked(context: Context): List<Map<String, Any>> {
        val files = dir(context).listFiles()
            ?.filter { it.name.endsWith(".enc") }
            ?.sortedBy { it.lastModified() }
            ?: return emptyList()
        val result = mutableListOf<Map<String, Any>>()
        for (file in files.take(500)) {
            try {
                // R-097 M25: never read an unbounded file.
                if (file.length() > 256 * 1024) {
                    throw IllegalStateException("inbox entry too large")
                }
                val parts = file.readText().split(".")
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(
                    Cipher.DECRYPT_MODE, key(),
                    GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)),
                )
                val clear = cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP))
                val json = JSONObject(String(clear, Charsets.UTF_8))
                result.add(
                    mapOf(
                        "id" to file.name.removeSuffix(".enc"),
                        "sender" to json.optString("sender"),
                        "body" to json.optString("body"),
                        "receivedAt" to json.optLong("receivedAt"),
                    ),
                )
            } catch (_: Exception) {
                // Quarantine, never silently delete (audit M9).
                val bad = File(dir(context), file.name + ".bad")
                if (!file.renameTo(bad)) file.delete()
                pruneQuarantine(context)
            }
        }
        return result
    }

    /** Deletes acked inbox entries after Dart processed them. */
    fun ack(context: Context, ids: List<String>) = synchronized(lock) {
        val safe = ids.take(1000)
            .filter { it.matches(Regex("[A-Za-z0-9-]{1,64}")) }
        for (id in safe) {
            File(dir(context), "$id.enc").delete()
        }
    }

    private fun pruneQuarantine(context: Context) {
        val bad = dir(context).listFiles()
            ?.filter { it.name.endsWith(".bad") }
            ?.sortedBy { it.lastModified() }
            ?: return
        // Keep the newest 20 quarantined entries for diagnosis.
        bad.dropLast(20).forEach { it.delete() }
    }

    /**
     * One page of the device SMS inbox at/after [sinceMs], oldest
     * first, for the 3-month import (step 5.4, R-026). Needs
     * READ_SMS (requested only from the explanation page); without
     * it the query returns empty. Bodies are handed to Dart memory
     * for parsing and never stored here (R-047).
     */
    fun queryInbox(
        context: Context,
        sinceMs: Long,
        offset: Int,
        limit: Int,
    ): List<Map<String, Any>> {
        val uri = Telephony.Sms.Inbox.CONTENT_URI
        val projection = arrayOf(
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
        )
        val selection = "${Telephony.Sms.DATE} >= ?"
        val selectionArgs = arrayOf(sinceMs.toString())
        // R-083: the SMS provider (seen on MIUI) ignores the
        // Bundle QUERY_ARG_LIMIT/OFFSET paging arguments and
        // returns the whole window for every page, which made
        // the import recount the same messages (99,528 shown).
        // The classic sort-order LIMIT clause is honored by the
        // telephony provider, so page with that on every version.
        val safeLimit = limit.coerceIn(1, 500)
        val safeOffset = offset.coerceAtLeast(0)
        // Audit R-096 L-31: some providers reject LIMIT in the
        // sort order with more than SecurityException. Fall back
        // to a plain query and page with moveToPosition.
        var pagedByProvider = true
        val cursor = try {
            context.contentResolver.query(
                uri, projection, selection, selectionArgs,
                "${Telephony.Sms.DATE} ASC, ${Telephony.Sms._ID} ASC " +
                    "LIMIT $safeLimit OFFSET $safeOffset",
            )
        } catch (_: SecurityException) {
            return emptyList()
        } catch (_: Exception) {
            pagedByProvider = false
            try {
                context.contentResolver.query(
                    uri, projection, selection, selectionArgs,
                    "${Telephony.Sms.DATE} ASC, ${Telephony.Sms._ID} ASC",
                )
            } catch (_: Exception) {
                return emptyList()
            }
        } ?: return emptyList()
        val result = mutableListOf<Map<String, Any>>()
        cursor.use {
            val addressAt = it.getColumnIndex(Telephony.Sms.ADDRESS)
            val bodyAt = it.getColumnIndex(Telephony.Sms.BODY)
            val dateAt = it.getColumnIndex(Telephony.Sms.DATE)
            if (!pagedByProvider && safeOffset > 0) {
                if (!it.moveToPosition(safeOffset - 1)) return result
            }
            while (it.moveToNext() && result.size < safeLimit) {
                val sender = if (addressAt >= 0) it.getString(addressAt) else null
                val body = if (bodyAt >= 0) it.getString(bodyAt) else null
                if (sender.isNullOrEmpty() || body.isNullOrEmpty()) continue
                result.add(
                    mapOf(
                        "sender" to sender.take(64),
                        "body" to body.take(10000),
                        "receivedAt" to if (dateAt >= 0) it.getLong(dateAt) else 0L,
                    ),
                )
            }
        }
        return result
    }

    /** Count of inbox messages at/after [sinceMs] (R-083 progress). */
    fun countInbox(context: Context, sinceMs: Long): Int? {
        val cursor = try {
            context.contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                arrayOf(Telephony.Sms._ID),
                "${Telephony.Sms.DATE} >= ?",
                arrayOf(sinceMs.toString()),
                null,
            )
        } catch (_: Exception) {
            return null
        } ?: return null
        return cursor.use { it.count }
    }
}

class SmsReceiver : BroadcastReceiver() {
    // R-086: passive listener ONLY. Never abort the broadcast, never
    // result manipulation, no manifest priority, no default-SMS role: the
    // system messaging app must always receive every SMS. All work
    // runs off the broadcast thread via goAsync so a slow Keystore
    // or file write can never stall the ordered SMS broadcast.
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val pending = goAsync()
        val appContext = context.applicationContext
        Thread {
            try {
                handle(appContext, intent)
            } catch (_: Exception) {
                // Never crash or interfere with SMS delivery;
                // the catch-up inbox scan covers any gap.
            } finally {
                pending.finish()
            }
        }.start()
    }

    private fun handle(context: Context, intent: Intent) {
        val prefs = SmsInboxStore.prefs(context)
        if (!prefs.getBoolean(SmsInboxStore.PREF_TRACKING, false)) return

        // Assemble multipart segments per sender, in arrival order.
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
            ?: return
        val bySender = LinkedHashMap<String, StringBuilder>()
        val stamps = HashMap<String, Long>()
        for (message in messages.take(100)) {
            val sender = message.originatingAddress?.take(64) ?: continue
            val part = message.messageBody ?: continue
            val builder = bySender.getOrPut(sender) { StringBuilder() }
            if (builder.length < 10000) builder.append(part.take(10000))
            stamps.putIfAbsent(sender, message.timestampMillis)
        }
        val approvedSenders =
            prefs.getStringSet(SmsInboxStore.PREF_NOTIFY_SENDERS, emptySet())
                ?: emptySet()
        for ((sender, body) in bySender) {
            if (body.isEmpty()) continue
            // Audit R-096 L-17: personal/non-bank SMS is not
            // stored at all; the catch-up scan is the backstop
            // for anything this conservative filter misses.
            if (!SmsInboxStore.shouldStore(sender, body.toString(), approvedSenders)) {
                continue
            }
            try {
                SmsInboxStore.store(
                    context, sender, body.toString(),
                    stamps[sender] ?: System.currentTimeMillis(),
                )
            } catch (_: Exception) {
                // Never crash the broadcast; catch-up scan covers gaps.
                continue
            }
            maybeNotify(context, prefs, sender)
        }
    }

    /** Silent, amount-free notification (R-028): parsing happens
     * after unlock, so no amount/balance can leak here. Respects
     * the silent-notification setting and quiet hours 23:00-07:00. */
    private fun maybeNotify(
        context: Context,
        prefs: SharedPreferences,
        sender: String,
    ) {
        if (!prefs.getBoolean(SmsInboxStore.PREF_SILENT, true)) return
        val notifySenders =
            prefs.getStringSet(SmsInboxStore.PREF_NOTIFY_SENDERS, emptySet())
                ?: emptySet()
        if (sender !in notifySenders) return
        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        if (hour >= 23 || hour < 7) return

        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE)
                as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID, "تراکنش‌ها", NotificationManager.IMPORTANCE_LOW,
            ).apply {
                setSound(null, null)
                enableVibration(false)
            }
            manager.createNotificationChannel(channel)
        }
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(context)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_locket)
            .setContentTitle("پیامک بانکی تازه")
            .setContentText("برای بررسی، لاکت را باز کنید")
            .setContentIntent(open)
            .setAutoCancel(true)
            // R-093: child of the persistent status group.
            .setGroup(PersistentNotification.GROUP_KEY)
            .build()
        try {
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted; inbox still recorded.
        }
    }

    companion object {
        private const val CHANNEL_ID = "locket_transactions"
        private const val NOTIFICATION_ID = 5201
    }
}
