import FilchCore
import Foundation
import Testing
@testable import Filch

@MainActor @Test func sampleFillsHalfAYearUpToToday() throws {
    for closing in [LocalDay.calendarMonths, 13] {
        for today in [LocalDay(year: 2027, month: 1, day: 1), LocalDay(year: 2027, month: 2, day: 14), LocalDay(year: 2026, month: 12, day: 31)] {
            let store = try Sample.ledger(today: today, closing: closing)
            let now = today.period(closing: closing)
            let months = try (0..<7).map { try store.entries(in: now.adding(months: -$0), closing: closing) }
            #expect(months[0].count == 11)
            #expect(MonthTotal(months[0]).net == Decimal(string: "4957.96")) // the README's month
            #expect(months[1..<6].allSatisfy { (8...11).contains($0.count) && MonthTotal($0).pending == 0 })
            #expect(months[6].isEmpty)
            #expect(months.joined().allSatisfy { $0.localDay <= today })
        }
    }
}

@MainActor @Test func sampleLeavesTheUsersLedgerAlone() async throws {
    let own = try LedgerStore(inMemory: true)
    let sync = Sync(store: own, gmail: GmailConnection())
    let now = LocalDay(Date()).period(closing: Closing.day)
    sync.showSample(true)
    #expect(sync.isSample)
    #expect(try sync.store.entries(in: now, closing: Closing.day).count == 11)
    await sync.importMonth(now)
    #expect(try sync.store.entries(in: now, closing: Closing.day).count == 11)
    #expect(await sync.addReceipt(URL(filePath: "/nowhere.pdf")).contains("isn't a PDF")) // a real file: back to the user's ledger
    #expect(!sync.isSample && sync.store === own)
    #expect(try own.entries(in: now, closing: Closing.day).isEmpty)
}

@MainActor @Test func sampleRulesDontStay() {
    let defaults = UserDefaults(suiteName: "filch.tests.sample")!
    defer { defaults.removePersistentDomain(forName: "filch.tests.sample") }
    var rules = CategoryRules()
    rules["Zed+"] = "Tools"
    let before = rules
    rules["Corner Bakery"] = "Breakfast"
    defaults.set(rules.rawValue, forKey: CategoryRules.key)
    Sample.forgetRules(in: defaults)
    #expect(CategoryRules(rawValue: defaults.string(forKey: CategoryRules.key)!) == before)
}
