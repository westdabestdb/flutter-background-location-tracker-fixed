//
//  ResumeGates.swift
//  background_location_tracker
//
//  When a location pause ends on its own: the car moves again.
//

import Foundation
import CoreLocation

/// CoreMotion during a pause. A car standing still with someone in it reads as automotive
/// and stationary together, and the activity going on when updates start arrives at once:
/// only an automotive, not stationary, high-confidence activity that started after the pause
/// began counts, twice in a row.
struct MotionResumeGate {
    /// Updates in a row that count
    static let needed = 2

    private(set) var inARow = 0

    /// True when the car moves again
    mutating func observe(automotive: Bool, stationary: Bool, highConfidence: Bool,
                          startDate: Date, pausedAt: Date) -> Bool {
        let moving = automotive && !stationary && highConfidence && startDate >= pausedAt
        inARow = moving ? inARow + 1 : 0
        return inARow >= MotionResumeGate.needed
    }

    mutating func reset() {
        inARow = 0
    }
}

/// The coarse session's fixes during a pause, compared on the phone and never sent: a fix
/// more than 500 m from where the pause began, and further than its own accuracy, twice in
/// a row, means the car moves again. Without Motion permission this is what resumes.
struct DistanceResumeGate {
    /// How far from the stop counts as moving again
    static let radius: CLLocationDistance = 500

    /// Fixes in a row that count
    static let needed = 2

    /// The best fix that can mark where the pause began, when the tracking had none
    static let originAccuracy: CLLocationAccuracy = 100

    private(set) var inARow = 0

    /// True when the car moves again
    mutating func observe(_ fix: CLLocation, origin: CLLocation?) -> Bool {
        guard let origin = origin, fix.horizontalAccuracy >= 0 else {
            inARow = 0
            return false
        }
        let distance = fix.distance(from: origin)
        let away = distance > DistanceResumeGate.radius && distance > fix.horizontalAccuracy
        inARow = away ? inARow + 1 : 0
        return inARow >= DistanceResumeGate.needed
    }

    mutating func reset() {
        inARow = 0
    }
}

/// When the pause may use CoreMotion at all. Asking for activity updates, or touching an
/// activity manager, can show the Motion & Fitness prompt, and the app asks for that itself
/// (after the location notice, or at drive start): so only while a pause is on, only where
/// the phone has activity data, and only once the driver has allowed it. The availability
/// and the permission are read with class methods that never prompt.
enum MotionUse {
    static func mayStart(paused: Bool, available: Bool, authorized: Bool) -> Bool {
        return paused && available && authorized
    }
}
