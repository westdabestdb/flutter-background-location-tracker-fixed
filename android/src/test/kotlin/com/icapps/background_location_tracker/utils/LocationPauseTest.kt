package com.icapps.background_location_tracker.utils

import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.DetectedActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LocationPauseTest {

    private val enter = ActivityTransition.ACTIVITY_TRANSITION_ENTER
    private val exit = ActivityTransition.ACTIVITY_TRANSITION_EXIT

    @Test
    fun `only getting into a vehicle resumes`() {
        assertTrue(LocationPause.resumesOn(DetectedActivity.IN_VEHICLE, enter))
    }

    @Test
    fun `a run or a ride during a stop never resumes`() {
        assertFalse(LocationPause.resumesOn(DetectedActivity.RUNNING, enter))
        assertFalse(LocationPause.resumesOn(DetectedActivity.ON_BICYCLE, enter))
        assertFalse(LocationPause.resumesOn(DetectedActivity.WALKING, enter))
        assertFalse(LocationPause.resumesOn(DetectedActivity.ON_FOOT, enter))
        assertFalse(LocationPause.resumesOn(DetectedActivity.STILL, enter))
    }

    @Test
    fun `leaving a vehicle does not resume`() {
        assertFalse(LocationPause.resumesOn(DetectedActivity.IN_VEHICLE, exit))
    }

    @Test
    fun `the heartbeat window closes at the interval, 2 minutes long`() {
        val tenMinutes = 10 * 60 * 1000L
        assertEquals(8 * 60 * 1000L to 2 * 60 * 1000L, LocationPause.heartbeatWindow(tenMinutes))
    }

    @Test
    fun `a short interval keeps its window inside the interval`() {
        val (start, length) = LocationPause.heartbeatWindow(60 * 1000L)
        assertEquals(30 * 1000L, start)
        assertEquals(30 * 1000L, length)
        assertEquals(60 * 1000L, start + length)
    }
}
