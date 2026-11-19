package com.coursefisher.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createDefaultNotificationChannel()
    }

    /**
     * Creates the channel named by `default_notification_channel_id` in the
     * manifest.
     *
     * Android 8+ drops any notification posted to a channel that does not
     * exist, and FCM only auto-creates its own `fcm_fallback_notification_channel`
     * when the manifest names no channel at all — so declaring the meta-data
     * without creating the channel is strictly worse than declaring neither.
     * The two have to ship together.
     *
     * IMPORTANCE_HIGH is deliberate: class reminders and live-class starts are
     * time-critical and have to surface as a heads-up banner. Importance is
     * fixed at creation — raising it later requires a new channel id, since
     * Android only ever lets the *user* lower it — so it is set correctly the
     * first time rather than migrated later.
     *
     * Creating an existing channel is a no-op, so running this on every launch
     * is safe and costs nothing.
     */
    private fun createDefaultNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            getString(R.string.default_notification_channel_name),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description =
                getString(R.string.default_notification_channel_description)
            enableVibration(true)
        }
        getSystemService(NotificationManager::class.java)
            ?.createNotificationChannel(channel)
    }

    private companion object {
        /**
         * Must match `com.google.firebase.messaging.default_notification_channel_id`
         * in AndroidManifest.xml exactly. A mismatch is silent: notifications
         * land on the SDK fallback channel at IMPORTANCE_DEFAULT and stop
         * appearing as banners, with nothing logged.
         */
        const val CHANNEL_ID = "course_fisher_default"
    }
}
