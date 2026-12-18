import Foundation

/// Today's forecast for the Morning Brief, from Open-Meteo (free, no API key).
struct WeatherSnapshot: Equatable, Sendable {
    var place: String
    var currentTemp: Double?
    var high: Double
    var low: Double
    var precipitationChance: Int?
    var conditions: String
    var useFahrenheit: Bool

    var unitSymbol: String { useFahrenheit ? "°F" : "°C" }

    /// One line for the brief, e.g. "Weather in Austin: light rain, 12°C now, high 15°C / low 8°C, 60% chance of rain."
    var briefLine: String {
        var parts: [String] = [conditions]
        if let currentTemp { parts.append("\(Int(currentTemp.rounded()))\(unitSymbol) now") }
        parts.append("high \(Int(high.rounded()))\(unitSymbol) / low \(Int(low.rounded()))\(unitSymbol)")
        if let precipitationChance { parts.append("\(precipitationChance)% chance of rain or snow") }
        return "Weather in \(place): " + parts.joined(separator: ", ") + "."
    }
}

enum WeatherService {
    enum WeatherError: LocalizedError {
        case placeNotFound(String)
        case badResponse

        var errorDescription: String? {
            switch self {
            case .placeNotFound(let name): return "Couldn't find a place called \"\(name)\"."
            case .badResponse: return "The weather service sent an unexpected response."
            }
        }
    }

    struct Place: Equatable, Sendable {
        var name: String
        var latitude: Double
        var longitude: Double
    }

    /// Uses Fahrenheit when the Mac's region uses US measurements.
    static var prefersFahrenheit: Bool {
        Locale.current.measurementSystem == .us
    }

    static func fetchToday(city: String, useFahrenheit: Bool = prefersFahrenheit, session: URLSession = .shared) async throws -> WeatherSnapshot {
        let place = try await geocode(city, session: session)
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "temperature_unit", value: useFahrenheit ? "fahrenheit" : "celsius")
        ]
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 10
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw WeatherError.badResponse }
        return try parseForecast(data, place: place.name, useFahrenheit: useFahrenheit)
    }

    static func geocode(_ city: String, session: URLSession = .shared) async throws -> Place {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        // Open-Meteo matches on the place name only, so "Austin, TX" searches for "Austin".
        let name = trimmed.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? trimmed
        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        comps.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "count", value: "5"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 10
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw WeatherError.badResponse }
        guard let place = parseGeocode(data, query: trimmed) else { throw WeatherError.placeNotFound(trimmed) }
        return place
    }

    // MARK: - Parsing (pure, covered by Verification)

    private struct GeocodeResponse: Decodable {
        struct Result: Decodable {
            var name: String
            var latitude: Double
            var longitude: Double
            var country: String?
            var country_code: String?
            var admin1: String?
        }
        var results: [Result]?
    }

    /// Picks the best match. Text after a comma ("Portland, OR" or "Paris, France")
    /// is matched against the region, country, or country code.
    static func parseGeocode(_ data: Data, query: String) -> Place? {
        guard let decoded = try? JSONDecoder().decode(GeocodeResponse.self, from: data),
              let results = decoded.results, !results.isEmpty else { return nil }
        let qualifier = query.split(separator: ",").dropFirst().first
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        let pick = results.first(where: { r in
            guard !qualifier.isEmpty else { return false }
            let fields = [r.admin1, r.country, r.country_code].compactMap { $0?.lowercased() }
            return fields.contains(where: { $0 == qualifier || $0.hasPrefix(qualifier) })
                || (qualifier.count == 2 && usStateName(qualifier).map { fields.contains($0) } == true)
        }) ?? results[0]
        return Place(name: pick.name, latitude: pick.latitude, longitude: pick.longitude)
    }

    private struct ForecastResponse: Decodable {
        struct Current: Decodable {
            var temperature_2m: Double?
            var weather_code: Int?
        }
        struct Daily: Decodable {
            var weather_code: [Int?]?
            var temperature_2m_max: [Double?]
            var temperature_2m_min: [Double?]
            var precipitation_probability_max: [Int?]?
        }
        var current: Current?
        var daily: Daily
    }

    static func parseForecast(_ data: Data, place: String, useFahrenheit: Bool) throws -> WeatherSnapshot {
        guard let decoded = try? JSONDecoder().decode(ForecastResponse.self, from: data),
              let high = decoded.daily.temperature_2m_max.first ?? nil,
              let low = decoded.daily.temperature_2m_min.first ?? nil else {
            throw WeatherError.badResponse
        }
        let code = (decoded.daily.weather_code?.first ?? nil) ?? decoded.current?.weather_code ?? 0
        return WeatherSnapshot(
            place: place,
            currentTemp: decoded.current?.temperature_2m,
            high: high,
            low: low,
            precipitationChance: decoded.daily.precipitation_probability_max?.first ?? nil,
            conditions: describe(weatherCode: code),
            useFahrenheit: useFahrenheit
        )
    }

    /// WMO weather interpretation codes, as used by Open-Meteo.
    static func describe(weatherCode code: Int) -> String {
        switch code {
        case 0: return "clear skies"
        case 1: return "mostly clear"
        case 2: return "partly cloudy"
        case 3: return "overcast"
        case 45, 48: return "fog"
        case 51, 53, 55: return "drizzle"
        case 56, 57: return "freezing drizzle"
        case 61: return "light rain"
        case 63: return "rain"
        case 65: return "heavy rain"
        case 66, 67: return "freezing rain"
        case 71: return "light snow"
        case 73: return "snow"
        case 75: return "heavy snow"
        case 77: return "snow grains"
        case 80, 81: return "rain showers"
        case 82: return "heavy rain showers"
        case 85, 86: return "snow showers"
        case 95: return "thunderstorms"
        case 96, 99: return "thunderstorms with hail"
        default: return "mixed conditions"
        }
    }

    private static func usStateName(_ code: String) -> String? {
        let states: [String: String] = [
            "al": "alabama", "ak": "alaska", "az": "arizona", "ar": "arkansas", "ca": "california",
            "co": "colorado", "ct": "connecticut", "de": "delaware", "fl": "florida", "ga": "georgia",
            "hi": "hawaii", "id": "idaho", "il": "illinois", "in": "indiana", "ia": "iowa",
            "ks": "kansas", "ky": "kentucky", "la": "louisiana", "me": "maine", "md": "maryland",
            "ma": "massachusetts", "mi": "michigan", "mn": "minnesota", "ms": "mississippi", "mo": "missouri",
            "mt": "montana", "ne": "nebraska", "nv": "nevada", "nh": "new hampshire", "nj": "new jersey",
            "nm": "new mexico", "ny": "new york", "nc": "north carolina", "nd": "north dakota", "oh": "ohio",
            "ok": "oklahoma", "or": "oregon", "pa": "pennsylvania", "ri": "rhode island", "sc": "south carolina",
            "sd": "south dakota", "tn": "tennessee", "tx": "texas", "ut": "utah", "vt": "vermont",
            "va": "virginia", "wa": "washington", "wv": "west virginia", "wi": "wisconsin", "wy": "wyoming",
            "dc": "district of columbia"
        ]
        return states[code]
    }
}
