package com.example.atomfit

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/// Fires when the rest timer ends while AtomicFit is in the background and
/// brings the app to the foreground like an alarm. Requires the Display over
/// other apps permission on Android 10+; the notification fallback handles
/// installations where that permission was not granted.
class RestEndReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_REST_END = "com.example.atomfit.action.REST_END"
        const val REQUEST_CODE = 49020
        private const val TAG = "RestEndReceiver"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_REST_END) return
        val launch = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(MainActivity.EXTRA_REST_END, true)
            putExtra(
                MainActivity.EXTRA_EXERCISE,
                intent.getStringExtra(MainActivity.EXTRA_EXERCISE) ?: "",
            )
        }
        try {
            context.startActivity(launch)
        } catch (error: Exception) {
            Log.w(TAG, "Could not bring AtomicFit to the front", error)
        }
    }
}
