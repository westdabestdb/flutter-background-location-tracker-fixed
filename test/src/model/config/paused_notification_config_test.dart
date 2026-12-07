import 'package:background_location_tracker/background_location_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Paused notification default texts', () async {
    const config = PausedNotificationConfig();
    expect(config.title, 'Location sharing paused');
    expect(config.body, 'Open the app when you continue.');
    expect(config.continueActionText, 'Continue drive');
  });

  test('No paused notification texts by default: the saved ones stay', () {
    expect(const BackgroundLocationTrackerConfig().pausedNotification, null);
  });
}
