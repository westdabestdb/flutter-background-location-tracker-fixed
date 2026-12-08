## Unreleased

- Pause location sharing: `pause()`, `resume()` and `isPaused()`. While paused no fix reaches the app, `onHeartbeat` runs every heartbeat interval, and the tracker resumes on its own on movement (Android activity recognition, iOS CoreMotion) or from the notification's continue action, reported through `onResumed`. `stopTracking()` ends a pause.
- `PausedNotificationConfig`: the paused notification's texts, passed at initialize.
- iOS: `IOSConfig.trackingInterval` sends a fix once the interval has passed, moving or not, and as soon as the phone has moved `distanceFilterMeters`.
- iOS: the podspec targets iOS 12: the pause uses CoreMotion and timer APIs from iOS 10 and 11.
- Resume on movement: Android on getting into a vehicle only; iOS on two automotive, not stationary, high-confidence activities that started after the pause, or two coarse fixes more than 500 m from where it began (compared on the phone, never sent).
- Android: `stopTracking()` reaches the service by an intent, bound or not, and removes its notification. The pause heartbeat fires in a window before the interval, backed by an allow-while-idle alarm.
- iOS: an app start or a start-tracking call during a pause keeps the tracking flags, so a resume always starts tracking again.
- iOS: a nil saved value removes its key (a stop no longer crashes at the first app start), and CoreMotion is used only during a pause with Motion already allowed (no Motion & Fitness prompt at app start).

## 1.6.2

- iOS: start standard location updates again alongside significant-change monitoring, so `distanceFilter` is honoured instead of the ~5 minute significant-change cadence.
- Android: rebuild the location request from the saved interval/distance on every `startTracking`, not only when the service is created.

## 1.6.1 - 2025-07-17
- Fixed callback being called once in Android (improved handling) (#91)
- Fixed "FlutterJNI.loadLibrary/prefetchDefaultFontManager/init called more than once"

## 1.6.0 - 2025-05-06
- Updated to use the modern FlutterPlugin.FlutterPluginBinding pattern
- Deprecated Registrar, PluginRegistrantCallback, and ShimPluginRegistry usage
- Added backward compatibility for older Flutter versions
- Improved handling of plugin registration in background execution

## 1.5.0 - 2025-01-29
- Updated gradle dependencies
  
## 1.4.3 - 2024-03-28
- Updated targetSdkVersion to 34 and added FOREGROUND_SERVICE_LOCATION for support Android 14
- Removed unrecognized_error_code from analysis_options.yaml
  
## 1.4.2 - 2023-09-11
- Added fromJson/toJson/toString/equals/copyWith methods in BackgroundLocationUpdateData
  
## 1.4.1 - 2023-06-17
- Updates Play Services Location library
  
## 1.4.0 - 2023-01-11
- Added extra fields. (-1 if not supported or not available)
    - horizontalAccuracy
    - alt
    - verticalAccuracy (Android > O)
    - course
    - courseAccuracy (iOS > 13.4 & Android > O)
    - speed
    - speedAccuracy (Android > O)

## 1.3.1 - 2022-12-14
- Fix crash with starting service in background

## 1.3.0 - 2022-09-12
- Added support for android sdk 33
- Updated dependencies
- Updated kotlin
- Fixed the breaking changes on the native android side
- Updated the example project to save the background locations to shared prefs
- Updated the example project & readme to use the `@pragma('vm:entry-point')` annotation

## 1.2.0 - 2021-11-15
- Added iOS specific options to restart the tracking after killing the app
- Added option to Android specific options to only get updates every x meters

## 1.1.0 - 2021-10-14
#Added
- Added more options to android config to specify update interval
- Added iOS specific options to control activity type and/or distance filter

## 1.0.2 - 2021-06-22
#Fixed
- Formatting

## 1.0.1 - 2021-06-22
#Added
- Pub.dev badge

## 1.0.0 - 2021-06-22
Initial release
- Background location tracking
- Nullsafety
- Android v1 & v2 embedding support
