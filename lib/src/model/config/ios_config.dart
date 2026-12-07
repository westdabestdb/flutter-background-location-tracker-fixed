import 'package:flutter/foundation.dart';

/// iOS configuration that will only be used by the iOS implementation
///
/// Default Values:
/// - activityType: [ActivityType.AUTOMOTIVE]
/// - distanceFilterMeters: null
/// - trackingInterval: null
@immutable
class IOSConfig {
  /// The type of activity, default to [ActivityType.AUTOMOTIVE]
  final ActivityType activityType;

  /// Restart the location tracker when the app is recreated
  /// after it has been killed by the user. Defaults to false
  final bool restartAfterKill;

  /// The distance in meters that should be moved before updates are sent.
  /// Defaults to no filter (null)
  final int? distanceFilterMeters;

  /// iOS has no time interval of its own, so a phone that does not move gets
  /// no fix through [distanceFilterMeters]. When this is set, a fix is sent
  /// once this long has passed since the last one sent, moving or not, and
  /// also as soon as the phone has moved [distanceFilterMeters] (when above
  /// 0). The phone receives every fix and drops the ones in between.
  /// Defaults to null: only [distanceFilterMeters] decides, as before.
  final Duration? trackingInterval;

  const IOSConfig({
    this.activityType = ActivityType.AUTOMOTIVE,
    this.distanceFilterMeters,
    this.restartAfterKill = false,
    this.trackingInterval,
  });
}

enum ActivityType {
  /// positioning in activities that are not covered by one of
  /// the other activity types.  Includes activities without a
  /// specific user intention; for example, positioning while
  /// the user sits on a bench interacting with the device
  OTHER,

  /// positioning in an automobile following a road network
  AUTOMOTIVE,

  /// Positioning in dedicated fitness sessions, e.g. walking,
  /// workouts, running workouts, cycling workouts, etc
  FITNESS,

  /// Positioning for transportation that does not or may not
  /// adhere to roads such as cycling, scooters, trains, boats
  /// and off-road vehicles; also for positioning indoors and
  /// outdoors that isn’t tied to a dedicated fitness session,
  /// e.g. walking
  NAVIGATION,

  ///positioning for activities in the air, e.g. flying in an
  /// airplane or helicopter, paragliding, flying on a drone,
  /// skydiving, etc.  Also includes runway taxiing
  AIRBORNE,
}
