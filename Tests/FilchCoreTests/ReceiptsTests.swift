import Foundation
import Testing
@testable import FilchCore

@Test(arguments: [
    ("₺1.007,98", "1007.98", "TRY"), ("1.007,98 TL", "1007.98", "TRY"), ("$43.21", "43.21", "USD"),
    ("USD 1,234.50", "1234.50", "USD"), ("₺49,99 (20% VAT)", "49.99", "TRY"), ("€0,99", "0.99", "EUR"),
    ("TOTAL: US$ 12", "12", "USD"), ("₺1.234.567", "1234567", "TRY"),
])
func parsesAmounts(input: String, amount: String, currency: String) {
    let parsed = Receipts.parseAmount(input)
    #expect(parsed?.amount == Decimal(string: amount))
    #expect(parsed?.currency == currency)
}

@Test(arguments: ["Order 12345678", "SUBTITLE 12", "VAT 20%", ""])
func ignoresNumbersWithoutCurrency(input: String) {
    #expect(Receipts.parseAmount(input) == nil)
}

@Test func parsesDays() {
    #expect(Receipts.firstDay("27 Kasım 2026") == LocalDay(year: 2026, month: 11, day: 27))
    #expect(Receipts.firstDay("Nov 27, 2026") == LocalDay(year: 2026, month: 11, day: 27))
    #expect(Receipts.firstDay("27.11.2026") == LocalDay(year: 2026, month: 11, day: 27))
    #expect(Receipts.firstDay("3 ŞUB 2027") == LocalDay(year: 2027, month: 2, day: 3))
    #expect(Receipts.firstDay("31 Foo 2026") == nil)
}

@Test func appleEnglishPlainText() throws {
    let r = try #require(Receipts.parse(mail()))
    #expect(r == ParsedReceipt(merchant: "Apple", amount: Decimal(string: "9.99")!, currency: "USD",
                               day: LocalDay(year: 2026, month: 11, day: 27), orderID: "MTX12AB34C",
                               isRefund: false, category: "Subscriptions"))
}

@Test func appleTurkishHTMLUsesTotalNotSubtotal() throws {
    let text = MailMessage.text(fromHTML: appleReceiptTRHTML)
    #expect(text.contains("TOPLAM ₺1.007,98"))
    #expect(!text.contains("color"))      // <style> dropped
    #expect(!text.contains("tracker"))    // tags dropped, nothing fetched
    let r = try #require(Receipts.parse(mail(subject: "Apple'dan faturanız.", text: text)))
    #expect(r.amount == Decimal(string: "1007.98") && r.currency == "TRY")
    #expect(r.day == LocalDay(year: 2026, month: 11, day: 27))
    #expect(r.orderID == "MTZ98YX76W")
}

@Test func appleRefundAndNonReceipts() {
    #expect(Receipts.parse(mail(subject: "Your refund from Apple"))?.isRefund == true)
    #expect(Receipts.parse(mail(subject: "Your Apple Account was used to sign in")) == nil)
    #expect(Receipts.parse(mail(from: "Shop <orders@example.com>")) == nil)
}

@Test func gmailJSONPrefersPlainTextAndHonorsCharset() throws {
    func b64(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    let latin5 = Data([0xD6, 0x64, 0x65, 0x6D, 0x65, 0x20, 0xFE]) // "Ödeme ş" in ISO-8859-9
    let json: [String: Any] = [
        "id": "18c0ffee", "internalDate": "1795773600000",
        "payload": [
            "mimeType": "multipart/alternative",
            "headers": [["name": "From", "value": "Apple <no_reply@email.apple.com>"],
                        ["name": "Subject", "value": "Your receipt from Apple."]],
            "parts": [
                ["mimeType": "text/plain", "filename": "",
                 "headers": [["name": "Content-Type", "value": "text/plain; charset=\"ISO-8859-9\""]],
                 "body": ["data": b64(latin5)]],
                ["mimeType": "text/html", "filename": "", "body": ["data": b64(Data("<b>html</b>".utf8))]],
                ["mimeType": "text/plain", "filename": "invoice.txt", "body": ["data": b64(Data("attachment".utf8))]],
            ],
        ],
    ]
    let m = try #require(MailMessage(gmail: json))
    #expect(m.text == "Ödeme ş")
    #expect(m.fromAddress == "no_reply@email.apple.com")
    #expect(m.date == Date(timeIntervalSince1970: 1_795_773_600))
}

@Test func modelProposalsAreCheckedAgainstTheMail() {
    let m = mail(text: "Getir sipariş özeti\nAra toplam ₺210,00\nTOPLAM ₺ 1.007,98\nSipariş no G-77")
    func fields(total: String, currency: String = "TRY", date: String = "2026-12-03", isPayment: Bool = true) -> Receipts.Fields {
        .init(isPayment: isPayment, isRefund: false, merchant: " Getir ", total: total, currency: currency,
              date: date, orderID: "G-77", category: "Food")
    }
    let ok = Receipts.checked(fields(total: "₺1.007,98"), in: m) // whitespace differences are fine
    #expect(ok == ParsedReceipt(merchant: "Getir", amount: 1007.98, currency: "TRY", day: LocalDay(key: "2026-12-03"),
                                orderID: "G-77", isRefund: false, category: "Food"))
    #expect(Receipts.checked(fields(total: "1.007,98"), in: m)?.amount == 1007.98) // bare number takes the ISO code
    #expect(Receipts.checked(fields(total: "₺1.070,98"), in: m) == nil)            // not in the mail: made up or misread
    #expect(Receipts.checked(fields(total: "₺1.007,98", isPayment: false), in: m) == nil)
    #expect(Receipts.checked(fields(total: "1.007,98", currency: "lira"), in: m) == nil)
    #expect(Receipts.checked(fields(total: "₺1.007,98", date: "2026-13-40"), in: m)?.day == nil) // mail date instead
}

@Test func oneLineOfAMultiItemReceiptIsNotTheTotal() {
    let m = mail(text: "Some App ₺39,99\nSome Game ₺249,99\nTOTAL ₺289,98")
    func fields(_ total: String) -> Receipts.Fields {
        .init(isPayment: true, isRefund: false, merchant: "X", total: total, currency: "TRY", date: "",
              orderID: "", category: "", itemPrices: ["₺39,99", "₺249,99"])
    }
    #expect(Receipts.checked(fields("₺289,98"), in: m)?.amount == 289.98)
    #expect(Receipts.checked(fields("₺39,99"), in: m) == nil)
}
