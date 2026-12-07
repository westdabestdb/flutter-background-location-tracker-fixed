# background_location_tracker

A new Flutter plugin that allows you to track the background location for Android & iOS

[![Build Status](https://travis-ci.com/icapps/flutter-background-location-tracker.svg?branch=master)](https://travis-ci.com/icapps/flutter-background-location-tracker)
[![Coverage Status](https://coveralls.io/repos/github/icapps/flutter-background-location-tracker/badge.svg?branch=master)](https://coveralls.io/github/icapps/flutter-background-location-tracker?branch=master)
[![pub package](https://img.shields.io/pub/v/background_location_tracker.svg)](https://pub.dartlang.org/packages/background_location_tracker)

## Android Config

### Update compile sdk

Compile sdk should be at 29 at least.
```
android {
  ...
  compileSdkVersion 29
  ...

  defaultConfig {
    ...
    targetSdkVersion 29
    ...
  }
  ...
}
```

## iOS Configuration

### Update Info.plist

Add the correct permission descriptions
```
	<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
	<string>Your description why you should use NSLocationAlwaysAndWhenInUseUsageDescription</string>
	<key>NSLocationAlwaysUsageDescription</key>
	<string>Your description why you should use NSLocationAlwaysAndWhenInUseUsageDescription</string>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>Your description why you should use NSLocationAlwaysAndWhenInUseUsageDescription</string>
```

Add the background location updates in xcode

Or add the info to the Info.plist

```
	<key>UIBackgroundModes</key>
	<array>
		<string>location</string>
	</array>
```

### Update the AppDelegate

```
import UIKit
import Flutter
import background_location_tracker

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
    override func application(_ application: UIApplication,didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        GeneratedPluginRegistrant.register(with: self)

        // Register plugins for background execution - this method is deprecated 
        // but kept for backward compatibility
        BackgroundLocationTrackerPlugin.setPluginRegistrantCallback { registry in
            GeneratedPluginRegistrant.register(with: registry)
        }

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
}
```

## Flutter implementation

Make sure you set the `@pragma('vm:entry-point')` to make sure you can find the callback in release.

```
@pragma('vm:entry-point')
void backgroundCallback() {
  BackgroundLocationTrackerManager.handleBackgroundUpdated(
    (data) async => Repo().update(data),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BackgroundLocationTrackerManager.initialize(
    backgroundCallback,
    config: const BackgroundLocationTrackerConfig(
      loggingEnabled: true,
      androidConfig: AndroidConfig(
        notificationIcon: 'explore',
        trackingInterval: Duration(seconds: 4),
        distanceFilterMeters: null,
      ),
      iOSConfig: IOSConfig(
        activityType: ActivityType.FITNESS,
        distanceFilterMeters: null,
        restartAfterKill: true,
      ),
    ),
  );

  runApp(MyApp());
}

Future startLocationTracking() async {
  await BackgroundLocationTrackerManager.startTracking();
}

Future stopLocationTracking() async {
  await BackgroundLocationTrackerManager.stopTracking();
}

```

## Pausing location sharing

`pause()` stops location fixes while tracking keeps running; `resume()` starts them again.
While paused nothing reaches the background callback except `onHeartbeat`, every
`heartbeatInterval` (10 minutes by default), so the app can say it is still running without
sending a location. The tracker also resumes on its own and calls `onResumed` with the reason:

- **Android:** the foreground service stays and its notification shows the paused texts with
  one action that resumes. Activity recognition resumes on getting into a vehicle (only that:
  a run or a ride during a stop does not), when the app holds `ACTIVITY_RECOGNITION`. This
  plugin does not declare that permission: add it to the app's manifest and ask for it. The
  heartbeat comes from a window alarm (8-10 minutes for 10), backed by an allow-while-idle
  alarm for Doze.
- **iOS:** a coarse location session (3 km accuracy) keeps the app running. Its fixes never
  reach the app: on the phone, two in a row more than 500 m from where the pause began (and
  further than their own accuracy) resume. CoreMotion resumes too when the app has Motion
  permission (add `NSMotionUsageDescription` to the app's Info.plist and ask for it): two
  automotive, not stationary, high-confidence activities in a row that started after the
  pause began. A local notification carries the action that resumes.

`stopTracking()` ends a pause. The paused texts come from `pausedNotification` at initialize
(the app's translations); without it the texts saved last, or the English defaults, stay.

```
@pragma('vm:entry-point')
void backgroundCallback() {
  BackgroundLocationTrackerManager.handleBackgroundUpdated(
    (data) async => Repo().update(data),
    onHeartbeat: () async => Repo().stillRunning(),
    onResumed: (reason) async => Repo().resumed(reason),
  );
}

await BackgroundLocationTrackerManager.initialize(
  backgroundCallback,
  config: const BackgroundLocationTrackerConfig(
    pausedNotification: PausedNotificationConfig(
      title: 'Location sharing paused',
      body: 'Open the app when you continue.',
      continueActionText: 'Continue drive',
    ),
  ),
);

await BackgroundLocationTrackerManager.pause();
await BackgroundLocationTrackerManager.isPaused(); // true
await BackgroundLocationTrackerManager.resume();
```

The pure iOS rules (the sampling interval and both resume gates) have checks that run on
macOS: `tool/ios_gates_check.sh`. The Android ones are JVM unit tests under
`android/src/test`.

### iOS sampling interval

iOS has no time interval: a phone that does not move gets no fix through the distance filter.
`IOSConfig(trackingInterval: Duration(minutes: 2))` sends a fix once that long has passed since
the last one, moving or not, and also as soon as the phone has moved `distanceFilterMeters`
(when above 0). The fixes in between are dropped on the phone.

# FAQ:

#### I get a Unhandled Exception: MissingPluginException(No implementation found for method .... on channel ...)

```
This is mostly caused by a misconfiguration of the plugin:
- Android: This plugin now uses Flutter's Plugin V2 embedding pattern (FlutterPluginBinding) so you don't need to set a manual plugin registrant callback.
- iOS: For compatibility with older Flutter versions, the setPluginRegistrantCallback is still available but will be removed in a future version.

If you're using Flutter 1.12 or later, the plugin should work out of the box with the V2 embedding.
```

## Migration Guide

### Upgrading from older versions

This plugin has been updated to use the modern Flutter Plugin V2 embedding pattern with FlutterPluginBinding. If you're using Flutter 1.12 or later, you don't need to make any changes to your app's code.

For backward compatibility, the older methods are still available but marked as deprecated:

- `BackgroundLocationTrackerPlugin.setPluginRegistrantCallback` on Android
- `BackgroundLocationTrackerPlugin.setPluginRegistrantCallback` on iOS

These methods will be removed in a future version of the plugin.
