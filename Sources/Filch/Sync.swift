import FilchCore
import Foundation
import os

/// Runs Gmail imports into the ledger. Phase 2: one month at a time, on demand (refresh, after connecting).
@MainActor
final class Sync: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var lastScan = UserDefaults.standard.object(forKey: "sync.lastScan") as? Date
    @Published private(set) var problem: String?
    /// The month (its first day) being scanned right now.
    @Published private(set) var current: LocalDay?
    /// Months ("YYYY-MM-01") scanned to the end at least once; the panel animates a month's first scan.
    @Published private(set) var scanned = Set(UserDefaults.standard.stringArray(forKey: "sync.scannedMonths") ?? [])

    private let gmail: GmailConnection
    private let importer: Importer

    init(store: LedgerStore, gmail: GmailConnection) {
        self.gmail = gmail
        importer = Importer(store: store, rates: RateBook(), read: Reader.read)
    }

    private var queue: Task<Void, Never>?
    private var inFlight: [String: Task<Void, Never>] = [:]
    private let log = Logger(subsystem: "com.yucesoymert.filch", category: "sync")

    /// Imports receipts that arrived during `month` (Istanbul days). Mail seen before is skipped without
    /// downloading it, so running this again is cheap. Scans run one after another; asking for a month that is
    /// already queued or running joins that scan. The scan is a Task owned by Sync, so closing the panel
    /// (which re-runs the panel's tasks when it reopens) neither stops nor repeats it.
    func importMonth(_ month: LocalDay) async {
        let key = month.monthStart.description
        if let running = inFlight[key] { return await running.value }
        let previous = queue
        let task = Task {
            await previous?.value
            await run(month.monthStart)
            inFlight[key] = nil
        }
        inFlight[key] = task
        queue = task
        await task.value
    }

    private func run(_ month: LocalDay) async {
        guard let account = gmail.email else { return }
        log.notice("scan start \(String(month.description.prefix(7)), privacy: .public)")
        running = true
        current = month
        defer { running = false; current = nil }
        let after = Int(month.monthStart.start().timeIntervalSince1970)
        let before = Int(month.nextMonthStart.start().timeIntervalSince1970)
        do {
            for id in try await gmail.messageIDs(matching: "\(Receipts.gmailQuery) after:\(after) before:\(before)") {
                _ = try await importer.importMessage(account: account, id: id) { try await self.gmail.message(id) }
            }
            lastScan = Date()
            UserDefaults.standard.set(lastScan, forKey: "sync.lastScan")
            scanned.insert(month.monthStart.description)
            UserDefaults.standard.set(Array(scanned), forKey: "sync.scannedMonths")
            problem = nil
        } catch {
            problem = error.localizedDescription // everything imported before the error is already saved
        }
        _ = try? importer.dropDuplicates() // any month: an invoice can come weeks after its payment
        _ = try? await importer.resolveRates() // any month: rates that couldn't be fetched before
    }
}
