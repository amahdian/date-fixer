package com.example.date_fixer

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.DataOutputStream
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

class MainActivity : FlutterActivity() {

    private val CHANNEL = "com.example.date_fixer/time_fixer"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)

        // Register a listener on our service to broadcast ticks back to the Flutter UI
        TimeFixerService.setListener {
            runOnUiThread {
                channel.invokeMethod("onServiceStateChanged", getServiceState())
            }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isRootAvailable" -> result.success(isRootAvailable())
                "hasWriteSecureSettings" -> result.success(hasWriteSecureSettings())
                "toggleAutoTime" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    result.success(toggleAutoTime(enabled))
                }
                "shiftTimeOneHourBack" -> result.success(shiftTimeOneHourBack())
                "startService" -> {
                    val durationMs = (call.argument<Int>("durationMs") ?: 300000).toLong()
                    val mode = call.argument<String>("mode") ?: "ADB"
                    startFixerService(durationMs, mode)
                    result.success(true)
                }
                "stopService" -> {
                    stopFixerService()
                    result.success(true)
                }
                "getServiceState" -> result.success(getServiceState())
                "openDateSettings" -> {
                    openDateSettings()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isRootAvailable(): Boolean {
        val paths = arrayOf(
            "/system/app/Superuser.apk",
            "/sbin/su",
            "/system/bin/su",
            "/system/xbin/su",
            "/data/local/xbin/su",
            "/data/local/bin/su",
            "/system/sd/xbin/su",
            "/system/bin/failsafe/su",
            "/data/local/su"
        )
        for (path in paths) {
            if (File(path).exists()) return true
        }
        return try {
            val process = Runtime.getRuntime().exec("su")
            val os = DataOutputStream(process.outputStream)
            os.writeBytes("exit\n")
            os.flush()
            process.waitFor() == 0
        } catch (e: Exception) {
            false
        }
    }

    private fun hasWriteSecureSettings(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            context.checkSelfPermission(android.Manifest.permission.WRITE_SECURE_SETTINGS) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun toggleAutoTime(enabled: Boolean): Boolean {
        return try {
            val value = if (enabled) 1 else 0
            Settings.Global.putInt(context.contentResolver, Settings.Global.AUTO_TIME, value)
            Settings.Global.putInt(context.contentResolver, Settings.Global.AUTO_TIME_ZONE, value)
            true
        } catch (e: SecurityException) {
            false
        }
    }

    private fun shiftTimeOneHourBack(): Boolean {
        return try {
            val targetTimeMillis = System.currentTimeMillis() - 3600 * 1000
            val sdf = SimpleDateFormat("MMddHHmmyyyy.ss", Locale.US)
            val formattedDate = sdf.format(Date(targetTimeMillis))

            val process = Runtime.getRuntime().exec("su")
            val os = DataOutputStream(process.outputStream)
            os.writeBytes("settings put global auto_time 0\n")
            os.writeBytes("settings put global auto_time_zone 0\n")
            os.writeBytes("toybox date $formattedDate\n")
            os.writeBytes("date $formattedDate\n")
            os.writeBytes("am broadcast -a android.intent.action.TIME_SET\n")
            os.writeBytes("exit\n")
            os.flush()
            process.waitFor()
            true
        } catch (e: Exception) {
            e.printStackTrace()
            false
        }
    }

    private fun startFixerService(durationMs: Long, mode: String) {
        val intent = Intent(context, TimeFixerService::class.java).apply {
            action = TimeFixerService.ACTION_START
            putExtra(TimeFixerService.EXTRA_DURATION_MS, durationMs)
            putExtra(TimeFixerService.EXTRA_MODE, mode)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(intent)
        } else {
            context.startService(intent)
        }
    }

    private fun stopFixerService() {
        val intent = Intent(context, TimeFixerService::class.java).apply {
            action = TimeFixerService.ACTION_CANCEL
        }
        context.startService(intent)
    }

    private fun getServiceState(): Map<String, Any> {
        return mapOf(
            "isRunning" to TimeFixerService.isRunning,
            "secondsRemaining" to TimeFixerService.secondsRemaining,
            "mode" to TimeFixerService.currentMode
        )
    }

    private fun openDateSettings() {
        try {
            val intent = Intent(Settings.ACTION_DATE_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    override fun onDestroy() {
        TimeFixerService.setListener(null)
        super.onDestroy()
    }
}
