import A31Core
import CoreLocation
import WeatherKit

/// Einzige Stelle der App mit Internet: das Wetter für die Startseite, von Apples Wetterdienst.
/// Nur wenn es eingeschaltet ist, nur mit ungefährem Standort. Der Ort wird nie gespeichert.
@MainActor
final class WeatherCenter: NSObject, CLLocationManagerDelegate {
    static let shared = WeatherCenter()
    /// Apple verlangt diesen Hinweis überall, wo das Wetter zu sehen ist
    static let legal = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    private let manager = CLLocationManager()
    private var asking: [CheckedContinuation<Void, Never>] = []
    private var locating: [CheckedContinuation<CLLocation, Error>] = []

    override private init() {
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        manager.delegate = self
    }

    var isAllowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }
    var isDenied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    /// Fragt nur, wenn iOS noch nie gefragt hat.
    func askIfNeeded() async -> Bool {
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation {
                asking.append($0)
                manager.requestWhenInUseAuthorization()
            }
        }
        return isAllowed
    }

    /// Das Wetter jetzt und dahinter die nächsten Stunden fürs Widget, alles in einer Abfrage.
    func load() async throws -> [HomeWeather] {
        let place = try await location()
        // Auf rund zehn Kilometer gerundet, genauer muss es niemand wissen
        func rough(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        let spot = CLLocation(latitude: rough(place.coordinate.latitude), longitude: rough(place.coordinate.longitude))
        let (now, hourly) = try await WeatherService.shared.weather(for: spot, including: .current, .hourly)
        return WeatherForecast.list(
            now: HomeWeather(look: WeatherLook(condition: now.condition.rawValue, cover: now.cloudCover), night: !now.isDaylight, at: Date()),
            hourly: hourly.map { HomeWeather(look: WeatherLook(condition: $0.condition.rawValue, cover: $0.cloudCover), night: !$0.isDaylight, at: $0.date) }
        )
    }

    private func location() async throws -> CLLocation {
        if let known = manager.location, -known.timestamp.timeIntervalSinceNow < Dates.hour { return known }
        return try await withCheckedThrowingContinuation {
            locating.append($0)
            if locating.count == 1 { manager.requestLocation() }
        }
    }

    // iOS meldet sich auf dem Haupt-Thread, weil der Manager dort angelegt wird.

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        MainActor.assumeIsolated {
            asking.forEach { $0.resume() }
            asking = []
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let place = locations.last else { return }
        MainActor.assumeIsolated { found(.success(place)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { found(.failure(error)) }
    }

    private func found(_ result: Result<CLLocation, Error>) {
        let waiting = locating
        locating = []
        waiting.forEach { $0.resume(with: result) }
    }
}
