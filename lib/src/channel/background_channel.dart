import 'package:background_location_tracker/background_location_tracker.dart';
import 'package:background_location_tracker/src/model/location_resume_reason.dart';
import 'package:background_location_tracker/src/util/logger.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class BackgroundChannel {
  static const _BACKGROUND_CHANNEL_NAME =
      'com.icapps.background_location_tracker/background_channel';
  static const _backgroundChannel = MethodChannel(_BACKGROUND_CHANNEL_NAME);

  static void handleBackgroundUpdated(LocationUpdateCallback callback,
      {bool enableLogging = false,
      LocationPauseHeartbeatCallback? onHeartbeat,
      LocationResumedCallback? onResumed}) {
    WidgetsFlutterBinding.ensureInitialized();
    _backgroundChannel
      ..setMethodCallHandler((call) => handleMethodCall(
            call,
            callback,
            enableLogging: enableLogging,
            onHeartbeat: onHeartbeat,
            onResumed: onResumed,
          ))
      ..invokeMethod<void>(
        'initialized',
      );
  }

  /// What the native side calls on the background channel: a fix, and
  /// while location sharing is paused the heartbeat and a resume the
  /// tracker did on its own
  static Future<bool> handleMethodCall(
      MethodCall call, LocationUpdateCallback callback,
      {bool enableLogging = false,
      LocationPauseHeartbeatCallback? onHeartbeat,
      LocationResumedCallback? onResumed}) async {
    switch (call.method) {
      case 'onLocationUpdate':
        return handleLocationUpdate(call, callback,
            enableLogging: enableLogging);
      case 'onHeartbeat':
        await onHeartbeat?.call();
        return true;
      case 'onResumed':
        final arguments = call.arguments;
        await onResumed?.call(locationResumeReasonFromNative(
            arguments is Map ? arguments['reason'] : null));
        return true;
      default:
        return false;
    }
  }

  static Future<bool> handleLocationUpdate(
      MethodCall call, LocationUpdateCallback callback,
      {bool enableLogging = false}) async {
    BackgroundLocationTrackerLogger.log('🚨 BACKGROUND: Location update received from native side');
    BackgroundLocationTrackerLogger.log('🚨 BACKGROUND: Call arguments: ${call.arguments}');
    
    final data = call.arguments as Map<dynamic, dynamic>; // ignore: avoid_as
    final isLoggingEnabled =
        data['logging_enabled'] as bool; // ignore: avoid_as
    BackgroundLocationTrackerLogger.enableLogging = isLoggingEnabled;
    BackgroundLocationTrackerLogger.log('🚨 BACKGROUND: locationUpdate: ${call.arguments}');
    
    final lat = data['lat'] as double; // ignore: avoid_as
    final lon = data['lon'] as double; // ignore: avoid_as
    final alt = data['alt'] as double; // ignore: avoid_as
    final verticalAccuracy =
        data['vertical_accuracy'] as double; // ignore: avoid_as
    final horizontalAccuracy =
        data['horizontal_accuracy'] as double; // ignore: avoid_as
    final course = data['course'] as double; // ignore: avoid_as
    final courseAccuracy =
        data['course_accuracy'] as double; // ignore: avoid_as
    final speed = data['speed'] as double; // ignore: avoid_as
    final speedAccuracy = data['speed_accuracy'] as double; // ignore: avoid_as
    
    BackgroundLocationTrackerLogger.log('🚨 BACKGROUND: Calling user callback with location data');
    await callback(BackgroundLocationUpdateData(
        lat: lat,
        lon: lon,
        horizontalAccuracy: horizontalAccuracy,
        alt: alt,
        verticalAccuracy: verticalAccuracy,
        course: course,
        courseAccuracy: courseAccuracy,
        speed: speed,
        speedAccuracy: speedAccuracy));
    
    BackgroundLocationTrackerLogger.log('🚨 BACKGROUND: User callback completed successfully');
    return true;
  }
}
