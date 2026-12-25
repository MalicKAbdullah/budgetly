package dev.abdullah.budgetly

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Reads notifications on-device and queues any that look like a bank/wallet
 * transaction (e.g. Meezan SMS from 8079 shown by the messaging app). Nothing
 * is uploaded — the raw text waits encrypted on the phone until Budgetly opens.
 * The user must grant "notification access" in system settings for this to run.
 */
class CaptureListener : NotificationListenerService() {
    companion object {
        private const val channelId = "budgetly_capture"

        private val amountRe =
            Regex("(?i)(?:PKR|Rs\\.?)\\s*([0-9][0-9,]*(?:\\.[0-9]{1,2})?)")

        fun looksLikeTxn(body: String): Boolean {
            val l = body.lowercase()
            val hasAmount = l.contains("pkr") || l.contains("rs ")
            val hasVerb = l.contains("sent to") ||
                l.contains("received from") ||
                l.contains("debited") ||
                l.contains("credited")
            return hasAmount && hasVerb
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        val body = if (text.isNotBlank()) text else title
        if (body.isBlank() || !looksLikeTxn(body)) return
        CaptureQueue.of(this).add(body)
        postNudge(body)
    }

    private fun postNudge(body: String) {
        val nm = getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannel(
            NotificationChannel(
                channelId,
                "Captured transactions",
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
        val amount = amountRe.find(body)?.groupValues?.getOrNull(1)
        val title =
            if (amount != null) "Transaction detected · PKR $amount" else "Transaction detected"
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val pi = PendingIntent.getActivity(
            this,
            0,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val n = Notification.Builder(this, channelId)
            .setContentTitle(title)
            .setContentText("Tap to review and add it in Budgetly.")
            .setSmallIcon(android.R.drawable.ic_menu_save)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm.notify(body.hashCode(), n)
    }
}
