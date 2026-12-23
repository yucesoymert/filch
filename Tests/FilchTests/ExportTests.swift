import FilchCore
import Foundation
import PDFKit
import Testing
@testable import Filch

@MainActor @Test func pdfPaginatesAndLeavesPrivateFieldsOut() throws {
    let store = try LedgerStore(inMemory: true)
    for i in 1...40 { // 40 rows → 2 pages of 32
        let e = LedgerEntry(sourceKey: "someone@example.com|m\(i)", merchant: "Shop \(i)", category: nil,
                            day: LocalDay(year: 2026, month: 11, day: i % 28 + 1), dayFromMessage: false,
                            amount: Decimal(string: "9.99")!, currency: "USD", orderID: "MTX12AB34C", isRefund: false)
        if i != 7 { e.tryKurus = 51060 } // entry 7 waits for a rate
        store.context.insert(e)
    }
    let entries = try store.entries(in: LocalDay(year: 2026, month: 11, day: 1))
    func file(_ format: Export.Format, closing: Int = LocalDay.calendarMonths) -> URL? {
        Export.file(format, month: LocalDay(year: 2026, month: 11, day: 1), closing: closing, entries: entries)
    }

    let pdf = try #require(file(.pdf).flatMap(PDFDocument.init(url:)))
    #expect(pdf.pageCount == 2)
    let text = pdf.string ?? ""
    #expect(text.contains("Merchant"))                                    // selectable text
    #expect(pdf.page(at: 1)?.string?.contains("Merchant") == true)        // header repeats on page 2
    #expect(pdf.page(at: 1)?.string?.contains("Total") == true)           // total only at the end
    #expect(pdf.page(at: 0)?.string?.contains("Total") == false)
    #expect(text.contains("rate pending") && text.contains("1 payment(s) wait"))
    #expect(!text.contains("someone@example.com") && !text.contains("MTX12AB34C"))
    #expect(file(.pdf)?.lastPathComponent == "Filch-2026-11.pdf")
    #expect(file(.pdf, closing: 13)?.lastPathComponent == "Filch-2026-10-14_2026-11-13.pdf") // a card period, by its days

    let png = try #require(file(.png).flatMap { NSImage(contentsOf: $0) })
    #expect(png.representations.first?.pixelsWide == 640)                // 320 pt at 2×
}
