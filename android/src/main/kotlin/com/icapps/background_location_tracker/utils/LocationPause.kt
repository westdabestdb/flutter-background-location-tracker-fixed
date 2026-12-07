package com.icapps.background_location_tracker.utils

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import androidx.core.content.ContextCompat
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.ActivityTransitionRequest
import com.google.android.gms.location.ActivityTransitionResult
import com.google.android.gms.location.DetectedActivity
import com.icapps.background_location_tracker.service.LocationUpdatesService

/**
 * Location pause: location requests stop while the foreground service keeps running.
 *
 * While paused, an inexact alarm that may fire in Doze wakes the service every heartbeat
 * interval (the app sends a location-free "still running" signal), and the activity
 * recognition transition API wakes it when the phone is in a vehicle, on a bicycle or
 * running again, which resumes. Both reach the service as intents.
 *
 * Activity recognition needs ACTIVITY_RECOGNITION (Android 10+), which the app declares and
 * asks for; this library does not declare it. Without it only the notification action and
 * the app resume.
 */
internal object LocationPause {
    private const val TAG = "LocationPause"
    private const val PACKAGE_NAME = "com.icapps.background_location_tracker"

    const val ACTION_PAUSE = "$PACKAGE_NAME.action.PAUSE"
    const val ACTION_RESUME = "$PACKAGE_NAME.action.RESUME"
    const val ACTION_HEARTBEAT = "$PACKAGE_NAME.action.HEARTBEAT"
    const val ACTION_MOTION = "$PACKAGE_NAME.action.MOTION"
    const val ACTION_STOP = "$PACKAGE_NAME.action.STOP"
    const val EXTRA_REASON = "$PACKAGE_NAME.extra.RESUME_REASON"

    /** The app resumed (not reported back to it) */
    const val REASON_APP = "app"

    /** The notification's continue action */
    const val REASON_NOTIFICATION_ACTION = "notification_action"

    /** Activity recognition saw the phone moving again */
    const val REASON_MOTION = "motion"

    private const val REQUEST_RESUME = 87_984_001
    private const val REQUEST_HEARTBEAT = 87_984_002
    private const val REQUEST_MOTION = 87_984_003

    /** What makes the phone count as moving again */
    private val RESUMING_ACTIVITIES = listOf(
        DetectedActivity.IN_VEHICLE,
        DetectedActivity.ON_BICYCLE,
        DetectedActivity.RUNNING,
    )

    fun serviceIntent(ctx: Context, action: String): Intent =
        Intent(ctx, LocationUpdatesService::class.java).setAction(action)

    /** The notification's "Continue drive" action */
    fun continueActionIntent(ctx: Context): PendingIntent {
        val intent = serviceIntent(ctx, ACTION_RESUME).putExtra(EXTRA_REASON, REASON_NOTIFICATION_ACTION)
        return PendingIntent.getService(ctx, REQUEST_RESUME, intent, immutableFlags())
    }

    /** Wake the service for the next heartbeat; replaces one already set */
    fun scheduleHeartbeat(ctx: Context) {
        val alarmManager = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val at = SystemClock.elapsedRealtime() + SharedPrefsUtil.pauseHeartbeatInterval(ctx)
        val intent = heartbeatIntent(ctx)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarmManager.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
        } else {
            alarmManager.set(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, intent)
        }
        Logger.debug(TAG, "Heartbeat scheduled in ${SharedPrefsUtil.pauseHeartbeatInterval(ctx)} ms")
    }

    fun cancelHeartbeat(ctx: Context) {
        val alarmManager = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        alarmManager.cancel(heartbeatIntent(ctx))
    }

    /** Listen for the phone moving again; nothing without the permission */
    fun startMotionUpdates(ctx: Context) {
        if (!hasActivityRecognitionPermission(ctx)) {
            Logger.debug(TAG, "No activity recognition permission: only the notification and the app resume")
            return
        }
        val transitions = RESUMING_ACTIVITIES.map {
            ActivityTransition.Builder()
                .setActivityType(it)
                .setActivityTransition(ActivityTransition.ACTIVITY_TRANSITION_ENTER)
                .build()
        }
        try {
            ActivityRecognition.getClient(ctx)
                .requestActivityTransitionUpdates(ActivityTransitionRequest(transitions), motionIntent(ctx))
                .addOnFailureListener { Logger.error(TAG, "Activity transitions not available: ${it.message}") }
        } catch (e: SecurityException) {
            Logger.error(TAG, "Activity transitions refused: ${e.message}")
        }
    }

    fun stopMotionUpdates(ctx: Context) {
        if (!hasActivityRecognitionPermission(ctx)) return
        try {
            ActivityRecognition.getClient(ctx).removeActivityTransitionUpdates(motionIntent(ctx))
        } catch (e: SecurityException) {
            Logger.error(TAG, "Activity transitions not removed: ${e.message}")
        }
    }

    /** The intent carries an activity transition that means moving again */
    fun isMovingAgain(intent: Intent): Boolean {
        if (!ActivityTransitionResult.hasResult(intent)) return false
        val result = ActivityTransitionResult.extractResult(intent) ?: return false
        return result.transitionEvents.any {
            it.transitionType == ActivityTransition.ACTIVITY_TRANSITION_ENTER &&
                it.activityType in RESUMING_ACTIVITIES
        }
    }

    /** End the pause and everything it set up (resume, stop tracking) */
    fun clear(ctx: Context) {
        SharedPrefsUtil.savePaused(ctx, false)
        cancelHeartbeat(ctx)
        stopMotionUpdates(ctx)
    }

    private fun hasActivityRecognitionPermission(ctx: Context): Boolean {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            Manifest.permission.ACTIVITY_RECOGNITION
        } else {
            "com.google.android.gms.permission.ACTIVITY_RECOGNITION"
        }
        return ContextCompat.checkSelfPermission(ctx, permission) == PackageManager.PERMISSION_GRANTED
    }

    private fun heartbeatIntent(ctx: Context): PendingIntent =
        PendingIntent.getService(ctx, REQUEST_HEARTBEAT, serviceIntent(ctx, ACTION_HEARTBEAT), immutableFlags())

    /** Activity recognition fills in the result: the intent must be mutable (Android 12+) */
    private fun motionIntent(ctx: Context): PendingIntent {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getService(ctx, REQUEST_MOTION, serviceIntent(ctx, ACTION_MOTION), flags)
    }

    private fun immutableFlags(): Int = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    } else {
        PendingIntent.FLAG_UPDATE_CURRENT
    }
}
