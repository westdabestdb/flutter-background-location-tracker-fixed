import 'dart:async';

import 'package:background_location_tracker/background_location_tracker.dart';
import 'package:background_location_tracker/src/channel/background_channel.dart';
import 'package:background_location_tracker/src/channel/foreground_channel.dart';
import 'package:background_location_tracker/src/util/logger.dart';

typedef LocationUpdateCallback = Future<void> Function(
    BackgroundLocationUpdateData data);

/// Called on the background isolate every heartbeat interval while location
/// sharing is paused
typedef LocationPauseHeartbeatCallback = Future<void> Function();

/// Called on the background isolate when the tracker resumed location
/// sharing on its own (see [LocationResumeReason])
typedef LocationResumedCallback = Future<void> Function(
    LocationResumeReason reason);

class BackgroundLocationTrackerManager {
  static Future<void> initialize(Function callback,
      {BackgroundLocationTrackerConfig? config}) {
    final pluginConfig = config ??= const BackgroundLocationTrackerConfig();
    BackgroundLocationTrackerLogger.enableLogging = pluginConfig.loggingEnabled;
    return ForegroundChannel.initialize(callback, config: pluginConfig);
  }

  static Future<bool> isTracking() async => ForegroundChannel.isTracking();

  static Future<void> startTracking({AndroidConfig? config}) async =>
      ForegroundChannel.startTracking(config: config);

  /// Stops tracking, and ends a pause with it
  static Future<void> stopTracking() async => ForegroundChannel.stopTracking();

  /// Pause location sharing while tracking keeps running: no fix reaches the
  /// app until [resume], and every [heartbeatInterval] the background
  /// isolate's `onHeartbeat` runs instead, so the app can say it is still
  /// running without sending a location.
  ///
  /// Android: location requests stop and the foreground service stays; its
  /// notification shows [PausedNotificationConfig] with the continue action.
  /// Activity recognition (in a vehicle, on a bicycle, running) resumes,
  /// when the app holds ACTIVITY_RECOGNITION: the app declares and asks for
  /// it, this plugin does not.
  ///
  /// iOS: a coarse location session (3 km, largest distance filter) keeps
  /// the app running and its fixes are dropped on the phone. A local
  /// notification carries the continue action, and CoreMotion (automotive)
  /// resumes when the app has Motion permission (NSMotionUsageDescription in
  /// the app's Info.plist).
  ///
  /// A resume on motion or from the notification calls the background
  /// isolate's `onResumed`. Returns false when nothing is tracking.
  static Future<bool> pause(
          {Duration heartbeatInterval = const Duration(minutes: 10)}) async =>
      ForegroundChannel.pause(heartbeatInterval: heartbeatInterval);

  /// Resume location sharing after [pause]. `onResumed` is not called for
  /// it. Returns false when it was not paused.
  static Future<bool> resume() async => ForegroundChannel.resume();

  /// Whether location sharing is paused
  static Future<bool> isPaused() async => ForegroundChannel.isPaused();

  static void handleBackgroundUpdated(LocationUpdateCallback callback,
          {LocationPauseHeartbeatCallback? onHeartbeat,
          LocationResumedCallback? onResumed}) =>
      BackgroundChannel.handleBackgroundUpdated(callback,
          onHeartbeat: onHeartbeat, onResumed: onResumed);
}
