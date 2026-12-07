import 'package:background_location_tracker/background_location_tracker.dart';
import 'package:background_location_tracker/src/channel/foreground_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel =
    MethodChannel('com.icapps.background_location_tracker/foreground_channel');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calls = <MethodCall>[];
  Object? answer;

  setUp(() {
    calls.clear();
    answer = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return answer;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  group('pause', () {
    test('sends the heartbeat interval, 10 minutes by default', () async {
      expect(await BackgroundLocationTrackerManager.pause(), isTrue);
      expect(calls.single.method, 'pause');
      expect(calls.single.arguments, {'heartbeat_interval_msec': 600000});

      calls.clear();
      await BackgroundLocationTrackerManager.pause(
          heartbeatInterval: const Duration(minutes: 5));
      expect(calls.single.arguments, {'heartbeat_interval_msec': 300000});
    });

    test('false when the native side did not pause (not tracking)', () async {
      answer = false;
      expect(await BackgroundLocationTrackerManager.pause(), isFalse);
      answer = null;
      expect(await BackgroundLocationTrackerManager.pause(), isFalse);
    });
  });

  test('resume and isPaused ask the native side', () async {
    expect(await BackgroundLocationTrackerManager.resume(), isTrue);
    expect(await BackgroundLocationTrackerManager.isPaused(), isTrue);
    answer = false;
    expect(await BackgroundLocationTrackerManager.resume(), isFalse);
    expect(await BackgroundLocationTrackerManager.isPaused(), isFalse);
    expect(calls.map((call) => call.method),
        ['resume', 'isPaused', 'resume', 'isPaused']);
  });

  group('initialize arguments', () {
    test('the paused texts and the iOS interval when given', () {
      final arguments = ForegroundChannel.initializeArguments(
        42,
        const BackgroundLocationTrackerConfig(
          iOSConfig: IOSConfig(
            distanceFilterMeters: 400,
            trackingInterval: Duration(minutes: 2),
          ),
          pausedNotification: PausedNotificationConfig(
            title: 'Sijainnin jakaminen keskeytetty',
            body: 'Avaa sovellus, kun jatkat.',
            continueActionText: 'Jatka ajoa',
          ),
        ),
      );

      expect(arguments['callback_handle'], 42);
      expect(arguments['ios_distance_filter'], 400);
      expect(arguments['ios_tracking_interval_msec'], 120000);
      expect(arguments['paused_notification_title'],
          'Sijainnin jakaminen keskeytetty');
      expect(
          arguments['paused_notification_body'], 'Avaa sovellus, kun jatkat.');
      expect(arguments['paused_notification_continue_action'], 'Jatka ajoa');
    });

    test('nothing for them by default, so the native side keeps its own', () {
      final arguments = ForegroundChannel.initializeArguments(
          1, const BackgroundLocationTrackerConfig());

      expect(arguments['ios_tracking_interval_msec'], isNull);
      expect(arguments['paused_notification_title'], isNull);
      expect(arguments['paused_notification_body'], isNull);
      expect(arguments['paused_notification_continue_action'], isNull);
      // What was sent before is unchanged
      expect(arguments['android_update_interval_msec'], 10000);
      expect(arguments['android_config_channel_name'], 'Background Tracking');
      expect(arguments['ios_activity_type'], 'AUTOMOTIVE');
      expect(arguments['ios_restart_after_kill'], false);
    });
  });
}
