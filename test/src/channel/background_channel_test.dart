import 'package:background_location_tracker/background_location_tracker.dart';
import 'package:background_location_tracker/src/channel/background_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixes = <BackgroundLocationUpdateData>[];
  final resumed = <LocationResumeReason>[];
  var heartbeats = 0;

  Future<void> onFix(BackgroundLocationUpdateData data) async =>
      fixes.add(data);
  Future<void> onHeartbeat() async => heartbeats++;
  Future<void> onResumed(LocationResumeReason reason) async =>
      resumed.add(reason);

  Future<bool> handle(MethodCall call, {bool withPauseCallbacks = true}) =>
      BackgroundChannel.handleMethodCall(
        call,
        onFix,
        onHeartbeat: withPauseCallbacks ? onHeartbeat : null,
        onResumed: withPauseCallbacks ? onResumed : null,
      );

  setUp(() {
    fixes.clear();
    resumed.clear();
    heartbeats = 0;
  });

  test('a heartbeat while paused reaches the app', () async {
    expect(await handle(const MethodCall('onHeartbeat')), isTrue);
    expect(heartbeats, 1);
    expect(fixes, isEmpty);
  });

  test('a resume the tracker did itself reaches the app, with why', () async {
    await handle(const MethodCall('onResumed', {'reason': 'motion'}));
    await handle(
        const MethodCall('onResumed', {'reason': 'notification_action'}));
    await handle(const MethodCall('onResumed'));

    expect(resumed, [
      LocationResumeReason.motion,
      LocationResumeReason.notificationAction,
      LocationResumeReason.motion,
    ]);
  });

  test('an app without pause callbacks still answers', () async {
    expect(
        await handle(const MethodCall('onHeartbeat'),
            withPauseCallbacks: false),
        isTrue);
    expect(
        await handle(const MethodCall('onResumed', {'reason': 'motion'}),
            withPauseCallbacks: false),
        isTrue);
  });

  test('a fix is still a fix', () async {
    final handled = await handle(const MethodCall('onLocationUpdate', {
      'logging_enabled': false,
      'lat': 60.17,
      'lon': 24.94,
      'alt': 12.0,
      'vertical_accuracy': 3.0,
      'horizontal_accuracy': 5.0,
      'course': 90.0,
      'course_accuracy': 1.0,
      'speed': 20.0,
      'speed_accuracy': 0.5,
    }));

    expect(handled, isTrue);
    expect(fixes.single.lat, 60.17);
    expect(fixes.single.lon, 24.94);
  });

  test('an unknown call is not handled', () async {
    expect(await handle(const MethodCall('somethingElse')), isFalse);
  });
}
