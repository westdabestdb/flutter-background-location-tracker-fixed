import 'package:flutter/foundation.dart';

/// The texts of the notification shown while location sharing is paused (see
/// `BackgroundLocationTrackerManager.pause`). The app passes its own
/// translations; the defaults are English.
///
/// Android: the tracker's ongoing foreground notification shows these while
/// paused, with [continueActionText] as its one action. iOS: a local
/// notification with the same texts and action.
@immutable
class PausedNotificationConfig {
  /// The notification title
  final String title;

  /// The notification text
  final String body;

  /// The action that resumes location sharing
  final String continueActionText;

  const PausedNotificationConfig({
    this.title = 'Location sharing paused',
    this.body = 'Open the app when you continue.',
    this.continueActionText = 'Continue drive',
  });
}
