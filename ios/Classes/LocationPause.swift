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
/// wake it on motion, so the pause keeps the coarsest session open (3 km, largest distance
/// filter) only to stay running, and drops its fixes. A timer calls the app every heartbeat
/// interval so it can send a location-free "still running" signal. CoreMotion (automotive,
/// high confidence) resumes when the app has Motion permission, and a local notification
/// carries the continue action.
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

    private static let motionManager = CMMotionActivityManager()
    private static var heartbeatTimer: Timer?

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

    /// End the pause and what it set up (resume, stop tracking)
    static func clear() {
        SharedPrefsUtil.savePaused(false)
        stopHeartbeat()
        motionManager.stopActivityUpdates()
        removeNotification()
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
        LocationManager.applyPausedConfiguration()
        startHeartbeat()
        startMotionUpdates()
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

    /// Only with Motion permission granted: asking here would prompt in the background
    private static func startMotionUpdates() {
        motionManager.stopActivityUpdates()
        guard CMMotionActivityManager.isActivityAvailable() else {
            CustomLogger.log(message: "Motion activity not available: only the notification and the app resume")
            return
        }
        guard CMMotionActivityManager.authorizationStatus() == .authorized else {
            CustomLogger.log(message: "No Motion permission: only the notification and the app resume")
            return
        }
        motionManager.startActivityUpdates(to: OperationQueue.main) { activity in
            guard let activity = activity, activity.automotive, activity.confidence == .high else { return }
            resume(reason: REASON_MOTION)
        }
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
