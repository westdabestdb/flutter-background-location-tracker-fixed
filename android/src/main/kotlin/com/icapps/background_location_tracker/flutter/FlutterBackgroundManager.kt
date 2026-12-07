package com.icapps.background_location_tracker.flutter

import android.content.Context
import android.location.Location
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.icapps.background_location_tracker.BackgroundLocationTrackerPlugin
import com.icapps.background_location_tracker.utils.Logger
import com.icapps.background_location_tracker.utils.SharedPrefsUtil
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.embedding.engine.loader.FlutterLoader
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.FlutterCallbackInformation

internal object FlutterBackgroundManager {
    private const val BACKGROUND_CHANNEL_NAME = "com.icapps.background_location_tracker/background_channel"

    private val flutterLoader = FlutterLoader()
    private var backgroundChannel: MethodChannel? = null
    private var isInitialized = false
    private var pendingLocation: Location? = null
    private var isSettingUp = false

    /** Location pause events sent before the Dart side was ready, in order */
    private val pendingEvents = mutableListOf<Pair<String, Map<String, Any>>>()

    private fun getInitializedFlutterEngine(ctx: Context): FlutterEngine {
        Logger.debug("BackgroundManager", "Getting Flutter engine")
        return BackgroundLocationTrackerPlugin.getFlutterEngine(ctx)
    }

    fun sendLocation(ctx: Context, location: Location) {
        Logger.debug("BackgroundManager", "Location: ${location.latitude}: ${location.longitude}")
        
        if (isInitialized) {
            // Engine is already initialized, send location immediately
            sendLocationToChannel(ctx, location)
        } else {
            // Store the location and initialize if needed
            pendingLocation = location
            setupBackgroundChannelIfNeeded(ctx)
        }
    }

    private fun setupBackgroundChannelIfNeeded(ctx: Context) {
        if (backgroundChannel != null || isSettingUp) {
            Logger.debug("BackgroundManager", "Setup already in progress or completed")
            return // Already setup or in progress
        }

        isSettingUp = true
        Logger.debug("BackgroundManager", "Setting up background channel and dart executor")
        val engine = getInitializedFlutterEngine(ctx)
        
        // Check if the DartExecutor is already running to prevent the error
        if (engine.dartExecutor.isExecutingDart) {
            Logger.debug("BackgroundManager", "DartExecutor is already running, reusing existing executor")
            backgroundChannel = MethodChannel(engine.dartExecutor, BACKGROUND_CHANNEL_NAME)
            backgroundChannel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialized" -> {
                        Logger.debug("BackgroundManager", "Dart background isolate already initialized")
                        isInitialized = true
                        isSettingUp = false
                        result.success(true)
                        
                        // Send any pending location
                        pendingLocation?.let { location ->
                            Logger.debug("BackgroundManager", "Sending pending location after reuse")
                            sendLocationToChannel(ctx, location)
                            pendingLocation = null
                        }
                        flushPendingEvents()
                    }
                    else -> {
                        result.notImplemented()
                    }
                }
            }
            
            // Mark as initialized since the executor is already running
            isInitialized = true
            isSettingUp = false
            
            // Send any pending location immediately if we have one
            pendingLocation?.let { location ->
                Logger.debug("BackgroundManager", "Sending pending location immediately (executor already running)")
                sendLocationToChannel(ctx, location)
                pendingLocation = null
            }
            flushPendingEvents()
            
            return
        }
        
        backgroundChannel = MethodChannel(engine.dartExecutor, BACKGROUND_CHANNEL_NAME)
        backgroundChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "initialized" -> {
                    Logger.debug("BackgroundManager", "Dart background isolate initialized")
                    isInitialized = true
                    isSettingUp = false
                    result.success(true)
                    
                    // Send any pending location
                    pendingLocation?.let { location ->
                        Logger.debug("BackgroundManager", "Sending pending location after initialization")
                        sendLocationToChannel(ctx, location)
                        pendingLocation = null
                    }
                    flushPendingEvents()
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        if (!flutterLoader.initialized()) {
            Logger.debug("BackgroundManager", "Initializing FlutterLoader")
            flutterLoader.startInitialization(ctx)
        }
        
        flutterLoader.ensureInitializationCompleteAsync(ctx, null, Handler(Looper.getMainLooper())) {
            Logger.debug("BackgroundManager", "FlutterLoader initialization complete, executing Dart callback")
            val callbackHandle = SharedPrefsUtil.getCallbackHandle(ctx)
            val callbackInfo = FlutterCallbackInformation.lookupCallbackInformation(callbackHandle)
            val dartBundlePath = flutterLoader.findAppBundlePath()
            
            try {
                engine.dartExecutor.executeDartCallback(DartExecutor.DartCallback(ctx.assets, dartBundlePath, callbackInfo))
            } catch (e: Exception) {
                Logger.debug("BackgroundManager", "Error executing Dart callback: ${e.message}")
                isSettingUp = false
            }
        }
    }

    private fun sendLocationToChannel(ctx: Context, location: Location) {
        val channel = backgroundChannel ?: return
        Logger.debug("BackgroundManager", "Sending location to initialized channel")
        
        val data = mutableMapOf<String, Any>()
        data["lat"] = location.latitude
        data["lon"] = location.longitude
        data["alt"] = if (location.hasAltitude()) location.altitude else 0.0
        data["vertical_accuracy"] = -1.0
        data["horizontal_accuracy"] = if (location.hasAccuracy()) location.accuracy else -1.0
        data["course"] = if (location.hasBearing()) location.bearing else -1.0
        data["course_accuracy"] = -1.0
        data["speed"] = if (location.hasSpeed()) location.speed else -1.0
        data["speed_accuracy"] = -1.0
        data["logging_enabled"] = SharedPrefsUtil.isLoggingEnabled(ctx)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            data["vertical_accuracy"] = if (location.hasVerticalAccuracy()) location.verticalAccuracyMeters else -1.0
            data["course_accuracy"] = if (location.hasBearingAccuracy()) location.bearingAccuracyDegrees else -1.0
            data["speed_accuracy"] = if (location.hasSpeedAccuracy()) location.speedAccuracyMetersPerSecond else -1.0
        }

        // Log the data being sent for debugging
        Logger.debug("BackgroundManager", "Sending location update with data: $data")
        
        try {
            // Use a simpler approach that should be compatible with Flutter 3.33.0
            channel.invokeMethod("onLocationUpdate", data)
            Logger.debug("BackgroundManager", "Successfully sent location update")
        } catch (e: Exception) {
            Logger.debug("BackgroundManager", "Exception in invokeMethod: ${e.message}")
            Logger.debug("BackgroundManager", "Exception type: ${e.javaClass.simpleName}")
        }
    }
    
    /**
     * Send a location pause event to the Dart side: the heartbeat while paused ("onHeartbeat"),
     * or a resume the service did on its own ("onResumed" with the reason). Queued and sent
     * once the Dart side is ready when it is not yet.
     */
    fun sendEvent(ctx: Context, method: String, data: Map<String, Any> = emptyMap()) {
        val channel = backgroundChannel
        if (isInitialized && channel != null) {
            invokeEvent(channel, method, data)
            return
        }
        Logger.debug("BackgroundManager", "Dart side not ready, queueing $method")
        pendingEvents.add(method to data)
        setupBackgroundChannelIfNeeded(ctx)
    }

    private fun flushPendingEvents() {
        val channel = backgroundChannel ?: return
        val events = pendingEvents.toList()
        pendingEvents.clear()
        events.forEach { (method, data) -> invokeEvent(channel, method, data) }
    }

    private fun invokeEvent(channel: MethodChannel, method: String, data: Map<String, Any>) {
        try {
            channel.invokeMethod(method, data)
            Logger.debug("BackgroundManager", "Sent $method")
        } catch (e: Exception) {
            Logger.error("BackgroundManager", "Failed to send $method: ${e.message}")
        }
    }

    fun cleanup() {
        Logger.debug("BackgroundManager", "Cleaning up background resources")
        isInitialized = false
        isSettingUp = false
        backgroundChannel?.setMethodCallHandler(null)
        backgroundChannel = null
        pendingLocation = null
        pendingEvents.clear()
        
        // Instead of destroying the engine completely, just mark it as not initialized
        // This allows for reuse without the "DartExecutor already running" error
        Logger.debug("BackgroundManager", "Background channel cleaned up, ready for reuse")
    }
    
    fun forceCleanup() {
        Logger.debug("BackgroundManager", "Force cleaning up all background resources")
        cleanup()
        
        // Clean up the Flutter engine completely to prevent DartExecutor reuse issues
        BackgroundLocationTrackerPlugin.cleanupFlutterEngine()
    }
    
    fun ensureInitialized(ctx: Context) {
        Logger.debug("BackgroundManager", "Ensuring background manager is initialized")
        if (!isInitialized) {
            setupBackgroundChannelIfNeeded(ctx)
        }
    }
    
    /**
     * Send error to Flutter
     */
    fun sendError(ctx: Context, errorCode: String, errorMessage: String, userMessage: String? = null) {
        Logger.error("BackgroundManager", "Sending error to Flutter: $errorCode - $errorMessage")
        
        val data = mutableMapOf<String, Any>(
            "error_code" to errorCode,
            "error_message" to errorMessage,
            "timestamp" to System.currentTimeMillis()
        )
        
        userMessage?.let { data["user_message"] = it }
        
        try {
            backgroundChannel?.invokeMethod("onTrackingError", data)
            Logger.debug("BackgroundManager", "Error sent to Flutter successfully")
        } catch (e: Exception) {
            Logger.error("BackgroundManager", "Failed to send error to Flutter: ${e.message}")
        }
    }
    
    /**
     * Send error object to Flutter
     */
    fun sendTrackingError(ctx: Context, error: com.icapps.background_location_tracker.utils.TrackingError) {
        sendError(ctx, error.code, error.message, error.userMessage)
    }
}
