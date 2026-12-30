import CoreLocation

// Optional. iOS limits Live Activity updates from apps that only play audio, but developers
// report that it doesn't for apps using background location. Positions are never read or kept.
@MainActor
final class StayAwake: NSObject, @MainActor CLLocationManagerDelegate {
    private var manager: CLLocationManager?

    func set(_ on: Bool) {
        guard on else {
            manager?.stopUpdatingLocation()
            manager = nil
            return
        }
        guard manager == nil else { return }
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = false
        self.manager = manager
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: manager.startUpdatingLocation()
        case .denied, .restricted: SyncLog.shared.add("Stay-awake boost has no location permission")
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
