import CryptoKit
import FilchCore
import Foundation
import os
import PDFKit
import SwiftData
import Vision

/// Runs Gmail imports into the ledger. Phase 2: one month at a time, on demand (refresh, after connecting).
@MainActor
final class Sync: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var lastScan = UserDefaults.standard.object(forKey: "sync.lastScan") as? Date
    @Published private(set) var problem: String?
    /// The details window's PDF picker. The panel's button opens it from outside.
    @Published var choosingReceipt = false
    /// The month (its first day) being scanned right now.
    @Published private(set) var current: LocalDay?
    /// Months ("YYYY-MM-01") scanned to the end at least once; the panel animates a month's first scan.
    @Published private(set) var scanned = Set(UserDefaults.standard.stringArray(forKey: "sync.scannedMonths") ?? [])

    private let gmail: GmailConnection
    private let own: LedgerStore
    private lazy var sample = try? Sample.ledger() // kept once made: views may still draw its payments while they leave
    /// The ledger on screen: the user's own, or the sample.
    @Published private(set) var store: LedgerStore
    private var importer: Importer
    private var adding = 0 // PDFs being read into the ledger

    init(store: LedgerStore, gmail: GmailConnection) {
        self.gmail = gmail
        (own, self.store) = (store, store)
        importer = Importer(store: store, rates: RateBook(), read: Reader.read)
    }

    var isSample: Bool { store !== own }

    /// Shows made-up payments in place of the user's, or goes back. The user's ledger isn't touched meanwhile, and Gmail
    /// isn't scanned. Not while something is on its way into the ledger: it would land in the wrong one.
    func showSample(_ show: Bool) {
        guard show != isSample, !running, adding == 0, let next = show ? sample : own else { return }
        importer = Importer(store: next, rates: RateBook(), read: Reader.read)
        store = next
        if !show { Sample.forgetRules() }
    }

    private var queue: Task<Void, Never>?
    private var inFlight: [String: Task<Void, Never>] = [:]
    private let log = Logger(subsystem: "com.yucesoymert.filch", category: "sync")

    /// True at launch and after new payments: the check compares the whole ledger, so a scan that found nothing skips it.
    private var mayHaveDuplicates = true

    /// Imports receipts that arrived during the period `month` (Istanbul days, see `LocalDay.period`). Mail seen before
    /// is skipped without downloading it, so running this again is cheap. Scans run one after another; asking for a
    /// month that is already queued or running joins that scan. The scan is a Task owned by Sync, so closing the panel
    /// (which re-runs the panel's tasks when it reopens) neither stops nor repeats it.
    func importMonth(_ month: LocalDay) async {
        let closing = Closing.day, key = "\(month)|\(closing)"
        if let running = inFlight[key] { return await running.value }
        let previous = queue
        let task = Task {
            await previous?.value
            await run(month, closing: closing)
            inFlight[key] = nil
        }
        inFlight[key] = task
        queue = task
        await task.value
    }

    private func run(_ month: LocalDay, closing: Int) async {
        guard !isSample else { return }
        defer { // any month, with or without Gmail: an invoice can come weeks after its payment, and statement lines
            // added earlier still meet the receipts they duplicate
            if mayHaveDuplicates, (try? importer.dropDuplicates()) != nil { mayHaveDuplicates = false }
        }
        guard let account = gmail.email else { return }
        log.notice("scan start \(String(month.description.prefix(7)), privacy: .public)")
        running = true
        current = month
        defer { running = false; current = nil }
        let days = month.periodDays(closing: closing)
        let after = Int(days.lowerBound.start().timeIntervalSince1970), before = Int(days.upperBound.start().timeIntervalSince1970)
        do {
            for id in try await gmail.messageIDs(matching: "\(Receipts.gmailQuery) after:\(after) before:\(before)") {
                let outcome = try await importer.importMessage(account: account, id: id) { try await self.gmail.message(id) }
                if outcome == .added { mayHaveDuplicates = true }
            }
            lastScan = Date()
            UserDefaults.standard.set(lastScan, forKey: "sync.lastScan")
            scanned.insert(month.description)
            UserDefaults.standard.set(Array(scanned), forKey: "sync.scannedMonths")
            problem = nil
        } catch {
            problem = error.localizedDescription // everything imported before the error is already saved
        }
        _ = try? await importer.resolveRates() // any month: rates that couldn't be fetched before
    }

    /// The user's answer about a receipt from a sender Gmail couldn't confirm.
    func decide(_ source: MailSource, add: Bool) async {
        if add {
            try? await importer.accept(source)
            _ = try? importer.dropDuplicates()
        } else {
            try? importer.dismiss(source)
        }
    }

    /// Reads a PDF receipt (a bank's dekont) with the same reader as mail and adds its payment. The file's hash
    /// is its id, so adding it twice adds nothing; a payment Gmail already has is dropped. Returns what happened,
    /// in words for the user. The file itself isn't kept.
    func addReceipt(_ url: URL) async -> String {
        showSample(false) // a real receipt belongs in the user's own ledger
        adding += 1
        defer { adding -= 1 }
        let name = url.lastPathComponent
        // Off the main thread: opening the first PDF takes a quarter of a second, and the mark would stand still.
        let pdf = await Task.detached(priority: .userInitiated) { () -> (data: Data, text: String?, made: Date?)? in
            guard let data = try? Data(contentsOf: url), let pdf = PDFDocument(data: data) else { return nil }
            return (data, pdf.string, pdf.documentAttributes?[PDFDocumentAttribute.creationDateAttribute] as? Date)
        }.value
        guard let pdf else { return "\(name) isn't a PDF Filch can open." }
        guard let text = pdf.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "\(name) has no text to read. Is it a scan or a photo?" // ponytail: Vision OCR when scans matter
        }
        if Receipts.statement(text) != nil, let lines = Receipts.statement(text, ocr: await Self.ocr(pdf.data)) {
            return await addStatement(lines, name: name)
        }
        let id = SHA256.hash(data: pdf.data).map { String(format: "%02x", $0) }.joined()
        let key = "\(Importer.fileAccount)|\(id)"
        let message = MailMessage(id: id, from: "", subject: name, date: pdf.made ?? Date(), text: text)
        let fresh: Bool
        do { fresh = try await importer.importMessage(account: Importer.fileAccount, id: id) { message } != .duplicate } catch {
            return error.localizedDescription
        }
        _ = try? importer.dropDuplicates()
        _ = try? await importer.resolveRates()
        let outcome = try? store.context.fetch(FetchDescriptor<MailSource>(predicate: #Predicate { $0.key == key })).first?.outcome
        switch outcome {
        case "imported":
            guard fresh else { return "\(name) was added before." }
            let entry = try? store.context.fetch(FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.sourceKey == key })).first
            return entry.map { "Added \($0.merchant), \($0.amount) \($0.currency) on \($0.localDay.date.formatted(date: .abbreviated, time: .omitted))." }
                ?? "Added."
        case let o? where o.hasPrefix("duplicate"): return "Not added: Gmail already has this payment."
        default: return "Filch couldn't find a payment in \(name)."
        }
    }

    /// Every text line OCR reads on the PDF's pages, on device. Only fills letters a statement's PDF text lost.
    /// The accurate OCR can hang for a minute and then fail (macOS 27.0.1 couldn't load its model). After 10 s the fast
    /// one's text is used, which knows no Turkish; it runs first, because it can't while the other hangs.
    private nonisolated static func ocr(_ data: Data) async -> [String] {
        let fast = await Task.detached(priority: .userInitiated) { (try? ocr(data, .fast)) ?? [] }.value
        let (first, done) = AsyncStream<[String]?>.makeStream()
        Task.detached(priority: .userInitiated) { done.yield(try? ocr(data, .accurate)) }
        Task.detached { try? await Task.sleep(for: .seconds(10)); done.yield(nil) }
        for await lines in first { return lines ?? fast }
        return fast
    }

    private nonisolated static func ocr(_ data: Data, _ level: VNRequestTextRecognitionLevel) throws -> [String] {
        guard let pdf = PDFDocument(data: data) else { return [] }
        return try (0..<pdf.pageCount).flatMap { i -> [String] in
            guard let page = pdf.page(at: i) else { return [] }
            let size = page.bounds(for: .mediaBox).size
            let image = page.thumbnail(of: CGSize(width: size.width * 3, height: size.height * 3), for: .mediaBox)
            guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = level
            if level == .accurate { request.recognitionLanguages = ["tr-TR", "en-US"] }
            request.usesLanguageCorrection = false // names, not words: don't "fix" them
            try VNImageRequestHandler(cgImage: cg).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        }
    }

    private func addStatement(_ lines: [Receipts.StatementLine], name: String) async -> String {
        let keys = lines.map { "\(Importer.fileAccount)|statement|\($0.key)" }
        let count = { (try? self.store.context.fetchCount(FetchDescriptor<LedgerEntry>(predicate: #Predicate { keys.contains($0.sourceKey) }))) ?? 0 }
        let before = count()
        let new: Int
        do { new = try await importer.importStatement(lines) } catch { return error.localizedDescription }
        _ = try? importer.dropDuplicates()
        _ = try? await importer.resolveRates()
        guard new > 0 else { return "\(name): every purchase on it was added before." }
        let inGmail = max(0, new - (count() - before)) // new lines dropDuplicates took out again
        return "\(name): added \(new - inGmail) purchases" + (inGmail > 0 ? ", left out \(inGmail) that Gmail already has." : ".")
    }
}
