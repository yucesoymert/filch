import AppKit
import FilchCore
import SwiftUI

/// What a month looks like once it leaves the app: plain values, no email addresses or order IDs by default.
struct ExportRow: Identifiable {
    let id: String, day: LocalDay, merchant: String, original: String?, tryText: String

    init(_ e: LedgerEntry) {
        id = e.sourceKey
        day = e.localDay
        merchant = e.merchant
        let sign: Decimal = e.isRefund ? -1 : 1
        original = e.currency == "TRY" ? nil : (e.originalAmount * sign).formatted(.currency(code: e.currency))
        tryText = e.signedTRY.map { $0.formatted(.currency(code: "TRY")) } ?? "rate pending"
    }
}

struct MonthTotal: Equatable {
    let net: Decimal, pending: Int

    init(_ entries: [LedgerEntry]) {
        net = entries.compactMap(\.signedTRY).reduce(0, +)
        pending = entries.filter { $0.tryKurus == nil }.count
    }
}

@MainActor
enum Export {
    /// Filch-YYYY-MM.png (receipt summary) and Filch-YYYY-MM.pdf (A4 report) in the temp folder.
    static func files(month: LocalDay, entries: [LedgerEntry]) -> (png: URL?, pdf: URL?) {
        let rows = entries.map(ExportRow.init), total = MonthTotal(entries)
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent(String(format: "Filch-%04d-%02d", month.year, month.month))
        return (png(ShareReceipt(month: month, rows: rows, total: total), to: base.appendingPathExtension("png")),
                pdf(month: month, rows: rows, total: total, to: base.appendingPathExtension("pdf")))
    }

    private static func png(_ view: some View, to url: URL) -> URL? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let tiff = renderer.nsImage?.tiffRepresentation,
              let data = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
              (try? data.write(to: url)) != nil else { return nil }
        return url
    }

    /// A4 pages, breaking between rows; the table header repeats on every page, the total ends the last one.
    private static func pdf(month: LocalDay, rows: [ExportRow], total: MonthTotal, to url: URL) -> URL? {
        var box = CGRect(origin: .zero, size: ReportPage.a4)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        let pages = stride(from: 0, to: max(rows.count, 1), by: ReportPage.rowsPerPage).map {
            Array(rows[$0..<min($0 + ReportPage.rowsPerPage, rows.count)])
        }
        for (i, chunk) in pages.enumerated() {
            let page = ReportPage(month: month, rows: chunk, total: i == pages.count - 1 ? total : nil,
                                  page: i + 1, pages: pages.count)
            ImageRenderer(content: page).render { _, draw in
                context.beginPDFPage(nil)
                draw(context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return url
    }
}

/// The shared image: always the light paper look, whatever the system appearance.
struct ShareReceipt: View {
    let month: LocalDay, rows: [ExportRow], total: MonthTotal
    private static let maxRows = 12 // longer months belong in the PDF

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(month.date, format: .dateTime.month(.wide).year()).font(.headline)
            Divider()
            ForEach(rows.prefix(Self.maxRows)) { row in
                HStack {
                    Text(row.merchant)
                    Spacer()
                    Text(row.tryText).monospacedDigit()
                }
            }
            if rows.count > Self.maxRows {
                Text("+ \(rows.count - Self.maxRows) more").foregroundStyle(.secondary)
            }
            if rows.isEmpty { Text("No payments.").foregroundStyle(.secondary) }
            Divider()
            HStack {
                Text("Total").bold()
                Spacer()
                Text(total.net, format: .currency(code: "TRY")).bold().monospacedDigit()
            }
        }
        .padding(20)
        .padding(.bottom, ReceiptShape.tooth)
        .frame(width: 320)
        .background(ReceiptShape().fill(Color(hex: 0xFCF7F3)))
        .foregroundStyle(.black)
        .environment(\.colorScheme, .light)
    }
}

struct ReportPage: View {
    static let a4 = CGSize(width: 595, height: 842), rowsPerPage = 32
    let month: LocalDay, rows: [ExportRow], total: MonthTotal?, page: Int, pages: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(month.date, format: .dateTime.month(.wide).year()).font(.system(size: 22, weight: .bold))
                Spacer()
                Text("Filch · page \(page) of \(pages)").font(.system(size: 9)).foregroundStyle(.secondary)
            }
            .padding(.bottom, 18)
            row("Date", "Merchant", "Original", "TRY").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            Divider().padding(.vertical, 4)
            ForEach(rows) { r in
                row(r.day.date.formatted(.dateTime.day().month(.abbreviated)), r.merchant, r.original ?? "", r.tryText)
                    .font(.system(size: 10)).padding(.vertical, 3.5)
            }
            if let total {
                Divider().padding(.vertical, 6)
                row("", "Total", "", total.net.formatted(.currency(code: "TRY"))).font(.system(size: 11, weight: .bold))
                Spacer()
                Text(total.pending > 0 ? "\(total.pending) payment(s) wait for an exchange rate and aren't in the total. " : "")
                    + Text("TRY values use the TCMB indicative selling rate of each payment day (the previous business day on weekends and holidays).")
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 8))
        .padding(48)
        .frame(width: Self.a4.width, height: Self.a4.height, alignment: .topLeading)
        .background(.white)
        .foregroundStyle(.black)
        .environment(\.colorScheme, .light)
    }

    private func row(_ date: String, _ merchant: String, _ original: String, _ amount: String) -> some View {
        HStack {
            Text(date).frame(width: 60, alignment: .leading)
            Text(merchant).frame(maxWidth: .infinity, alignment: .leading)
            Text(original).frame(width: 100, alignment: .trailing)
            Text(amount).frame(width: 110, alignment: .trailing)
        }
        .monospacedDigit()
    }
}
