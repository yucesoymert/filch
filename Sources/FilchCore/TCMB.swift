import Foundation

/// TCMB (Central Bank of the Republic of Türkiye) indicative exchange rates, published on business days at 15:30.
/// One XML file per day; weekends, holidays and today-before-publication have no file (HTTP 404).
public enum TCMB {
    /// TCMB's indicative ForexSelling rates for one bulletin day, normalized to TRY per 1 unit.
    public struct Sheet: Sendable {
        public let day: LocalDay
        public let selling: [String: Decimal]
    }

    /// A rate for `requestedDay`, taken from the latest bulletin on or before it.
    public struct Resolved: Sendable, Equatable {
        public let currency: String
        public let rate: Decimal
        public let requestedDay: LocalDay
        public let effectiveDay: LocalDay
    }

    public enum ParseError: Error { case malformed }

    public static let todayURL = URL(string: "https://www.tcmb.gov.tr/kurlar/today.xml")!

    public static func url(for day: LocalDay) -> URL {
        URL(string: String(format: "https://www.tcmb.gov.tr/kurlar/%04d%02d/%02d%02d%04d.xml",
                           day.year, day.month, day.day, day.month, day.year))!
    }

    public static func parse(_ data: Data) throws -> Sheet {
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse(), let day = reader.day else { throw ParseError.malformed }
        return Sheet(day: day, selling: reader.selling)
    }

    /// Walks back from `day` to the latest published bulletin (weekends, holidays; bayram can span 9+ days).
    /// `fetch` returns nil when the day has no bulletin. Returns nil if none is found within `maxLookback`
    /// days or the bulletin doesn't quote `currency`: the entry is saved anyway and shows "rate pending".
    public static func resolve(_ currency: String, on day: LocalDay, maxLookback: Int = 14,
                               fetch: (LocalDay) async throws -> Data?) async throws -> Resolved? {
        for back in 0...maxLookback {
            guard let data = try await fetch(day.adding(days: -back)) else { continue }
            let sheet = try parse(data)
            guard let rate = sheet.selling[currency] else { return nil }
            return Resolved(currency: currency, rate: rate, requestedDay: day, effectiveDay: sheet.day)
        }
        return nil
    }

    /// The live fetcher for `resolve`: 404 means "no bulletin that day".
    public static func fetchArchive(_ day: LocalDay) async throws -> Data? {
        let (data, response) = try await URLSession.shared.data(from: url(for: day))
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var day: LocalDay?
        var selling: [String: Decimal] = [:]
        private var code: String?, unit = "", forexSelling = "", text = ""
        private static let posix = Locale(identifier: "en_US_POSIX")

        func parser(_ p: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            text = ""
            if name == "Tarih_Date", let tarih = attributes["Tarih"] { // "27.11.2026"
                let parts = tarih.split(separator: ".").compactMap { Int($0) }
                if parts.count == 3 { day = LocalDay(year: parts[2], month: parts[1], day: parts[0]) }
            } else if name == "Currency" {
                (code, unit, forexSelling) = (attributes["CurrencyCode"], "", "")
            }
        }

        func parser(_ p: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ p: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch name {
            case "Unit": unit = value
            case "ForexSelling": forexSelling = value
            case "Currency":
                // Some rows have no selling rate (XDR); JPY is quoted per 100 units.
                if let code, let rate = Decimal(string: forexSelling, locale: Self.posix),
                   let per = Decimal(string: unit, locale: Self.posix), per > 0 {
                    selling[code] = rate / per
                }
            default: break
            }
            text = ""
        }
    }
}
