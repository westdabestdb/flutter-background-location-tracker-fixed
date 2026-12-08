//
//  SharedPrefsUtil.swift
//  background_location_tracker
//
//  Created by Dimmy Maenhout on 17/12/2020.
//

import Foundation
import CoreLocation

struct SharedPrefsUtil {
    
    private static let KEY_CALLBACK_HANDLER = "background.location.tracker.manager.CALLBACK_DISPATCHER_HANDLE_KEY"
    private static let KEY_IS_TRACKING = "background.location.tracker.manager.IS_TRACKING"
    private static let KEY_IS_RESTART_AFTER_KILL = "background.location.tracker.manager.RESTART_AFTER_KILL"
    private static let KEY_LOGGING_ENABLED = "background.location.tracker.manager.LOGGIN_ENABLED"
    private static let KEY_DISTANCE_FILTER = "background.location.tracker.manager.DISTANCE_FILTER"
    private static let KEY_ACTIVITY_TYPE = "background.location.tracker.manager.KEY_ACTIVITY_TYPE"
    private static let KEY_TRACKING_ACTIVE = "background.location.tracker.manager.TRACKING_ACTIVE"
    private static let KEY_TRACKING_INTERVAL = "background.location.tracker.manager.TRACKING_INTERVAL"
    private static let KEY_PAUSED = "background.location.tracker.manager.PAUSED"
    private static let KEY_PAUSE_HEARTBEAT_INTERVAL = "background.location.tracker.manager.PAUSE_HEARTBEAT_INTERVAL"
    private static let KEY_PAUSED_NOTIFICATION_TITLE = "background.location.tracker.manager.PAUSED_NOTIFICATION_TITLE"
    private static let KEY_PAUSED_NOTIFICATION_BODY = "background.location.tracker.manager.PAUSED_NOTIFICATION_BODY"
    private static let KEY_PAUSED_NOTIFICATION_ACTION = "background.location.tracker.manager.PAUSED_NOTIFICATION_ACTION"
    private static let KEY_PAUSED_AT = "background.location.tracker.manager.PAUSED_AT"
    private static let KEY_PAUSE_ORIGIN_LAT = "background.location.tracker.manager.PAUSE_ORIGIN_LAT"
    private static let KEY_PAUSE_ORIGIN_LNG = "background.location.tracker.manager.PAUSE_ORIGIN_LNG"
    
    private static let userDefaults = UserDefaults.standard
    
    static func saveCallBackDispatcherHandleKey(callBackHandle: Int64?) {
        print("🚨 SharedPrefsUtil: Saving callback handle: \(callBackHandle ?? -1)")
        store(callBackHandle, key: SharedPrefsUtil.KEY_CALLBACK_HANDLER)
        
        // Verify it was saved
        let savedHandle = getCallbackHandle()
        print("🚨 SharedPrefsUtil: Verification - saved handle: \(savedHandle ?? -1)")
    }
    
    static func getCallbackHandle() -> Int64? {
        let handle: Int64? = getValue(for: SharedPrefsUtil.KEY_CALLBACK_HANDLER)
        print("🚨 SharedPrefsUtil: Retrieved callback handle: \(handle ?? -1)")
        return handle
    }
    
    static func hasCallbackHandle() -> Bool {
        let handle: Int64? = getValue(for: SharedPrefsUtil.KEY_CALLBACK_HANDLER)
        return handle != nil
    }
    
    static func saveIsTracking(_ isTracking: Bool) {
        store(isTracking, key: SharedPrefsUtil.KEY_IS_TRACKING)
    }
    
    static func isTracking() -> Bool {
        return getValue(for: SharedPrefsUtil.KEY_IS_TRACKING) ?? false
    }
    
    static func restartAfterKill() -> Bool {
        return getValue(for: SharedPrefsUtil.KEY_IS_RESTART_AFTER_KILL) ?? false
    }
    
    static func saveRestartAfterKillEnabled(_ isRestartEnabled: Bool) {
        store(isRestartEnabled, key: SharedPrefsUtil.KEY_IS_RESTART_AFTER_KILL)
    }
    
    static func saveLoggingEnabled(_ isLoggingEnabled: Bool) {
        store(isLoggingEnabled, key: SharedPrefsUtil.KEY_LOGGING_ENABLED)
    }
    
    static func saveDistanceFilter(_ distanceFilter: CLLocationDistance) {
        store(distanceFilter, key: SharedPrefsUtil.KEY_DISTANCE_FILTER)
    }
    
    static func saveActivityType(_ activityType: CLActivityType) {
        store(activityType.rawValue, key: SharedPrefsUtil.KEY_ACTIVITY_TYPE)
    }
    
    static func isLoggingEnabled() -> Bool {
        return getValue(for: SharedPrefsUtil.KEY_LOGGING_ENABLED) ?? false
    }
    
    static func distanceFilter() -> CLLocationDistance {
        return getValue(for: SharedPrefsUtil.KEY_DISTANCE_FILTER) ?? kCLDistanceFilterNone
    }
    
    static func activityType() -> CLActivityType {
        guard let rawValue: Int = getValue(for: SharedPrefsUtil.KEY_ACTIVITY_TYPE) else { return CLActivityType.other }
        
        return CLActivityType.init(rawValue: rawValue) ?? CLActivityType.other
    }
    
    static func saveTrackingActive(_ isTrackingActive: Bool) {
        store(isTrackingActive, key: SharedPrefsUtil.KEY_TRACKING_ACTIVE)
    }
    
    static func isTrackingActive() -> Bool {
        return getValue(for: SharedPrefsUtil.KEY_TRACKING_ACTIVE) ?? false
    }
    
    // MARK: - Sampling interval (see SampleGate)

    /// Seconds; 0 when there is none
    static func saveTrackingInterval(_ interval: TimeInterval) {
        store(interval, key: SharedPrefsUtil.KEY_TRACKING_INTERVAL)
    }

    static func trackingInterval() -> TimeInterval {
        return getValue(for: SharedPrefsUtil.KEY_TRACKING_INTERVAL) ?? 0
    }

    /// The distance filter the location manager itself gets: none while a tracking interval
    /// is set, so a phone that does not move still gets fixes for the interval to pick from
    static func locationManagerDistanceFilter() -> CLLocationDistance {
        return trackingInterval() > 0 ? kCLDistanceFilterNone : distanceFilter()
    }

    // MARK: - Location pause (see LocationPause)

    static func savePaused(_ paused: Bool) {
        store(paused, key: SharedPrefsUtil.KEY_PAUSED)
    }

    static func isPaused() -> Bool {
        return getValue(for: SharedPrefsUtil.KEY_PAUSED) ?? false
    }

    /// When the pause began
    static func savePausedAt(_ date: Date?) {
        store(date?.timeIntervalSince1970, key: SharedPrefsUtil.KEY_PAUSED_AT)
    }

    static func pausedAt() -> Date? {
        guard let seconds: Double = getValue(for: SharedPrefsUtil.KEY_PAUSED_AT) else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    /// Where the pause began, kept on the phone only
    static func savePauseOrigin(_ origin: CLLocation?) {
        store(origin?.coordinate.latitude, key: SharedPrefsUtil.KEY_PAUSE_ORIGIN_LAT)
        store(origin?.coordinate.longitude, key: SharedPrefsUtil.KEY_PAUSE_ORIGIN_LNG)
    }

    static func pauseOrigin() -> CLLocation? {
        guard let lat: Double = getValue(for: SharedPrefsUtil.KEY_PAUSE_ORIGIN_LAT),
              let lng: Double = getValue(for: SharedPrefsUtil.KEY_PAUSE_ORIGIN_LNG) else { return nil }
        return CLLocation(latitude: lat, longitude: lng)
    }

    /// No pause: not paused, no start, no origin (LocationPause.clear)
    static func clearPause() {
        savePaused(false)
        savePausedAt(nil)
        savePauseOrigin(nil)
    }

    /// Seconds
    static func savePauseHeartbeatInterval(_ interval: TimeInterval) {
        store(interval, key: SharedPrefsUtil.KEY_PAUSE_HEARTBEAT_INTERVAL)
    }

    static func pauseHeartbeatInterval() -> TimeInterval {
        return getValue(for: SharedPrefsUtil.KEY_PAUSE_HEARTBEAT_INTERVAL) ?? 10 * 60
    }

    /// Only the texts given are saved: nil keeps the one saved before
    static func savePausedNotificationTexts(title: String?, body: String?, continueAction: String?) {
        if let title = title { store(title, key: SharedPrefsUtil.KEY_PAUSED_NOTIFICATION_TITLE) }
        if let body = body { store(body, key: SharedPrefsUtil.KEY_PAUSED_NOTIFICATION_BODY) }
        if let continueAction = continueAction { store(continueAction, key: SharedPrefsUtil.KEY_PAUSED_NOTIFICATION_ACTION) }
    }

    static func pausedNotificationTitle() -> String {
        return getValue(for: SharedPrefsUtil.KEY_PAUSED_NOTIFICATION_TITLE) ?? "Location sharing paused"
    }

    static func pausedNotificationBody() -> String {
        return getValue(for: SharedPrefsUtil.KEY_PAUSED_NOTIFICATION_BODY) ?? "Open the app when you continue."
    }

    static func pausedNotificationAction() -> String {
        return getValue(for: SharedPrefsUtil.KEY_PAUSED_NOTIFICATION_ACTION) ?? "Continue drive"
    }

    // MARK: - Helper methods
    
    /// Saves [value]; nil removes the key. A nil Optional handed to setValue became NSNull,
    /// which UserDefaults refuses with an exception (it crashed at the first app start, from
    /// LocationPause.clear()).
    private static func store<T>(_ value: T?, key: String) {
        if let value = value {
            userDefaults.set(value, forKey: key)
        } else {
            userDefaults.removeObject(forKey: key)
        }
        userDefaults.synchronize()
    }
    
    private static func getValue<T>(for key: String) -> T? {
        return userDefaults.value(forKey: key) as? T
    }
}
