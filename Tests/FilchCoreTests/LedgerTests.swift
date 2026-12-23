import Foundation
import SwiftData
import Testing
@testable import FilchCore

@MainActor
private func makeImporter(fetch: @escaping (LocalDay) async throws -> Data? = { d in
    d.day == 27 ? bulletin("27.11.2026") : nil // only Friday 27 Nov 2026 has a bulletin
}) throws -> (LedgerStore, Importer) {
    let store = try LedgerStore(inMemory: true)
    return (store, Importer(store: store, rates: RateBook(fetch: fetch),
                            today: { LocalDay(year: 2026, month: 12, day: 11) }))
}

private let november = LocalDay(year: 2026, month: 11, day: 1)

@MainActor @Test func sameMailScannedTwiceIsOneEntry() async throws {
    let (store, importer) = try makeImporter()
    var loads = 0
    for _ in 0..<2 {
        _ = try await importer.importMessage(account: "a@x", id: "m1") { loads += 1; return mail("m1") }
    }
    #expect(try store.entries(in: november).count == 1)
    #expect(loads == 1) // the rescan never downloads the body again
}

@MainActor @Test func aCardPeriodRunsToItsClosingDay() throws {
    func day(_ y: Int, _ m: Int, _ d: Int) -> LocalDay { LocalDay(year: y, month: m, day: d) }
    let december = day(2026, 12, 1)
    #expect(december.periodDays(closing: 13) == day(2026, 11, 14)..<day(2026, 12, 14))
    #expect(december.periodDays(closing: LocalDay.calendarMonths) == december..<day(2027, 1, 1))
    #expect(day(2027, 1, 1).periodDays(closing: 13) == day(2026, 12, 14)..<day(2027, 1, 14))
    // Every day belongs to one period, the one whose days hold it, short months and leap years included.
    for closing in 1...31 {
        for d in (0..<800).map({ day(2027, 1, 1).adding(days: $0) }) where !d.period(closing: closing).periodDays(closing: closing).contains(d) {
            Issue.record("\(d) isn't in its period, closing \(closing)")
        }
    }
    let (store, _) = try makeImporter()
    for d in [day(2026, 11, 13), day(2026, 11, 14), day(2026, 12, 13), day(2026, 12, 14)] {
        store.context.insert(LedgerEntry(sourceKey: "\(d)", merchant: "Shop", category: nil, day: d, dayFromMessage: false,
                                         amount: 1, currency: "TRY", orderID: nil, isRefund: false))
    }
    #expect(try store.entries(in: december, closing: 13).map(\.day) == ["2026-12-13", "2026-11-14"])
    #expect(try store.entries(in: december).map(\.day) == ["2026-12-14", "2026-12-13"])
}

@MainActor @Test func samePriceSameDayDifferentMailsStaySeparate() async throws {
    let (store, importer) = try makeImporter()
    #expect(try await importer.importMessage(account: "a@x", id: "m1") { mail("m1") } == .added)
    #expect(try await importer.importMessage(account: "a@x", id: "m2") { mail("m2") } == .added)
    #expect(try store.entries(in: november).count == 2)
}

@MainActor @Test func foreignCurrencyUsesPaymentDayRateAndIsAuditable() async throws {
    let (store, importer) = try makeImporter()
    _ = try await importer.importMessage(account: "a@x", id: "m1") { mail("m1") }
    let entry = try #require(try store.entries(in: november).first)
    #expect(entry.originalAmount == Decimal(string: "9.99") && entry.currency == "USD")
    #expect(entry.rate == "51.1107" && entry.rateDay == "2026-11-27")
    #expect(entry.tryKurus == 51060)          // 9.99 × 51.1107 = 510.595893 → ₺510.60
    #expect(entry.signedTRY == Decimal(string: "510.6"))
    #expect(!entry.rateProvisional && !entry.dayFromMessage)
}

@MainActor @Test func weekendPaymentUsesFridayBulletin() async throws {
    let (store, importer) = try makeImporter()
    _ = try await importer.importMessage(account: "a@x", id: "m1") { mail("m1", text: appleReceiptEN(day: "28 Nov 2026")) }
    let entry = try #require(try store.entries(in: november).first)
    #expect(entry.day == "2026-11-28" && entry.rateDay == "2026-11-27")
}

@MainActor @Test func rateFailureSavesEntryWithRatePending() async throws {
    let (store, importer) = try makeImporter(fetch: { _ in throw URLError(.notConnectedToInternet) })
    _ = try await importer.importMessage(account: "a@x", id: "m1") { mail("m1") }
    let entry = try #require(try store.entries(in: november).first)
    #expect(entry.tryKurus == nil && entry.rate == nil && entry.signedTRY == nil)
}

@MainActor @Test func tryRefundIsNegativeAndNonReceiptsAreRemembered() async throws {
    let (store, importer) = try makeImporter()
    _ = try await importer.importMessage(account: "a@x", id: "r1") {
        mail("r1", subject: "Your refund from Apple", text: appleReceiptEN(total: "₺200,00"))
    }
    #expect(try store.entries(in: november).first?.signedTRY == -200)
    let promo = { mail("p1", subject: "New in Apple Arcade") }
    #expect(try await importer.importMessage(account: "a@x", id: "p1", load: promo) == .unparsed)
    #expect(try await importer.importMessage(account: "a@x", id: "p1", load: promo) == .duplicate)
    // A newer parser gets another go at mails an older one couldn't read.
    try store.context.fetch(FetchDescriptor<MailSource>()).forEach { $0.parserVersion = 0 }
    #expect(try await importer.importMessage(account: "a@x", id: "p1", load: promo) == .unparsed)
    #expect(try store.context.fetchCount(FetchDescriptor<MailSource>()) == 2)
}

@MainActor @Test func anUnconfirmedSendersReceiptWaitsForTheUser() async throws {
    let (store, importer) = try makeImporter()
    func load(_ id: String, _ total: String) -> MailMessage {
        let m = mail(id, text: appleReceiptEN(total: total))
        return MailMessage(id: id, from: m.from, subject: m.subject, date: m.date, text: m.text, isVerified: false)
    }
    for (id, total) in [("yes", "$1,007.98"), ("no", "$5.00")] {
        #expect(try await importer.importMessage(account: "a@x", id: id) { load(id, total) } == .held)
        #expect(try await importer.importMessage(account: "a@x", id: id) { load(id, total) } == .duplicate) // read once
    }
    #expect(try store.entries(in: november).isEmpty) // in no total
    let held = try store.context.fetch(MailSource.allHeld)
    #expect(held.compactMap(\.held?.receipt.amount) == [Decimal(string: "1007.98")!, 5]) // to the cent, through JSON
    #expect(held.first?.held?.from == "no_reply@email.apple.com")
    try await importer.accept(held[0])
    try await importer.accept(held[0]) // a second click adds nothing
    try importer.dismiss(held[1])
    let entries = try store.entries(in: november)
    #expect(entries.map(\.originalAmount) == [Decimal(string: "1007.98")!] && entries.first?.rate == "51.1107")
    #expect(try store.context.fetchCount(MailSource.allHeld) == 0 && store.isProcessed("a@x|no"))
}

@MainActor @Test func aReaderThatCantReadNowLeavesTheMailForNextTime() async throws {
    struct Down: Error {}
    let store = try LedgerStore(inMemory: true)
    let rates = RateBook { _ in nil }
    let down = Importer(store: store, rates: rates, read: { _ in throw Down() })
    await #expect(throws: Down.self) { try await down.importMessage(account: "a@x", id: "m1") { mail("m1") } }
    #expect(try !store.isProcessed("a@x|m1"))
    let up = Importer(store: store, rates: rates)
    #expect(try await up.importMessage(account: "a@x", id: "m1") { mail("m1", text: appleReceiptEN(total: "₺49,99")) } == .added)
}

@MainActor @Test func pendingRatesAreFilledInOnALaterTry() async throws {
    var online = false
    let (store, importer) = try makeImporter { d in
        guard online else { throw URLError(.notConnectedToInternet) }
        return d.day == 27 ? bulletin("27.11.2026") : nil
    }
    _ = try await importer.importMessage(account: "a@x", id: "u1") { mail("u1", text: appleReceiptEN(total: "$10.00")) }
    #expect(try store.entries(in: november).first?.tryKurus == nil)
    #expect(try await importer.resolveRates() == 0) // still offline: stays pending
    online = true
    #expect(try await importer.resolveRates() == 1)
    let entry = try #require(try store.entries(in: november).first)
    #expect(entry.tryKurus != nil && entry.rate != nil && entry.rateDay == "2026-11-27")
}

@MainActor @Test func offlineBorrowsTheNearestKnownRateUntilTheRealOneLoads() async throws {
    var online = true
    let (store, importer) = try makeImporter { d in
        guard online else { throw URLError(.notConnectedToInternet) }
        return [26, 27].contains(d.day) ? bulletin("\(d.day).11.2026") : nil
    }
    _ = try await importer.importMessage(account: "a@x", id: "a") { mail("a", text: appleReceiptEN(day: "27 Nov 2026", total: "$10.00")) }
    online = false
    _ = try await importer.importMessage(account: "a@x", id: "b") { mail("b", text: appleReceiptEN(day: "26 Nov 2026", total: "$20.00")) }
    var b = try #require(try store.entries(in: november).first { $0.sourceKey == "a@x|b" })
    #expect(b.rateDay == "2026-11-27" && b.rateProvisional && b.tryKurus == 102_221) // 20 × 51.1107, borrowed
    online = true
    try await importer.resolveRates()
    b = try #require(try store.entries(in: november).first { $0.sourceKey == "a@x|b" })
    #expect(b.rateDay == "2026-11-26" && !b.rateProvisional)
}

@MainActor @Test func aShopsOwnMailDoesntCountAPaymentTwice() throws {
    let (store, importer) = try makeImporter()
    func add(_ id: String, _ merchant: String, _ amount: String, day: Int, order: String? = nil, undated: Bool = true,
             refund: Bool = false) {
        store.context.insert(LedgerEntry(sourceKey: id, merchant: merchant, category: nil,
                                         day: LocalDay(year: 2026, month: 11, day: day), dayFromMessage: undated,
                                         amount: Decimal(string: amount)!, currency: "TRY", orderID: order, isRefund: refund))
        store.context.insert(MailSource(key: id, outcome: "imported"))
    }
    add("paid", "Acme", "1250.5", day: 3, order: "P1793696400000123456789", undated: false)
    add("order", "ACME STORE", "1250.50", day: 3, order: "#1001")        // the shop's order mail
    add("invoice", "Acme Trading Ltd", "1250.5", day: 11)                 // its invoice, 8 days later
    add("again", "Acme", "1250.5", day: 12, order: "P1794474000000123456789", undated: false) // paid a second time
    add("other", "Elsewhere", "1250.51", day: 4)                          // a kuruş off
    add("dated", "Game", "1250.5", day: 5, order: "MXL000TEST", undated: false) // a receipt with its own date
    add("back", "Acme", "1250.5", day: 6, refund: true)                   // money back
    add("late", "Elsewhere", "1250.5", day: 27)                           // over two weeks after both
    #expect(try importer.dropDuplicates() == 2)
    #expect(try Set(store.entries(in: november).map(\.sourceKey)) == ["paid", "again", "other", "dated", "back", "late"])
    #expect(try store.isProcessed("invoice")) // not imported again on the next scan
    #expect(try importer.dropDuplicates() == 0)
}

@MainActor @Test func aReceiptFileForAGmailPaymentIsDropped() throws {
    let (store, importer) = try makeImporter()
    func add(_ id: String, _ amount: String, day: Int, currency: String = "TRY") {
        store.context.insert(LedgerEntry(sourceKey: id, merchant: "Migros", category: nil,
                                         day: LocalDay(year: 2026, month: 11, day: day), dayFromMessage: false,
                                         amount: Decimal(string: amount)!, currency: currency, orderID: nil, isRefund: false))
        store.context.insert(MailSource(key: id, outcome: "imported"))
    }
    add("a@x|mail", "245.5", day: 10)
    add("file|same", "245.50", day: 12)              // the same payment, posted two days later
    add("file|far", "245.5", day: 20)                // same price, another week: a second purchase
    add("file|cents", "245.51", day: 10)             // a kuruş off
    add("file|usd", "245.5", day: 10, currency: "USD")
    #expect(try importer.dropDuplicates() == 1)
    #expect(try Set(store.entries(in: november).map(\.sourceKey)) == ["a@x|mail", "file|far", "file|cents", "file|usd"])
    #expect(try store.isProcessed("file|same")) // dropping the same file again adds nothing
    add("a@x|twin", "99.99", day: 21)
    add("file|line1", "99.99", day: 21)
    add("file|line2", "99.99", day: 21)               // the statement has it twice, Gmail once
    #expect(try importer.dropDuplicates() == 1)
    #expect(try importer.dropDuplicates() == 0)       // the next sync doesn't take the second one too
}

@MainActor @Test func installmentsCountInsteadOfTheShopsMail() async throws {
    let (store, importer) = try makeImporter()
    let october = LocalDay(year: 2026, month: 10, day: 1), december = LocalDay(year: 2026, month: 12, day: 1)
    func add(_ id: String, _ amount: String, _ day: LocalDay) {
        store.context.insert(LedgerEntry(sourceKey: id, merchant: "H&M", category: nil, day: day, dayFromMessage: true,
                                         amount: Decimal(string: amount)!, currency: "TRY", orderID: nil, isRefund: false))
        store.context.insert(MailSource(key: id, outcome: "imported"))
    }
    func statement(_ lines: String, ocr: [String] = []) async throws {
        _ = try await importer.importStatement(#require(Receipts.statement(lines + "\n01/01/2026 deme -1.00\n02/01/2026 deme -1.00", ocr: ocr)))
    }
    let ordered = october.adding(days: 15)
    add("a@x|order", "1739.92", ordered)
    add("a@x|other", "1741.00", ordered)                  // over a lira off: another purchase
    try await statement("16/10/2026 shop.example 580.02 1/3")
    #expect(try importer.dropDuplicates() == 1)
    #expect(try Set(store.entries(in: october).map(\.originalAmount)) == [Decimal(string: "580.02")!, 1741])
    add("a@x|twin", "1739.92", ordered.adding(days: 1))   // the same basket again, paid otherwise
    try await statement("16/10/2026 shop.example 579.95 2/3")
    #expect(try importer.dropDuplicates() == 0)           // the first purchase has already cancelled its mail
    #expect(try store.entries(in: november).map(\.originalAmount) == [Decimal(string: "579.95")!])
    #expect(try store.isProcessed("a@x|order"))

    // A mail four days before the card's line is the same payment; the nearest match still goes first.
    add("a@x|prime", "69.9", december.adding(days: 1))
    try await statement("06/12/2026 POD UM PRIME 69.90")
    #expect(try importer.dropDuplicates() == 1)

    // Read again, a line gets a better name and never loses letters.
    try await statement("20/12/2026 POD UM PARK 5.00")
    let name = { try store.entries(in: december).first { $0.originalAmount == 5 }?.merchant }
    #expect(try name() == "Pod Um Park")
    try await statement("20/12/2026 POD UM PARK 5.00", ocr: ["PODIUM PARK"])
    #expect(try name() == "Podium Park")
    try await statement("20/12/2026 POD UM PARK 5.00", ocr: ["PODYUM PARK"])
    #expect(try name() == "Podyum Park")
    try await statement("20/12/2026 POD UM PARK 5.00", ocr: ["PODŞUM PARK"])
    for worse in [[], ["PODSUM PARK"]] { try await statement("20/12/2026 POD UM PARK 5.00", ocr: worse) }
    #expect(try name() == "Podşum Park")
}

@MainActor @Test func anAppleStatementLineMatchesItsReceiptWithTheBanksFee() throws {
    let (store, importer) = try makeImporter()
    func add(_ id: String, _ merchant: String, _ amount: String, day: Int, order: String? = nil) {
        store.context.insert(LedgerEntry(sourceKey: id, merchant: merchant, category: nil,
                                         day: LocalDay(year: 2026, month: 11, day: day), dayFromMessage: false,
                                         amount: Decimal(string: amount)!, currency: "TRY", orderID: order, isRefund: false))
        store.context.insert(MailSource(key: id, outcome: "imported"))
    }
    add("a@x|cloud", "iCloud", "169.99", day: 14, order: "MXL094W6BQ")
    add("a@x|game", "Some Game", "199.99", day: 14, order: "MXL094HNHG")
    add("file|s1", "Apple.Com/Bill", "179.65", day: 14)   // iCloud with the fee
    add("file|s2", "Apple.Com/Bill", "199.99", day: 15)   // the game, no fee: exact
    add("file|s3", "Apple.Com/Bill", "230.00", day: 14)   // 15% over anything: not a fee
    add("file|s4", "Cafe", "175.00", day: 14)             // not Apple
    add("file|s5", "Apple Online Store", "172.00", day: 14) // Apple's own store: a purchase of its own
    #expect(try importer.dropDuplicates() == 2)
    #expect(try Set(store.entries(in: november).map(\.sourceKey)) == ["a@x|cloud", "a@x|game", "file|s3", "file|s4", "file|s5"])
    let cloud = try #require(try store.entries(in: november).first { $0.sourceKey == "a@x|cloud" })
    #expect(cloud.originalAmount == Decimal(string: "169.99") && cloud.signedTRY == Decimal(string: "179.65")) // what the card paid
}
