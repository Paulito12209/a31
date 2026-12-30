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

/// Vorhersage fürs Widget: Es kann nicht selbst laden, also bekommt es die nächsten Stunden im Voraus.
public enum WeatherForecast {
    /// So viele Stunden reicht sie, danach zeigt das Widget wieder kein Wetter
    public static let hours = 24

    public struct Step: Equatable, Sendable {
        public var date: Date
        public var weather: HomeWeather?
    }

    /// Das Wetter jetzt und dahinter die kommenden Stunden.
    public static func list(now: HomeWeather, hourly: [HomeWeather]) -> [HomeWeather] {
        [now] + hourly.filter { $0.at > now.at }.sorted { $0.at < $1.at }.prefix(hours)
    }

    /// Jede Angabe gilt, bis die nächste beginnt, die letzte eine Stunde.
    public static func weather(_ list: [HomeWeather], at date: Date) -> HomeWeather? {
        guard let last = list.last, date < last.at.addingTimeInterval(Dates.hour) else { return nil }
        return list.last { $0.at <= date }
    }

    /// Alle Wechsel des Bildes ab jetzt.
    public static func steps(_ list: [HomeWeather], from now: Date) -> [Step] {
        var out = [Step(date: now, weather: weather(list, at: now))]
        for date in list.map(\.at) + (list.last.map { [$0.at.addingTimeInterval(Dates.hour)] } ?? []) where date > now {
            let next = weather(list, at: date), shown = out.last?.weather
            if next?.look != shown?.look || next?.night != shown?.night { out.append(Step(date: date, weather: next)) }
        }
        return out
    }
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
