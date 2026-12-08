// Checks the pure iOS gates (SampleGate, MotionResumeGate, DistanceResumeGate) on macOS:
// the plugin has no Swift test target. Run tool/ios_gates_check.sh.
import Foundation
import CoreLocation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print((ok ? "ok   " : "FAIL ") + what)
    if !ok { failures += 1 }
}

func fix(_ seconds: TimeInterval, north meters: Double = 0, accuracy: Double = 5) -> CLLocation {
    CLLocation(coordinate: CLLocationCoordinate2D(latitude: 59.2741 + meters / 111_195, longitude: 15.2066),
               altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: 5,
               timestamp: Date(timeIntervalSince1970: seconds))
}

// MARK: SampleGate (IOSConfig.trackingInterval)
check(SampleGate.isDue(last: nil, next: fix(0), interval: 120, distance: 0), "sample: the first fix is sent")
check(!SampleGate.isDue(last: fix(0), next: fix(119), interval: 120, distance: 0), "sample: parked 119 s, not yet")
check(SampleGate.isDue(last: fix(0), next: fix(120), interval: 120, distance: 0), "sample: parked 120 s, sent")
check(!SampleGate.isDue(last: fix(0), next: fix(10, north: 400), interval: 120, distance: 0), "sample: no distance rule, 400 m is not enough")
check(SampleGate.isDue(last: fix(0), next: fix(10, north: 410), interval: 30, distance: 400), "sample: past the 400 m rule, sent at once")
SharedPrefsUtil.saveTrackingInterval(120)
SharedPrefsUtil.saveDistanceFilter(0)
SampleGate.reset()
check(SampleGate.shouldSend(fix(1000)), "sample: first after reset")
check(!SampleGate.shouldSend(fix(1030)) && !SampleGate.shouldSend(fix(1119)), "sample: dropped in between")
check(SampleGate.shouldSend(fix(1120)), "sample: 120 s after the last sent")
check(SharedPrefsUtil.locationManagerDistanceFilter() == kCLDistanceFilterNone, "sample: no filter on the manager with an interval")
SharedPrefsUtil.saveTrackingInterval(0)

// MARK: MotionResumeGate
let pausedAt = Date(timeIntervalSince1970: 10_000)
let after = Date(timeIntervalSince1970: 10_060)
var motion = MotionResumeGate()
check(!motion.observe(automotive: true, stationary: true, highConfidence: true, startDate: after, pausedAt: pausedAt)
      && !motion.observe(automotive: true, stationary: true, highConfidence: true, startDate: after, pausedAt: pausedAt),
      "motion: automotive and stationary (sitting in the parked car) never resumes")
motion.reset()
check(!motion.observe(automotive: true, stationary: false, highConfidence: true, startDate: Date(timeIntervalSince1970: 9_000), pausedAt: pausedAt)
      && !motion.observe(automotive: true, stationary: false, highConfidence: true, startDate: Date(timeIntervalSince1970: 9_000), pausedAt: pausedAt),
      "motion: the activity going on before the pause (delivered at once) never resumes")
motion.reset()
check(!motion.observe(automotive: true, stationary: false, highConfidence: false, startDate: after, pausedAt: pausedAt)
      && !motion.observe(automotive: true, stationary: false, highConfidence: false, startDate: after, pausedAt: pausedAt),
      "motion: without high confidence, never")
motion.reset()
check(!motion.observe(automotive: true, stationary: false, highConfidence: true, startDate: after, pausedAt: pausedAt),
      "motion: one driving update is not enough")
check(motion.observe(automotive: true, stationary: false, highConfidence: true, startDate: after, pausedAt: pausedAt),
      "motion: two in a row resume")
motion.reset()
_ = motion.observe(automotive: true, stationary: false, highConfidence: true, startDate: after, pausedAt: pausedAt)
_ = motion.observe(automotive: false, stationary: true, highConfidence: true, startDate: after, pausedAt: pausedAt)
check(!motion.observe(automotive: true, stationary: false, highConfidence: true, startDate: after, pausedAt: pausedAt),
      "motion: a still update in between starts the count over")

// MARK: DistanceResumeGate (the coarse session during a pause)
let origin = fix(0)
var distance = DistanceResumeGate()
check(!distance.observe(fix(60, north: 400, accuracy: 65), origin: origin)
      && !distance.observe(fix(120, north: 450, accuracy: 65), origin: origin),
      "distance: within 500 m never resumes")
distance.reset()
check(!distance.observe(fix(60, north: 900, accuracy: 1500), origin: origin)
      && !distance.observe(fix(120, north: 1200, accuracy: 1500), origin: origin),
      "distance: not beyond the fix's own accuracy (cell jitter) never resumes")
distance.reset()
check(!distance.observe(fix(60, north: 700, accuracy: 65), origin: origin), "distance: one fix away is not enough")
check(distance.observe(fix(120, north: 1100, accuracy: 65), origin: origin), "distance: two in a row resume")
distance.reset()
_ = distance.observe(fix(60, north: 700, accuracy: 65), origin: origin)
_ = distance.observe(fix(120, north: 20, accuracy: 65), origin: origin)
check(!distance.observe(fix(180, north: 800, accuracy: 65), origin: origin), "distance: a fix back at the stop starts the count over")
distance.reset()
check(!distance.observe(fix(60, north: 900, accuracy: 65), origin: nil)
      && !distance.observe(fix(120, north: 1500, accuracy: 65), origin: nil),
      "distance: no origin, nothing to compare")
check(!distance.observe(fix(60, north: 900, accuracy: -1), origin: origin), "distance: an invalid fix does not count")

// MARK: Saved pause state: nil removes, never NSNull (crashed the first app start)
let pausedAtKey = "background.location.tracker.manager.PAUSED_AT"
let originLatKey = "background.location.tracker.manager.PAUSE_ORIGIN_LAT"
let originLngKey = "background.location.tracker.manager.PAUSE_ORIGIN_LNG"
let callbackKey = "background.location.tracker.manager.CALLBACK_DISPATCHER_HANDLE_KEY"
let defaults = UserDefaults.standard
for key in [pausedAtKey, originLatKey, originLngKey, "background.location.tracker.manager.PAUSED"] {
    defaults.removeObject(forKey: key)
}
SharedPrefsUtil.clearPause()
check(defaults.object(forKey: pausedAtKey) == nil && defaults.object(forKey: originLatKey) == nil,
      "prefs: clearing with nothing saved does not throw and saves nothing")
check(!SharedPrefsUtil.isPaused() && SharedPrefsUtil.pausedAt() == nil && SharedPrefsUtil.pauseOrigin() == nil,
      "prefs: nothing paused after clearing")
SharedPrefsUtil.savePaused(true)
SharedPrefsUtil.savePausedAt(Date(timeIntervalSince1970: 10_000))
SharedPrefsUtil.savePauseOrigin(fix(0))
check(SharedPrefsUtil.isPaused() && SharedPrefsUtil.pausedAt() != nil && SharedPrefsUtil.pauseOrigin() != nil,
      "prefs: a pause is saved")
SharedPrefsUtil.clearPause()
check(defaults.object(forKey: pausedAtKey) == nil && defaults.object(forKey: originLatKey) == nil
      && defaults.object(forKey: originLngKey) == nil && !SharedPrefsUtil.isPaused(),
      "prefs: clearing a pause removes its keys")
SharedPrefsUtil.saveCallBackDispatcherHandleKey(callBackHandle: nil)
check(defaults.object(forKey: callbackKey) == nil, "prefs: a nil callback handle removes the key")

// MARK: MotionUse: CoreMotion only during a pause, available, and already allowed
check(MotionUse.mayStart(paused: true, available: true, authorized: true), "motion use: a pause with permission")
check(!MotionUse.mayStart(paused: false, available: true, authorized: true), "motion use: never outside a pause (app start, stop)")
check(!MotionUse.mayStart(paused: true, available: true, authorized: false), "motion use: never before the driver allowed it (no prompt)")
check(!MotionUse.mayStart(paused: true, available: false, authorized: true), "motion use: not without activity data")

print(failures == 0 ? "ALL OK" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
