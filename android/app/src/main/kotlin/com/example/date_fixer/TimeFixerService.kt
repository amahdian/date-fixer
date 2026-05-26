package com.example.date_fixer

import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.CountDownTimer
import android.os.IBinder
import android.provider.Settings
import androidx.core.app.NotificationCompat
import java.io.DataOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class TimeFixerService : Service() {

    companion object {
        const val CHANNEL_ID = "TimeFixerServiceChannel"
        const val NOTIFICATION_ID = 101
        
        const val ACTION_START = "ACTION_START"
        const val ACTION_REVERT = "ACTION_REVERT"
        const val ACTION_CANCEL = "ACTION_CANCEL"
        
        const val EXTRA_DURATION_MS = "EXTRA_DURATION_MS"
        const val EXTRA_MODE = "EXTRA_MODE" // "ROOT" or "ADB"
        
        var isRunning = false
            private set
            
        var secondsRemaining = 0L
            private set
            
        var currentMode = "ADB"
            private set

        private var updateListener: (() -> Unit)? = null

        fun setListener(listener: (() -> Unit)?) {
            updateListener = listener
        }
    }

    private var countDownTimer: CountDownTimer? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        
        if (action == ACTION_START) {
            val durationMs = intent.getLongExtra(EXTRA_DURATION_MS, 300_000L) // default 5 min
            currentMode = intent.getStringExtra(EXTRA_MODE) ?: "ADB"
            
            startForegroundServiceCompat(durationMs)
        } else if (action == ACTION_REVERT || action == ACTION_CANCEL) {
            revertAndStop()
        }
        
        return START_NOT_STICKY
    }

    private fun startForegroundServiceCompat(durationMs: Long) {
        isRunning = true
        secondsRemaining = durationMs / 1000

        // 1. Enable Auto Time immediately
        setAutoTime(true)

        // 2. Build the notification
        val notification = buildNotification(secondsRemaining)
        
        // 3. Start foreground based on Android Version
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID, 
                notification, 
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        // 4. Start the Countdown Timer
        countDownTimer?.cancel()
        countDownTimer = object : CountDownTimer(durationMs, 1000) {
            override fun onTick(millisUntilFinished: Long) {
                secondsRemaining = millisUntilFinished / 1000
                updateNotification(secondsRemaining)
                updateListener?.invoke()
            }

            override fun onFinish() {
                secondsRemaining = 0
                revertAndStop()
            }
        }.start()
        
        updateListener?.invoke()
    }

    private fun revertAndStop() {
        countDownTimer?.cancel()
        isRunning = false
        secondsRemaining = 0

        // 1. Disable Auto Time
        setAutoTime(false)

        // 2. If Root mode, automatically shift 1 hour back
        if (currentMode == "ROOT") {
            shiftTimeOneHourBackWithRoot()
        } else {
            // ADB Mode: Trigger system settings open or post final notification
            openDateSettingsIfPossible()
        }

        updateListener?.invoke()
        stopForeground(true)
        stopSelf()
    }

    private fun setAutoTime(enabled: Boolean) {
        try {
            val value = if (enabled) 1 else 0
            Settings.Global.putInt(contentResolver, Settings.Global.AUTO_TIME, value)
            Settings.Global.putInt(contentResolver, Settings.Global.AUTO_TIME_ZONE, value)
        } catch (e: SecurityException) {
            // Permission WRITE_SECURE_SETTINGS not granted. If in root mode, try to do it via root.
            if (currentMode == "ROOT") {
                val value = if (enabled) 1 else 0
                executeRootCommands(listOf(
                    "settings put global auto_time $value",
                    "settings put global auto_time_zone $value"
                ))
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun shiftTimeOneHourBackWithRoot(): Boolean {
        return try {
            val targetTimeMillis = System.currentTimeMillis() - 3600 * 1000
            val sdf = SimpleDateFormat("MMddHHmmyyyy.ss", Locale.US)
            val formattedDate = sdf.format(Date(targetTimeMillis))

            executeRootCommands(listOf(
                "settings put global auto_time 0",
                "settings put global auto_time_zone 0",
                "toybox date $formattedDate",
                "date $formattedDate",
                "am broadcast -a android.intent.action.TIME_SET"
            ))
            true
        } catch (e: Exception) {
            e.printStackTrace()
            false
        }
    }

    private fun executeRootCommands(commands: List<String>) {
        try {
            val process = Runtime.getRuntime().exec("su")
            val os = DataOutputStream(process.outputStream)
            for (cmd in commands) {
                os.writeBytes(cmd + "\n")
            }
            os.writeBytes("exit\n")
            os.flush()
            process.waitFor()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun openDateSettingsIfPossible() {
        try {
            // Since we're in a service, we must add FLAG_ACTIVITY_NEW_TASK
            val intent = Intent(Settings.ACTION_DATE_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val serviceChannel = NotificationChannel(
                CHANNEL_ID,
                "Time Fixer Service",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Shows progress of network time synchronization"
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(serviceChannel)
        }
    }

    private fun buildNotification(seconds: Long): Notification {
        // Intent to open the main UI when clicking the notification
        val mainActivityIntent = packageManager.getLaunchIntentForPackage(packageName)
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            0,
            mainActivityIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        // "Revert Now" or "Revert & Fix" action button
        val revertIntent = Intent(this, TimeFixerService::class.java).apply {
            action = ACTION_REVERT
        }
        val revertPendingIntent = PendingIntent.getService(
            this,
            1,
            revertIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val minutes = seconds / 60
        val secs = seconds % 60
        val timeStr = String.format("%02d:%02d", minutes, secs)

        val title = "Security Clock Synced"
        val text = if (currentMode == "ROOT") {
            "Auto Time is active. Reverting in $timeStr."
        } else {
            "Auto Time active. Reverting to manual settings in $timeStr."
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_menu_my_calendar)
            .setContentIntent(contentPendingIntent)
            .setOngoing(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setProgress(300, seconds.toInt(), false)

        if (currentMode == "ROOT") {
            builder.addAction(
                android.R.drawable.ic_menu_revert,
                "Revert & Set Time Now",
                revertPendingIntent
            )
        } else {
            // In ADB Mode, we can also give them a quick action to launch Settings directly!
            val settingsIntent = Intent(Settings.ACTION_DATE_SETTINGS)
            val settingsPendingIntent = PendingIntent.getActivity(
                this,
                2,
                settingsIntent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            builder.addAction(
                android.R.drawable.ic_menu_revert,
                "Revert Now",
                revertPendingIntent
            )
            builder.addAction(
                android.R.drawable.ic_menu_preferences,
                "Open Date Settings",
                settingsPendingIntent
            )
        }

        return builder.build()
    }

    private fun updateNotification(seconds: Long) {
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.notify(NOTIFICATION_ID, buildNotification(seconds))
    }

    override fun onDestroy() {
        countDownTimer?.cancel()
        isRunning = false
        super.onDestroy()
    }
}
