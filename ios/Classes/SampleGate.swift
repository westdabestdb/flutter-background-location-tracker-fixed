//
//  SampleGate.swift
//  background_location_tracker
//
//  Which fixes reach the app when a tracking interval is set.
//

import Foundation
import CoreLocation

/// With a tracking interval set (see IOSConfig.trackingInterval) the location manager has no
/// distance filter, and this decides which fixes reach the app: one once the interval has
/// passed since the last one sent, moving or not, and one as soon as the phone has moved the
/// configured distance (when above 0).
struct SampleGate {
    private static var lastSent: CLLocation?

    static func shouldSend(_ location: CLLocation) -> Bool {
        let interval = SharedPrefsUtil.trackingInterval()
        guard interval > 0 else { return true }

        guard isDue(last: lastSent, next: location, interval: interval, distance: SharedPrefsUtil.distanceFilter()) else {
            return false
        }
        lastSent = location
        return true
    }

    /// The first fix after a start or a resume is sent at once
    static func reset() {
        lastSent = nil
    }

    static func isDue(last: CLLocation?, next: CLLocation, interval: TimeInterval, distance: CLLocationDistance) -> Bool {
        guard let last = last else { return true }
        if next.timestamp.timeIntervalSince(last.timestamp) >= interval { return true }
        return distance > 0 && next.distance(from: last) >= distance
    }
}
