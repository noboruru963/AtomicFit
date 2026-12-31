package com.example.atomfit

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        const val CHANNEL = "com.example.atomfit/rest_auto_open"
        const val EXTRA_REST_END = "com.example.atomfit.REST_END"
        const val EXTRA_EXERCISE = "com.example.atomfit.REST_EXERCISE"
        private const val OVERLAY_REQUEST_CODE = 49021
    }

    private var channel: MethodChannel? = null
    private var pendingRestEnd = false
    private var overlayPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        val restEndLaunch = intent?.getBooleanExtra(EXTRA_REST_END, false) == true
        if (restEndLaunch) {
            pendingRestEnd = true
            applyRestEndWindowFlags()
        }
        super.onCreate(savedInstanceState)
        if (restEndLaunch) applyRestEndWindowFlags()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "consumeRestEndIntent" -> {
                    val value = pendingRestEnd
                    pendingRestEnd = false
                    result.success(value)
                }
                "hasOverlayPermission" -> result.success(hasOverlayPermission())
                "requestOverlayPermission" -> requestOverlayPermission(result)
                "autoOpenPermissionStatus" -> result.success(permissionStatus())
                "scheduleRestEnd" -> {
                    val whenMillis = call.argument<Number>("whenMillis")?.toLong()
                    val exercise = call.argument<String>("exercise") ?: ""
                    if (whenMillis == null) {
                        result.error("BAD_ARGS", "whenMillis is required", null)
                    } else {
                        scheduleRestEnd(whenMillis, exercise)
                        result.success(null)
                    }
                }
                "cancelRestEnd" -> {
                    cancelRestEnd()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(EXTRA_REST_END, false)) {
            pendingRestEnd = true
            applyRestEndWindowFlags()
            channel?.invokeMethod("restEnded", null)
        }
    }

    override fun onResume() {
        super.onResume()
        if (!isKeyguardLocked()) clearRestEndWindowFlags()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && !isKeyguardLocked()) clearRestEndWindowFlags()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == OVERLAY_REQUEST_CODE) {
            val result = overlayPermissionResult
            overlayPermissionResult = null
            result?.success(hasOverlayPermission())
        }
    }

    private fun hasOverlayPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }

    private fun requestOverlayPermission(result: MethodChannel.Result) {
        if (hasOverlayPermission()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            result.success(true)
            return
        }
        if (overlayPermissionResult != null) {
            result.error("IN_PROGRESS", "Overlay permission request already active", null)
            return
        }
        overlayPermissionResult = result
        try {
            startActivityForResult(
                Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName"),
                ),
                OVERLAY_REQUEST_CODE,
            )
        } catch (error: Exception) {
            overlayPermissionResult = null
            result.success(hasOverlayPermission())
        }
    }

    private fun permissionStatus(): Map<String, Boolean> {
        val notificationManager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val notifications = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            notificationManager.areNotificationsEnabled()
        } else {
            true
        }
        val fullScreen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            notificationManager.canUseFullScreenIntent()
        } else {
            true
        }
        val exactAlarm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }
        return mapOf(
            "notifications" to notifications,
            "fullScreenIntent" to fullScreen,
            "exactAlarm" to exactAlarm,
            "overlay" to hasOverlayPermission(),
        )
    }

    private fun scheduleRestEnd(whenMillis: Long, exercise: String) {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(this, RestEndReceiver::class.java).apply {
            action = RestEndReceiver.ACTION_REST_END
            putExtra(EXTRA_EXERCISE, exercise)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or immutableFlag()
        val pendingIntent =
            PendingIntent.getBroadcast(this, RestEndReceiver.REQUEST_CODE, intent, flags)
        val triggerAt = maxOf(whenMillis, System.currentTimeMillis() + 100L)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                !alarmManager.canScheduleExactAlarms()
            ) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAt,
                    pendingIntent,
                )
            } else {
                alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
            }
        } catch (error: SecurityException) {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pendingIntent)
        }
    }

    private fun cancelRestEnd() {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(this, RestEndReceiver::class.java).apply {
            action = RestEndReceiver.ACTION_REST_END
        }
        val flags = PendingIntent.FLAG_NO_CREATE or immutableFlag()
        val pendingIntent =
            PendingIntent.getBroadcast(this, RestEndReceiver.REQUEST_CODE, intent, flags)
        if (pendingIntent != null) {
            alarmManager.cancel(pendingIntent)
            pendingIntent.cancel()
        }
    }

    private fun immutableFlag(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE
        } else {
            0
        }
    }

    private fun applyRestEndWindowFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun clearRestEndWindowFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        } else {
            @Suppress("DEPRECATION")
            window.clearFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun isKeyguardLocked(): Boolean {
        val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        return keyguardManager.isKeyguardLocked
    }
}
