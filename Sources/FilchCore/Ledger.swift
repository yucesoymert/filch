import Foundation
import SwiftData

// The local ledger. Versioned from V1 so later schema changes migrate instead of wiping data.

public enum SchemaV1: VersionedSchema {
    public static var versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] { [LedgerEntry.self, MailSource.self] }

    @Model public final class LedgerEntry {
        /// "<account>|<gmail message id>" for imports, "manual|<uuid>" for hand entries: the dedup key.
        @Attribute(.unique) public var sourceKey: String
        public var merchant: String
        public var category: String?
        public var day: String               // LocalDay key "2026-11-27", sortable and range-queryable
        public var dayFromMessage: Bool      // low confidence: no date in the document, used the mail's date
        public var amount: String            // exact Decimal in the original currency, always positive
        public var currency: String          // ISO 4217
        public var tryKurus: Int64?          // TRY value in kuruş; nil = rate pending
        public var rate: String?             // TRY per 1 unit used, for audit
        public var rateDay: String?          // TCMB bulletin day the rate came from
        public var rateProvisional: Bool     // today's bulletin wasn't out yet; re-resolve later
        public var orderID: String?
        public var isRefund: Bool
        public var createdAt: Date

        public init(sourceKey: String, merchant: String, category: String?, day: LocalDay, dayFromMessage: Bool,
                    amount: Decimal, currency: String, orderID: String?, isRefund: Bool) {
            self.sourceKey = sourceKey
            self.merchant = merchant
            self.category = category
            self.day = day.description
            self.dayFromMessage = dayFromMessage
            self.amount = amount.description
            self.currency = currency
            self.orderID = orderID
            self.isRefund = isRefund
            self.rateProvisional = false
            self.createdAt = Date()
        }

        public var localDay: LocalDay { LocalDay(key: day)! }

        public var originalAmount: Decimal { Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }

        /// Signed TRY value (refunds negative); nil while the rate is pending.
        public var signedTRY: Decimal? {
            tryKurus.map { Decimal($0) / 100 * (isRefund ? -1 : 1) }
        }
    }

    /// Every mail looked at, receipt or not, so rescans skip it without fetching the body again.
    @Model public final class MailSource {
        @Attribute(.unique) public var key: String
        public var outcome: String           // "imported" | "unparsed" | "duplicate" (of another mail's payment)
                                             // | "duplicate:<mail key>" (a receipt file's line Gmail already has)
                                             // | "duplicate:<purchase>" (a mail whose installments a statement has)
                                             // | "held:<HeldReceipt>" (waits for the user) | "dismissed" (by the user)
        public var parserVersion: Int
        public var processedAt: Date

        public init(key: String, outcome: String) {
            self.key = key
            self.outcome = outcome
            self.parserVersion = Receipts.parserVersion
            self.processedAt = Date()
        }
    }
}

public typealias LedgerEntry = SchemaV1.LedgerEntry
public typealias MailSource = SchemaV1.MailSource

/// A receipt whose sender Gmail couldn't confirm. Anyone can write a mail that looks like one, so it stays out of the
/// ledger until the user adds it. Lives in its MailSource's outcome and goes once the user decides.
public struct HeldReceipt: Codable, Equatable, Sendable {
    public let receipt: ParsedReceipt
    public let from: String // the address it claims
    let mailDay: LocalDay
    public var day: LocalDay { receipt.day ?? mailDay }

    static let prefix = "held:"
    var outcome: String { Self.prefix + String(decoding: (try? JSONEncoder().encode(self)) ?? Data(), as: UTF8.self) }
}

extension MailSource {
    public var held: HeldReceipt? {
        guard outcome.hasPrefix(HeldReceipt.prefix) else { return nil }
        return try? JSONDecoder().decode(HeldReceipt.self, from: Data(outcome.dropFirst(HeldReceipt.prefix.count).utf8))
    }

    public static var allHeld: FetchDescriptor<MailSource> {
        FetchDescriptor(predicate: #Predicate { $0.outcome.starts(with: "held:") }, sortBy: [SortDescriptor(\.processedAt)])
    }
}

/// A month's payments to one store, as one line. A receipt shared by several stores ("Zed+ + Maps") is a store of
/// its own here: counted under each, the lines would add up to more than the month.
public struct StoreGroup: Identifiable, Equatable {
    public let id: String
    public let merchant: String // as its first entry spells it
    public let count: Int
    public let net: Decimal?    // refunds subtracted, pending ones left out; nil = every rate is still pending
    public let pending: Int

    /// Largest sum first; stores without a sum yet come last.
    public static func of(_ entries: [LedgerEntry]) -> [StoreGroup] {
        Dictionary(grouping: entries) { CategoryRules.name($0.merchant) }.map { id, own in
            let known = own.compactMap(\.signedTRY)
            return StoreGroup(id: id, merchant: own[0].merchant, count: own.count,
                              net: known.isEmpty ? nil : known.reduce(0, +), pending: own.count - known.count)
        }
        .sorted { a, b in
            if a.net == b.net { return a.id < b.id }
            guard let x = a.net, let y = b.net else { return a.net != nil }
            return x > y
        }
    }
}

public enum LedgerMigrations: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}

@MainActor
public final class LedgerStore {
    public let container: ModelContainer
    public var context: ModelContext { container.mainContext }

    /// On disk at Application Support/Filch/Ledger.store (in the app: inside its sandbox container), or in memory for tests.
    public init(inMemory: Bool = false) throws {
        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration(isStoredInMemoryOnly: true)
        } else {
            let dir = URL.applicationSupportDirectory.appendingPathComponent("Filch", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            config = ModelConfiguration(url: dir.appendingPathComponent("Ledger.store"))
        }
        container = try ModelContainer(for: Schema(versionedSchema: SchemaV1.self),
                                       migrationPlan: LedgerMigrations.self, configurations: config)
    }

    /// Done with this mail? An "unparsed" mark from an older parser is dropped so a newer parser gets a try.
    public func isProcessed(_ key: String) throws -> Bool {
        guard let source = try context.fetch(FetchDescriptor<MailSource>(predicate: #Predicate { $0.key == key })).first
        else { return false }
        guard source.outcome == "unparsed", source.parserVersion < Receipts.parserVersion else { return true }
        context.delete(source)
        try context.save()
        return false
    }

    /// Entries whose day falls in the period `month` (see `LocalDay.period`), newest first.
    public func entries(in month: LocalDay, closing: Int = LocalDay.calendarMonths) throws -> [LedgerEntry] {
        try context.fetch(Self.monthDescriptor(month, closing: closing))
    }

    public static func monthDescriptor(_ month: LocalDay, closing: Int) -> FetchDescriptor<LedgerEntry> {
        let days = month.periodDays(closing: closing)
        let from = days.lowerBound.description, to = days.upperBound.description
        return FetchDescriptor(predicate: #Predicate { $0.day >= from && $0.day < to },
                               sortBy: [SortDescriptor(\.day, order: .reverse), SortDescriptor(\.createdAt, order: .reverse)])
    }
}

/// TCMB lookups for an import run, one download per bulletin day.
@MainActor
public final class RateBook {
    private var bulletins: [LocalDay: Data?] = [:]
    private let fetch: (LocalDay) async throws -> Data?

    public init(fetch: @escaping (LocalDay) async throws -> Data? = TCMB.fetchArchive) { self.fetch = fetch }

    public func resolve(_ currency: String, on day: LocalDay) async throws -> TCMB.Resolved? {
        try await TCMB.resolve(currency, on: day) { d in
            if let cached = bulletins[d] { return cached }
            let data = try await fetch(d)
            // Today's missing bulletin may still be published at 15:30: don't remember that gap.
            if data != nil || d < LocalDay(Date()) { bulletins[d] = .some(data) }
            return data
        }
    }
}

/// Mail → receipt → ledger entry. One entry per source message, ever.
@MainActor
public final class Importer {
    public enum Outcome: Equatable { case added, duplicate, unparsed, held }
    /// The "account" of receipt files the user adds by hand; their id is the file's hash.
    public static let fileAccount = "file"

    private let store: LedgerStore
    private let rates: RateBook
    private let today: () -> LocalDay
    private let read: (MailMessage) async throws -> ParsedReceipt? // throws = can't read now, retry later

    public init(store: LedgerStore, rates: RateBook, today: @escaping () -> LocalDay = { LocalDay(Date()) },
                read: @escaping (MailMessage) async throws -> ParsedReceipt? = { Receipts.parse($0) }) {
        self.read = read
        (self.store, self.rates, self.today) = (store, rates, today)
    }

    /// `load` runs only for messages not seen before, so rescans cost one list call and no body downloads.
    public func importMessage(account: String, id: String,
                              load: () async throws -> MailMessage) async throws -> Outcome {
        let key = "\(account)|\(id)"
        if try store.isProcessed(key) { return .duplicate }
        let message = try await load()
        guard let receipt = try await read(message) else {
            store.context.insert(MailSource(key: key, outcome: "unparsed"))
            try store.context.save()
            return .unparsed
        }
        let read = HeldReceipt(receipt: receipt, from: message.fromAddress, mailDay: LocalDay(message.date))
        guard message.isVerified else {
            store.context.insert(MailSource(key: key, outcome: read.outcome))
            try store.context.save()
            return .held
        }
        let entry = await entry(for: read, key: key)
        store.context.insert(entry)
        store.context.insert(MailSource(key: key, outcome: "imported"))
        try store.context.save() // entry and source land together, or neither does
        return .added
    }

    private func entry(for read: HeldReceipt, key: String) async -> LedgerEntry {
        let receipt = read.receipt
        let entry = LedgerEntry(sourceKey: key, merchant: receipt.merchant, category: receipt.category, day: read.day,
                                dayFromMessage: receipt.day == nil, amount: receipt.amount,
                                currency: receipt.currency, orderID: receipt.orderID, isRefund: receipt.isRefund)
        await applyRate(to: entry, day: read.day, amount: receipt.amount)
        return entry
    }

    /// The user says a held receipt is real: it becomes a payment like any other.
    public func accept(_ source: MailSource) async throws {
        guard let held = source.held else { return }
        let entry = await entry(for: held, key: source.key)
        guard source.held != nil else { return } // clicked twice while the rate loaded
        store.context.insert(entry)
        source.outcome = "imported"
        try store.context.save()
    }

    /// The user says it isn't: forgotten, and its mail isn't read again.
    public func dismiss(_ source: MailSource) throws {
        source.outcome = "dismissed"
        try store.context.save()
    }

    /// Adds a card statement's purchases, each once ever: a line already in the ledger from any export of the
    /// statement is skipped, but its name is read again: text recognition can fail one day and work the next.
    /// Returns how many were new. `dropDuplicates` then removes the ones Gmail already has.
    public func importStatement(_ lines: [Receipts.StatementLine]) async throws -> Int {
        var added = 0
        for line in lines {
            let key = "\(Self.fileAccount)|statement|\(line.key)"
            if try store.isProcessed(key) {
                let known = try store.context.fetch(FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.sourceKey == key })).first
                // Never for a name with letters missing, or with an S where the known one has its Ş.
                let letters = { (name: String) in
                    Receipts.statementName(name, ocr: []).filter(\.isLetter).reduce(0) { $0 + ($1.isASCII ? 1 : 2) }
                }
                if let known, known.merchant != line.merchant, letters(line.merchant) >= letters(known.merchant) {
                    known.merchant = line.merchant
                }
                continue
            }
            let entry = LedgerEntry(sourceKey: key, merchant: line.merchant, category: nil, day: line.day, dayFromMessage: false,
                                    amount: line.amount, currency: line.currency, orderID: nil, isRefund: line.isRefund)
            await applyRate(to: entry, day: line.day, amount: line.amount)
            store.context.insert(entry)
            store.context.insert(MailSource(key: key, outcome: "imported"))
            added += 1
        }
        try store.context.save() // the whole statement lands, or none of it
        return added
    }

    /// Retries rates still pending (the download failed) or provisional (today's bulletin wasn't out yet).
    /// An entry whose download fails again stays as it is, for the next try. Returns how many got a rate.
    @discardableResult public func resolveRates() async throws -> Int {
        let open = try store.context.fetch(FetchDescriptor<LedgerEntry>(
            predicate: #Predicate { $0.tryKurus == nil || $0.rateProvisional }))
        for entry in open { await applyRate(to: entry, day: entry.localDay, amount: entry.originalAmount) }
        try store.context.save()
        return open.filter { $0.tryKurus != nil && !$0.rateProvisional }.count
    }

    /// One payment can send two kinds of mail: the payment provider's receipt ("P" and a timestamp for a number) and
    /// the shop's own order mail or invoice, often under its company name and days later. Keeps the provider's, which
    /// has the day the money left, and drops the shop's; its mail is marked "duplicate", so it isn't imported again.
    /// Narrow on purpose, a real payment must never go: same amount to the kuruş, the shop's mail states no date of
    /// its own and came within two weeks. ponytail: a dated invoice, or two mails without a provider's receipt, still
    /// count twice; those need the review queue (phase 3). Returns how many were dropped.
    @discardableResult public func dropDuplicates() throws -> Int {
        let paid = try store.context.fetch(FetchDescriptor<LedgerEntry>(predicate: #Predicate { !$0.isRefund }))
        let isProviders = { (e: LedgerEntry) in e.orderID?.range(of: #"^P\d{13}"#, options: .regularExpression) != nil }
        let receipts = paid.filter(isProviders)
        // Days are compared first everywhere below: cheap strings that rule out nearly every pair before an amount is parsed.
        let around = { (e: LedgerEntry, before: Int, after: Int) in
            e.localDay.adding(days: before).description...e.localDay.adding(days: after).description
        }
        var copies = paid.filter { mail in
            guard mail.dayFromMessage, !isProviders(mail) else { return false }
            let days = around(mail, -14, 1), amount = mail.originalAmount // order mails can beat midnight
            return receipts.contains { days.contains($0.day) && $0.currency == mail.currency && $0.originalAmount == amount }
        }
        // A receipt file the user added for a payment Gmail also has: the mail's entry stays, whichever came first.
        // ponytail: same currency only; a bank's TRY receipt of a dollar payment still counts twice (needs a review step).
        // One mail cancels one file line: five 199.99 charges on a statement and two such receipts in Gmail keep three.
        let isFile = { (e: LedgerEntry) in e.sourceKey.hasPrefix(Self.fileAccount + "|") }
        // A dropped line remembers its mail ("duplicate:<mail key>"), so the mail can't cancel another line next time.
        let paired = Set(try store.context.fetch(FetchDescriptor<MailSource>(predicate: #Predicate { $0.outcome.starts(with: "duplicate:") }))
            .map { $0.outcome.dropFirst("duplicate:".count) })
        var mails = paid.filter { !isFile($0) && !paired.contains(Substring($0.sourceKey)) && !copies.contains($0) }
        var outcome: [String: String] = [:]
        // A shop mails the whole price of a purchase the card pays in installments. Those count, each in its own month,
        // so the mail goes: one mail per purchase, whichever of its installments comes first.
        var settled = Set(paired.map(String.init))
        for line in paid {
            guard let buy = Self.installments(line), !settled.contains(buy.id) else { continue }
            let days = buy.day.adding(days: -5).description...buy.day.adding(days: 5).description
            let whole = line.originalAmount * Decimal(buy.count), rounding = Decimal(buy.count) / 10 // 580.02, then 579.95
            guard let i = mails.firstIndex(where: {
                days.contains($0.day) && $0.currency == line.currency && abs($0.originalAmount - whole) <= rounding
            }) else { continue }
            let mail = mails.remove(at: i)
            outcome[mail.sourceKey] = "duplicate:" + buy.id
            settled.insert(buy.id)
            copies.append(mail)
        }
        // Apple's TRY receipts reach the card statement about 5.5% higher ("APPLE.COM/BILL" 179.65 for a 169.99
        // receipt): an App Store line also matches an Apple receipt (order "MXL…") it exceeds by up to 8%. Exact
        // matches pair first, so a fee match never takes the mail an exact line needed.
        let isAppleMail = { (m: LedgerEntry) in m.orderID?.range(of: #"^M[A-Z0-9]{9}$"#, options: .regularExpression) != nil }
        let exact = { (file: LedgerEntry, m: LedgerEntry) in m.originalAmount == file.originalAmount }
        let withFee = { (file: LedgerEntry, m: LedgerEntry) in
            file.merchant.localizedCaseInsensitiveContains("apple.com/bill") && isAppleMail(m) // not Apple's own stores
                && file.originalAmount >= m.originalAmount && file.originalAmount <= m.originalAmount * Decimal(string: "1.08")!
        }
        // A card payment can post days later. The nearest matches go first, so a wide one never takes their mail.
        for (same, reach) in [(exact, 3), (withFee, 3), (exact, 5)] {
            for file in paid where isFile(file) && !copies.contains(file) {
                let days = around(file, -reach, reach)
                guard let i = mails.firstIndex(where: { days.contains($0.day) && $0.currency == file.currency && same(file, $0) })
                else { continue }
                let mail = mails.remove(at: i)
                outcome[file.sourceKey] = "duplicate:" + mail.sourceKey
                copies.append(file)
                // The card's amount is what was paid: the mail keeps its name and receipt amount, and counts the charge.
                if file.currency == "TRY", file.originalAmount != mail.originalAmount { mail.tryKurus = Self.kurus(file.originalAmount) }
            }
        }
        for copy in copies {
            let key = copy.sourceKey
            try store.context.fetch(FetchDescriptor<MailSource>(predicate: #Predicate { $0.key == key }))
                .forEach { $0.outcome = outcome[key] ?? "duplicate" }
            store.context.delete(copy)
        }
        try store.context.save()
        return copies.count
    }

    /// The purchase a statement's installment line is part of, the same for all its lines; nil for any other entry.
    /// Read from the line's key: "file|statement|<purchase day>|<name>|<amount>|<currency>|2/3|<n>".
    private static func installments(_ e: LedgerEntry) -> (id: String, day: LocalDay, count: Int)? {
        let f = e.sourceKey.components(separatedBy: "|"), n = f.count
        guard n >= 8, f[0] == fileAccount, f[1] == "statement", let day = LocalDay(key: f[2]),
              let count = f[n - 2].split(separator: "/").last.flatMap({ Int($0) }), count > 1 else { return nil }
        return ("\(f[0])|\(f[1])|\(f[2])|\(f[3..<(n - 4)].joined(separator: "|"))|\(count)|\(f[n - 1])", day, count)
    }

    /// TRY needs no rate. Foreign currency gets the TCMB rate of the payment day; on a network error the
    /// entry is still saved with the rate pending, never with a guessed rate.
    func applyRate(to entry: LedgerEntry, day: LocalDay, amount: Decimal) async {
        if entry.currency == "TRY" {
            entry.tryKurus = Self.kurus(amount)
            return
        }
        guard let resolved = try? await rates.resolve(entry.currency, on: day) else { return useNearestRate(entry, day) }
        entry.tryKurus = Self.kurus(Money.tryValue(amount, rate: resolved.rate))
        entry.rate = resolved.rate.description
        entry.rateDay = resolved.effectiveDay.description
        entry.rateProvisional = day == today() && resolved.effectiveDay < day
    }

    /// No rate for the day (TCMB unreachable): borrow the exact rate of the nearest day already in the ledger,
    /// marked provisional so `resolveRates` swaps in the right one later. Nothing nearby → stays pending.
    /// ponytail: loads every exact entry of that currency; a few thousand rows at most, index it if that grows.
    private func useNearestRate(_ entry: LedgerEntry, _ day: LocalDay) {
        let code = entry.currency
        let known = (try? store.context.fetch(FetchDescriptor<LedgerEntry>(
            predicate: #Predicate { $0.currency == code && $0.rate != nil && !$0.rateProvisional }))) ?? []
        let distance = { (e: LedgerEntry) in abs(LocalDay(key: e.rateDay ?? "")?.start().timeIntervalSince(day.start()) ?? .infinity) }
        guard let nearest = known.min(by: { distance($0) < distance($1) }), let rate = nearest.rate,
              let value = Decimal(string: rate, locale: Locale(identifier: "en_US_POSIX")) else { return }
        entry.tryKurus = Self.kurus(Money.tryValue(entry.originalAmount, rate: value))
        entry.rate = rate
        entry.rateDay = nearest.rateDay
        entry.rateProvisional = true
    }

    public static func kurus(_ value: Decimal) -> Int64 {
        (Money.round(value, scale: 2) * 100 as NSDecimalNumber).int64Value
    }
}
