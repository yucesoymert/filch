import Foundation
import Testing
@testable import FilchCore

@Test func parsesAndNormalizesPerUnit() throws {
    let sheet = try TCMB.parse(bulletin("27.11.2026"))
    #expect(sheet.day == LocalDay(year: 2026, month: 11, day: 27))
    #expect(sheet.selling["USD"] == Decimal(string: "51.1107"))
    #expect(sheet.selling["JPY"] == Decimal(string: "0.317757")) // quoted per 100 yen
    #expect(sheet.selling["XDR"] == nil)                          // no selling rate published
}

@Test func archiveURL() {
    #expect(TCMB.url(for: LocalDay(year: 2026, month: 3, day: 7)).absoluteString
            == "https://www.tcmb.gov.tr/kurlar/202603/07032026.xml")
}

@Test func weekendFallsBackToFriday() async throws {
    let saturday = LocalDay(year: 2026, month: 11, day: 28)
    var asked: [LocalDay] = []
    let resolved = try await TCMB.resolve("USD", on: saturday) { day in
        asked.append(day)
        return day.day == 27 ? bulletin("27.11.2026") : nil
    }
    #expect(asked == [saturday, LocalDay(year: 2026, month: 11, day: 27)])
    #expect(resolved?.effectiveDay == LocalDay(year: 2026, month: 11, day: 27))
    #expect(resolved?.requestedDay == saturday)
}

@Test func unquotedCurrencyOrNoBulletinIsPending() async throws {
    let day = LocalDay(year: 2026, month: 11, day: 27)
    #expect(try await TCMB.resolve("XDR", on: day) { _ in bulletin("27.11.2026") } == nil)
    #expect(try await TCMB.resolve("USD", on: day, maxLookback: 3) { _ in nil } == nil)
}

@Test func tryValueRoundsEachEntryToKurus() {
    #expect(Money.tryValue(Decimal(string: "43.21")!, rate: Decimal(string: "51.1107")!) == Decimal(string: "2208.49"))
    #expect(Money.round(Decimal(string: "0.005")!, scale: 2) == Decimal(string: "0.01"))
    #expect(Money.round(Decimal(string: "-0.005")!, scale: 2) == Decimal(string: "-0.01"))
}

@Test func localDayCrossesMonthAndUsesIstanbul() {
    #expect(LocalDay(year: 2026, month: 3, day: 1).adding(days: -1) == LocalDay(year: 2026, month: 2, day: 28))
    // 2026-11-30 22:30 UTC is already Dec 1 in Istanbul (UTC+3).
    let late = ISO8601DateFormatter().date(from: "2026-11-30T22:30:00Z")!
    #expect(LocalDay(late) == LocalDay(year: 2026, month: 12, day: 1))
}
