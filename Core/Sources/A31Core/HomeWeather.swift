import Foundation

/// Was die Startseite vom Wetter zeigt. Mehr als diese sieben Bilder gibt es nicht.
public enum WeatherLook: String, CaseIterable, Codable, Sendable {
    case clear, partly, cloudy, fog, rain, storm, snow

    /// `condition` ist der Name aus Apples Wetterdienst, `cover` die Bewölkung von 0 bis 1.
    public init(condition: String, cover: Double) {
        switch condition {
        case "clear", "mostlyClear": self = .clear
        case "partlyCloudy": self = .partly
        case "cloudy", "mostlyCloudy": self = .cloudy
        case "foggy", "haze", "smoky", "blowingDust": self = .fog
        case "drizzle", "rain", "heavyRain", "sunShowers", "freezingDrizzle", "freezingRain", "hail": self = .rain
        case "thunderstorms", "isolatedThunderstorms", "scatteredThunderstorms", "strongStorms", "tropicalStorm", "hurricane": self = .storm
        case "snow", "heavySnow", "flurries", "sunFlurries", "blizzard", "blowingSnow", "sleet", "wintryMix": self = .snow
        default: self = cover < 0.3 ? .clear : cover < 0.7 ? .partly : .cloudy // windig, heiß, eisig, Neues
        }
    }

    /// Etwas fällt vor der Schrift herunter
    public var falls: Bool { self == .rain || self == .storm || self == .snow }
    /// Sonne oder Mond sind zu sehen
    public var showsSky: Bool { self == .clear || self == .partly }
}

/// Zuletzt geladenes Wetter. Der Ort gehört bewusst nicht dazu, er wird nie gespeichert.
public struct HomeWeather: Codable, Equatable, Sendable {
    public var look: WeatherLook
    public var night: Bool
    public var at: Date

    public init(look: WeatherLook, night: Bool, at: Date) {
        self.look = look
        self.night = night
        self.at = at
    }

    /// Höchstens einmal pro Stunde neu laden
    public func isFresh(_ now: Date) -> Bool { (0..<Dates.hour).contains(now.timeIntervalSince(at)) }
    /// Ohne Internet bleibt es noch eine Weile stehen, danach lieber nichts zeigen als etwas Falsches
    public func isUsable(_ now: Date) -> Bool { (0..<3 * Dates.hour).contains(now.timeIntervalSince(at)) }
}

extension Store {
    /// Wetter auf der Startseite. Aus, solange es niemand einschaltet: Nur dafür geht die App ins Internet.
    public func showsWeather() throws -> Bool { try meta("weather") == "1" }

    public func setShowsWeather(_ on: Bool) throws {
        try setMeta("weather", on ? "1" : nil)
        if !on { try setMeta("weather_now", nil) }
    }

    public func weather() throws -> HomeWeather? {
        try meta("weather_now").flatMap { try? JSONDecoder().decode(HomeWeather.self, from: Data($0.utf8)) }
    }

    public func setWeather(_ weather: HomeWeather) throws {
        try setMeta("weather_now", String(decoding: try JSONEncoder().encode(weather), as: UTF8.self))
    }
}
