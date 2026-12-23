import Foundation

/// A calendar day in the report time zone (Europe/Istanbul by default), independent of the Mac's own zone.
public struct LocalDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int, month: Int, day: Int

    public static let istanbul = TimeZone(identifier: "Europe/Istanbul")!

    public init(year: Int, month: Int, day: Int) {
        (self.year, self.month, self.day) = (year, month, day)
    }

    /// Parses the ledger key "2026-11-27". Four-digit years only: the calendar has no date for year 999999.
    public init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...9999).contains(parts[0]), (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    public init(_ date: Date, in zone: TimeZone = LocalDay.istanbul) {
        let c = Self.calendar(zone).dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    public func adding(days: Int) -> LocalDay {
        let cal = Self.calendar(TimeZone(identifier: "UTC")!)
        let start = cal.date(from: DateComponents(year: year, month: month, day: day))!
        return LocalDay(cal.date(byAdding: .day, value: days, to: start)!, in: cal.timeZone)
    }

    /// Same day in a later month, or that month's last day ("01-31" + 1 → "02-28").
    public func adding(months: Int) -> LocalDay {
        let cal = Self.calendar(TimeZone(identifier: "UTC")!)
        let start = cal.date(from: DateComponents(year: year, month: month, day: day))!
        return LocalDay(cal.date(byAdding: .month, value: months, to: start)!, in: cal.timeZone)
    }

    /// "2026-11-27": also the sortable key the ledger stores.
    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public var monthStart: LocalDay { LocalDay(year: year, month: month, day: 1) }
    public var nextMonthStart: LocalDay {
        month == 12 ? LocalDay(year: year + 1, month: 1, day: 1) : LocalDay(year: year, month: month + 1, day: 1)
    }

    /// Midnight at the start of this day in `zone`.
    public func start(in zone: TimeZone = LocalDay.istanbul) -> Date {
        Self.calendar(zone).date(from: DateComponents(year: year, month: month, day: day))!
    }

    public static func < (a: LocalDay, b: LocalDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    private static func calendar(_ zone: TimeZone) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return cal
    }
}
