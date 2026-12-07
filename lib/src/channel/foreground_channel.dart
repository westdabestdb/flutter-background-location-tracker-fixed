import 'dart:ui';

import 'package:background_location_tracker/src/model/config/android_config.dart';
import 'package:background_location_tracker/src/model/config/background_location_tracker_config.dart';
import 'package:background_location_tracker/src/model/config/ios_config.dart';
import 'package:flutter/services.dart';

class ForegroundChannel {
  static const _FOREGROUND_CHANNEL_NAME =
      'com.icapps.background_location_tracker/foreground_channel';

  static const MethodChannel _foregroundChannel =
      MethodChannel(_FOREGROUND_CHANNEL_NAME);


  static Future<void> initialize(Function callbackDispatcher,
      {required BackgroundLocationTrackerConfig config}) async {
    final callback = PluginUtilities.getCallbackHandle(callbackDispatcher);
    if (callback == null) {
      throw ArgumentError(
          'The callbackDispatcher needs to be either a static function or a top level function to be accessible as a Flutter entry point.');
    }
    final handle = callback.toRawHandle();


    await _foregroundChannel.invokeMethod<void>(
      'initialize',
      initializeArguments(handle, config),
    );
  }

  /// What initialize sends to the native side
  static Map<String, dynamic> initializeArguments(
          int callbackHandle, BackgroundLocationTrackerConfig config) =>
      {
        'callback_handle': callbackHandle,
        'logging_enabled': config.loggingEnabled,
        'android_update_interval_msec':
            config.androidConfig.trackingInterval.inMilliseconds,
        'android_config_channel_name': config.androidConfig.channelName,
        'android_config_notification_body':
            config.androidConfig.notificationBody,
        'android_config_notification_icon':
            config.androidConfig.notificationIcon,
        'android_config_enable_notification_location_updates':
            config.androidConfig.enableNotificationLocationUpdates,
        'android_config_cancel_tracking_action_text':
            config.androidConfig.cancelTrackingActionText,
        'android_config_enable_cancel_tracking_action':
            config.androidConfig.enableCancelTrackingAction,
        'android_distance_filter': config.androidConfig.distanceFilterMeters,
        'ios_activity_type': _activityTypeString(config.iOSConfig.activityType),
        'ios_distance_filter': config.iOSConfig.distanceFilterMeters,
        'ios_restart_after_kill': config.iOSConfig.restartAfterKill,
        'ios_tracking_interval_msec':
            config.iOSConfig.trackingInterval?.inMilliseconds,
        'paused_notification_title': config.pausedNotification?.title,
        'paused_notification_body': config.pausedNotification?.body,
        'paused_notification_continue_action':
            config.pausedNotification?.continueActionText,
      };

  static Future<bool> isTracking() async {
    final result = await _foregroundChannel.invokeMethod<bool>('isTracking');
    return result == true;
  }

  static Future<void> startTracking({AndroidConfig? config}) {
    return _foregroundChannel.invokeMethod(
      'startTracking',
      {
        'android_config_notification_body': config?.notificationBody,
        'android_config_notification_icon': config?.notificationIcon,
        'android_config_enable_notification_location_updates':
            config?.enableNotificationLocationUpdates,
        'android_config_cancel_tracking_action_text':
            config?.cancelTrackingActionText,
        'android_config_enable_cancel_tracking_action':
            config?.enableCancelTrackingAction,
      },
    );
  }

  static Future<void> stopTracking() =>
      _foregroundChannel.invokeMethod('stopTracking');

  /// Pause location sharing; true when the tracker is now paused
  static Future<bool> pause({required Duration heartbeatInterval}) async {
    final result = await _foregroundChannel.invokeMethod<bool>(
      'pause',
      {'heartbeat_interval_msec': heartbeatInterval.inMilliseconds},
    );
    return result == true;
  }

  /// Resume location sharing; true when the tracker was paused
  static Future<bool> resume() async {
    final result = await _foregroundChannel.invokeMethod<bool>('resume');
    return result == true;
  }

  /// Whether location sharing is paused
  static Future<bool> isPaused() async {
    final result = await _foregroundChannel.invokeMethod<bool>('isPaused');
    return result == true;
  }
}

String _activityTypeString(ActivityType activityType) {
  switch (activityType) {
    case ActivityType.OTHER:
      return 'OTHER';
    case ActivityType.AUTOMOTIVE:
      return 'AUTOMOTIVE';
    case ActivityType.FITNESS:
      return 'FITNESS';
    case ActivityType.NAVIGATION:
      return 'NAVIGATION';
    case ActivityType.AIRBORNE:
      return 'AIRBORNE';
  }
}
