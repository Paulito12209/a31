import Foundation

/// Ist es gerade hell? Aus dem Sonnenstand für die Mitte Deutschlands berechnet, ohne Standort und Internet.
/// Am Rand des Landes weicht es bis zu einer knappen halben Stunde ab.
public enum Daylight {
    private static let latitude = 51.2, longitude = 10.4

    public static func isNight(_ date: Date) -> Bool { altitude(date) < -0.833 } // Oberkante der Sonne am Horizont

    /// Höhe der Sonne über dem Horizont in Grad (Näherung des Astronomical Almanac)
    static func altitude(_ date: Date) -> Double {
        func rad(_ degrees: Double) -> Double { degrees * .pi / 180 }
        let days = date.timeIntervalSince1970 / 86400 - 10957.5 // seit dem 1.1.2000, 12 Uhr UTC
        let anomaly = rad(357.528 + 0.9856003 * days)
        let orbit = rad(280.460 + 0.9856474 * days + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly))
        let tilt = rad(23.439)
        let declination = asin(sin(tilt) * sin(orbit))
        let ascension = atan2(cos(tilt) * sin(orbit), cos(orbit))
        let hour = rad(280.46062 + 360.98564737 * days + longitude) - ascension
        return asin(sin(rad(latitude)) * sin(declination) + cos(rad(latitude)) * cos(declination) * cos(hour)) * 180 / .pi
    }
}
