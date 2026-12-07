import 'package:background_location_tracker/src/model/config/android_config.dart';
import 'package:background_location_tracker/src/model/config/ios_config.dart';
import 'package:background_location_tracker/src/model/config/paused_notification_config.dart';

/// BackgroundLocationTrackerConfig will be used to setup the plugin
///
/// Default Values:
/// - loggingEnabled: false
/// - androidConfig: AndroidConfig()
/// - pausedNotification: null (keep the texts saved last, else the defaults)
class BackgroundLocationTrackerConfig {
  /// loggingEnabled will be used for dart & native logs.
  final bool loggingEnabled;

  /// androidConfig will only be used by the android implementation.
  final AndroidConfig androidConfig;

  /// iOSConfig will only be used by the iOS implementation
  final IOSConfig iOSConfig;

  /// The texts shown while location sharing is paused. Null keeps the texts
  /// saved by an earlier initialize, so a caller without its translations
  /// loaded yet does not overwrite them.
  final PausedNotificationConfig? pausedNotification;

  const BackgroundLocationTrackerConfig({
    this.loggingEnabled = false,
    this.androidConfig = const AndroidConfig(),
    this.iOSConfig = const IOSConfig(),
    this.pausedNotification,
  });
}
