/// Why the tracker resumed location sharing on its own, after
/// `BackgroundLocationTrackerManager.pause`. A resume the app asks for itself
/// (`BackgroundLocationTrackerManager.resume`) is not reported back.
enum LocationResumeReason {
  /// The phone noticed it is moving again: Android activity recognition
  /// (in a vehicle, on a bicycle or running), iOS CoreMotion (automotive)
  motion,

  /// The driver tapped the notification's continue action
  notificationAction,
}

/// The reason as the native side sends it; unknown values are motion
LocationResumeReason locationResumeReasonFromNative(Object? value) {
  switch (value) {
    case 'notification_action':
      return LocationResumeReason.notificationAction;
    case 'motion':
    default:
      return LocationResumeReason.motion;
  }
}
