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
 * While paused, an alarm wakes the service every heartbeat interval (the app sends a
 * location-free "still running" signal), and the activity recognition transition API wakes
 * it when the phone is in a vehicle again, which resumes. Both reach the service as intents.
 * Only a vehicle resumes: a driver's run or ride during a stop must not share the location.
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
    private const val REQUEST_HEARTBEAT_IDLE = 87_984_004

    /** How much earlier than the interval the heartbeat window opens */
    private const val HEARTBEAT_WINDOW = 2 * 60 * 1000L

    /** What makes the phone count as moving again: in a vehicle, nothing else */
    private val RESUMING_ACTIVITIES = listOf(DetectedActivity.IN_VEHICLE)

    /** An activity transition that means the car moves again */
    fun resumesOn(activityType: Int, transitionType: Int): Boolean =
        transitionType == ActivityTransition.ACTIVITY_TRANSITION_ENTER && activityType in RESUMING_ACTIVITIES

    /**
     * When the next heartbeat may fire, from now: (window start, window length). The window
     * closes at the interval, so the server always hears within it. Android 12+ widens a short
     * window to 10 minutes; that still stays inside the server's 25 minutes.
     */
    fun heartbeatWindow(intervalMs: Long): Pair<Long, Long> {
        val length = minOf(HEARTBEAT_WINDOW, intervalMs / 2)
        return (intervalMs - length) to length
    }

    fun serviceIntent(ctx: Context, action: String): Intent =
        Intent(ctx, LocationUpdatesService::class.java).setAction(action)

    /** The notification's "Continue drive" action */
    fun continueActionIntent(ctx: Context): PendingIntent {
        val intent = serviceIntent(ctx, ACTION_RESUME).putExtra(EXTRA_REASON, REASON_NOTIFICATION_ACTION)
        return PendingIntent.getService(ctx, REQUEST_RESUME, intent, immutableFlags())
    }

    /**
     * Wake the service for the next heartbeat; replaces the ones already set. A window alarm
     * fires between 8 and 10 minutes (heartbeatWindow) while the phone is awake. Window alarms
     * wait out Doze, which a parked phone soon enters, so an allow-while-idle alarm at the
     * interval backs it up; the first to fire sends the heartbeat and sets both again.
     */
    fun scheduleHeartbeat(ctx: Context) {
        val alarmManager = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val interval = SharedPrefsUtil.pauseHeartbeatInterval(ctx)
        val now = SystemClock.elapsedRealtime()
        val (windowStart, windowLength) = heartbeatWindow(interval)

        alarmManager.setWindow(
            AlarmManager.ELAPSED_REALTIME_WAKEUP, now + windowStart, windowLength, heartbeatIntent(ctx, REQUEST_HEARTBEAT)
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP, now + interval, heartbeatIntent(ctx, REQUEST_HEARTBEAT_IDLE)
            )
        }
        Logger.debug(TAG, "Heartbeat scheduled in ${windowStart}-${windowStart + windowLength} ms")
    }

    fun cancelHeartbeat(ctx: Context) {
        val alarmManager = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        alarmManager.cancel(heartbeatIntent(ctx, REQUEST_HEARTBEAT))
        alarmManager.cancel(heartbeatIntent(ctx, REQUEST_HEARTBEAT_IDLE))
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
        return result.transitionEvents.any { resumesOn(it.activityType, it.transitionType) }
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

    private fun heartbeatIntent(ctx: Context, requestCode: Int): PendingIntent =
        PendingIntent.getService(ctx, requestCode, serviceIntent(ctx, ACTION_HEARTBEAT), immutableFlags())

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
