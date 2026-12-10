import Foundation
import CoreLocation
import UIKit

/// GPS speed / course / trip for the dashboard. While a session runs it also keeps the app alive in the
/// background (UIBackgroundModes = location), which is what lets the phone lock while the dash keeps updating.
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var last: CLLocation?
    private(set) var snapshot = DashSnapshot()
    var onUpdate: ((DashSnapshot) -> Void)?
    var onAuthorization: ((Bool) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .automotiveNavigation
        manager.desiredAccuracy = kCLLocationAccuracyBest   // "BestForNavigation" costs noticeably more battery
        manager.distanceFilter = 3
        manager.pausesLocationUpdatesAutomatically = false
        UIDevice.current.isBatteryMonitoringEnabled = true
    }

    var authorized: Bool {
        [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus)
    }

    func requestAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    func start(background: Bool) {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        if background && authorized {
            manager.allowsBackgroundLocationUpdates = true      // needs UIBackgroundModes: location
            manager.showsBackgroundLocationIndicator = true
        }
        manager.startUpdatingLocation()
        NotificationCenter.default.removeObserver(self, name: UIDevice.batteryLevelDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(batteryChanged),
                                               name: UIDevice.batteryLevelDidChangeNotification, object: nil)
        batteryChanged()
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        NotificationCenter.default.removeObserver(self, name: UIDevice.batteryLevelDidChangeNotification, object: nil)
    }

    func resetTrip() {
        snapshot.tripKm = 0
        snapshot.maxKmh = 0
        onUpdate?(snapshot)
    }

    @objc private func batteryChanged() {
        let level = UIDevice.current.batteryLevel
        snapshot.battery = level < 0 ? -1 : Int((level * 100).rounded())
        onUpdate?(snapshot)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onAuthorization?(authorized)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for loc in locations where loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy < 50 {
            snapshot.hasFix = true
            let kmh = loc.speed >= 0 ? loc.speed * 3.6 : 0
            snapshot.speedKmh = kmh < 3 ? 0 : Int(kmh.rounded())      // ignore GPS jitter when stopped
            snapshot.maxKmh = max(snapshot.maxKmh, snapshot.speedKmh)
            if loc.course >= 0 && kmh >= 5 { snapshot.heading = loc.course }
            if let last, kmh >= 3 {
                let d = loc.distance(from: last)
                if d < 500 { snapshot.tripKm += d / 1000 }            // skip jumps after a lost fix
            }
            last = loc
        }
        onUpdate?(snapshot)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        snapshot.hasFix = false
        onUpdate?(snapshot)
    }
}
