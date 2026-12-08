//
//  LocationPause.swift
//  background_location_tracker
//
//  Location sharing paused while tracking keeps running.
//

import Foundation
import CoreLocation
import CoreMotion
import UserNotifications

/// Location pause: no fix reaches the app until resume.
///
/// iOS stops running an app in the background once it has no location session and does not
/// wake it on motion, so the pause keeps the coarsest session open (3 km accuracy) to stay
/// running. Its fixes never reach the app: they are only compared, on the phone, with where
/// the pause began, and a fix well away means the car moves again (DistanceResumeGate). A
/// timer calls the app every heartbeat interval so it can send a location-free "still
/// running" signal. CoreMotion resumes too when the app has Motion permission
/// (MotionResumeGate), and a local notification carries the continue action.
///
/// Everything here is static or in UserDefaults: the plugin registers once per Flutter engine
/// (the app's and the background one), and either may call it.
final class LocationPause {
    static let REASON_APP = "app"
    static let REASON_MOTION = "motion"
    static let REASON_NOTIFICATION_ACTION = "notification_action"

    static let notificationIdentifier = "com.icapps.background_location_tracker.location_paused"
    private static let categoryIdentifier = "com.icapps.background_location_tracker.location_paused"
    private static let continueActionIdentifier = "com.icapps.background_location_tracker.continue_drive"

    /// Only while its activity updates run: none exists before (see MotionUse)
    private static var motionManager: CMMotionActivityManager?
    private static var heartbeatTimer: Timer?
    private static var motionGate = MotionResumeGate()
    private static var distanceGate = DistanceResumeGate()

    /// How recent the tracking's last fix must be to mark where the pause began
    private static let originMaxAge: TimeInterval = 10 * 60

    /// The notification response handled last: each plugin instance gets it
    private static weak var handledResponse: UNNotificationResponse?

    /// Pause; false when nothing is tracking
    static func pause(heartbeatInterval: TimeInterval) -> Bool {
        guard SharedPrefsUtil.isTracking() else {
            CustomLogger.log(message: "Pause asked while not tracking")
            return false
        }

        CustomLogger.log(message: "=== PAUSING LOCATION SHARING ===")
        SharedPrefsUtil.savePauseHeartbeatInterval(heartbeatInterval)
        SharedPrefsUtil.savePausedAt(Date())
        SharedPrefsUtil.savePauseOrigin(recentAccurate(LocationManager.shared().location))
        SharedPrefsUtil.savePaused(true)
        enterPausedMode()
        showNotification()
        return true
    }

    /// After a relaunch while paused: back to the paused session, timer and motion updates
    static func restoreIfNeeded() {
        guard SharedPrefsUtil.isPaused() else { return }
        CustomLogger.log(message: "Restoring the location pause")
        enterPausedMode()
    }

    /// Resume; false when it was not paused. A resume the app did not ask for itself is
    /// reported to it, so it can tell the server.
    @discardableResult
    static func resume(reason: String) -> Bool {
        guard SharedPrefsUtil.isPaused() else { return false }

        CustomLogger.log(message: "=== RESUMING LOCATION SHARING (\(reason)) ===")
        clear()
        SampleGate.reset()

        // A pause only exists while tracking (stopping ends it), so tracking starts again
        // whatever the flags say: an app start without its drive (offline) may have cleared them
        SharedPrefsUtil.saveIsTracking(true)
        SharedPrefsUtil.saveTrackingActive(true)
        LocationManager.reactivateForTracking()
        SwiftBackgroundLocationTrackerPlugin.setLocationManagerDelegate()
        LocationManager.startTrackingUpdates(LocationManager.shared())

        if reason != REASON_APP {
            SwiftBackgroundLocationTrackerPlugin.sendEvent(method: "onResumed", arguments: ["reason": reason])
        }
        return true
    }

    /// End the pause and what it set up (resume, stop tracking). Runs at every stop, also at
    /// the first app start with nothing paused: it touches CoreMotion only to stop updates
    /// that are running.
    static func clear() {
        SharedPrefsUtil.clearPause()
        stopHeartbeat()
        stopMotionUpdates()
        motionGate.reset()
        distanceGate.reset()
        removeNotification()
    }

    /// A fix of the paused session: kept on the phone, never sent. Marks where the pause
    /// began when the tracking had no recent fix, else may end the pause.
    static func observePausedFix(_ fix: CLLocation) {
        guard SharedPrefsUtil.isPaused() else { return }

        guard let origin = SharedPrefsUtil.pauseOrigin() else {
            if fix.horizontalAccuracy >= 0 && fix.horizontalAccuracy <= DistanceResumeGate.originAccuracy {
                SharedPrefsUtil.savePauseOrigin(fix)
            }
            return
        }

        if distanceGate.observe(fix, origin: origin) {
            resume(reason: REASON_MOTION)
        }
    }

    /// Whether the notification response is the paused notification's
    static func owns(_ response: UNNotificationResponse) -> Bool {
        return response.notification.request.identifier == notificationIdentifier
    }

    /// Handle the paused notification's response once, whichever plugin instance gets it
    /// first; false when it was handled already
    static func handleOnce(_ response: UNNotificationResponse) -> Bool {
        if handledResponse === response { return false }
        handledResponse = response

        // The continue action resumes. A tap on the notification itself opens the app,
        // and the app resumes when it opens.
        if response.actionIdentifier == continueActionIdentifier {
            resume(reason: REASON_NOTIFICATION_ACTION)
        }
        return true
    }

    // MARK: - Private

    private static func enterPausedMode() {
        motionGate.reset()
        distanceGate.reset()
        LocationManager.applyPausedConfiguration()
        startHeartbeat()
        startMotionUpdates()
    }

    /// The tracking's last fix, when it is recent and accurate enough to mark the stop
    private static func recentAccurate(_ location: CLLocation?) -> CLLocation? {
        guard let location = location,
              location.horizontalAccuracy >= 0,
              location.horizontalAccuracy <= DistanceResumeGate.originAccuracy,
              -location.timestamp.timeIntervalSinceNow <= originMaxAge else { return nil }
        return location
    }

    private static func startHeartbeat() {
        stopHeartbeat()
        let timer = Timer(timeInterval: SharedPrefsUtil.pauseHeartbeatInterval(), repeats: true) { _ in
            guard SharedPrefsUtil.isPaused() else {
                stopHeartbeat()
                return
            }
            CustomLogger.log(message: "Location pause heartbeat")
            SwiftBackgroundLocationTrackerPlugin.sendEvent(method: "onHeartbeat", arguments: [:])
        }
        timer.tolerance = 30
        RunLoop.main.add(timer, forMode: .common)
        heartbeatTimer = timer
    }

    private static func stopHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }

    /// Only during a pause, and only with Motion permission granted (MotionUse): asking here
    /// would prompt, in the background
    private static func startMotionUpdates() {
        stopMotionUpdates()
        let mayStart = MotionUse.mayStart(
            paused: SharedPrefsUtil.isPaused(),
            available: CMMotionActivityManager.isActivityAvailable(),
            authorized: CMMotionActivityManager.authorizationStatus() == .authorized
        )
        guard mayStart else {
            CustomLogger.log(message: "No motion updates (no permission or no activity data): only the coarse fixes, the notification and the app resume")
            return
        }

        let manager = CMMotionActivityManager()
        motionManager = manager
        manager.startActivityUpdates(to: OperationQueue.main) { activity in
            guard let activity = activity, SharedPrefsUtil.isPaused() else { return }
            let moving = motionGate.observe(
                automotive: activity.automotive,
                stationary: activity.stationary,
                highConfidence: activity.confidence == .high,
                startDate: activity.startDate,
                // No start saved (an older pause): only what starts from now
                pausedAt: SharedPrefsUtil.pausedAt() ?? Date()
            )
            if moving { resume(reason: REASON_MOTION) }
        }
    }

    /// Stops updates that run; nothing to touch otherwise
    private static func stopMotionUpdates() {
        motionManager?.stopActivityUpdates()
        motionManager = nil
    }

    private static func showNotification() {
        let center = UNUserNotificationCenter.current()
        let action = UNNotificationAction(
            identifier: continueActionIdentifier,
            title: SharedPrefsUtil.pausedNotificationAction(),
            // Opens the app too: the app resumes when it opens, so the action works even where
            // the response does not reach this plugin
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [action],
            intentIdentifiers: [],
            options: []
        )

        // Categories are replaced as a whole: keep the app's own
        center.getNotificationCategories { existing in
            var categories = existing.filter { $0.identifier != categoryIdentifier }
            categories.insert(category)
            center.setNotificationCategories(categories)

            let content = UNMutableNotificationContent()
            content.title = SharedPrefsUtil.pausedNotificationTitle()
            content.body = SharedPrefsUtil.pausedNotificationBody()
            content.categoryIdentifier = categoryIdentifier

            let request = UNNotificationRequest(identifier: notificationIdentifier, content: content, trigger: nil)
            center.add(request) { error in
                if let error = error {
                    CustomLogger.log(message: "Paused notification not shown: \(error.localizedDescription)")
                }
            }
        }
    }

    private static func removeNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [notificationIdentifier])
    }
}
