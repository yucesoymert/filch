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
    #expect(Receipts.parse(mail(from: "Apple <billing@notapple.com>")) == nil)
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
    #expect(!m.isVerified) // no verdict from Gmail
}

@Test func onlyGmailsOwnVerdictConfirmsASender() {
    func ok(_ results: String, _ from: String = "no_reply@email.apple.com") -> Bool { MailMessage.isVerified(results, from: from) }
    let spf = "spf=pass (google.com: domain of x@y.example designates 1.2.3.4 as permitted sender) smtp.mailfrom=x@y.example"
    #expect(ok("mx.google.com;\r\n dkim=pass header.i=@email.apple.com header.s=s1;\r\n \(spf);\r\n dmarc=pass (p=REJECT sp=REJECT dis=NONE) header.from=email.apple.com"))
    #expect(ok("mx.google.com; dmarc=pass (p=NONE) header.from=apple.com"))                      // the organization's record
    #expect(!ok("mx.google.com; dkim=pass header.i=@evil.example; \(spf); dmarc=fail (p=REJECT) header.from=email.apple.com"))
    #expect(!ok("mx.google.com; dmarc=pass header.from=evil.example"))                           // somebody else's pass
    #expect(!ok("mx.google.com; dmarc=pass header.from=notapple.com", "a@apple.com"))
    #expect(ok("mx.google.com; dkim=pass header.i=@shop.example; \(spf)", "orders@mail.shop.example")) // no DMARC: its signature
    #expect(!ok("mx.google.com; dkim=pass header.i=@mailer.example; \(spf)", "orders@shop.example"))   // only the mailing service's
    #expect(!ok("mx.google.com; \(spf)", "x@y.example"))
    #expect(!ok("evil.example; dmarc=pass header.from=email.apple.com") && !ok(""))
    // The envelope address is the sender's to write, quotes and all.
    #expect(!ok(#"mx.google.com; spf=pass smtp.mailfrom="a; dmarc=pass header.from=email.apple.com; "@evil.example"#))
    #expect(!ok(#"mx.google.com; spf=pass smtp.mailfrom="a\"; dmarc=pass header.from=email.apple.com; "@evil.example"#))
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
    #expect(Receipts.checked(fields(total: "₺1.007,98", date: "999999999-01-01"), in: m)?.day == nil) // no calendar has it
}

@Test func aPartOfAnAmountIsNotTheTotal() {
    func states(_ total: String, _ text: String) -> Bool { Receipts.states(total, in: text) }
    #expect(!states("59,99 TL", "Toplam 159,99 TL"))
    #expect(!states("459,99 TL", "Toplam 1.459,99 TL"))
    #expect(!states("₺1.007", "Toplam ₺1.007,98"))
    #expect(!states("₺15", "Toplam ₺1599,00"))
    #expect(!states(" ", "Toplam ₺15"))
    #expect(states("59,99 TL", "159,99 TL yerine 59,99 TL"))  // a part of one, but also there by itself
    #expect(states("₺59,99", "Adet 1₺ 59,99."))               // table cells run together, end of a sentence
    #expect(states("59,99TL", "2 x\u{00A0}59,99\u{00A0}TL"))
}

@Test(.timeLimit(.minutes(1))) func hostileMailIsReadInLinearTime() {
    for piece in ["<", "<style>", "<style ", "<head>", "<br", "&#304;", "&#"] { // each took minutes or more when quadratic
        _ = MailMessage.text(fromHTML: String(repeating: piece, count: 1_000_000 / piece.count))
    }
    #expect(MailMessage.text(fromHTML: "<head><title>x</title><p>Toplam &#8378;5 &amp;lt; 6") == "x\nToplam ₺5 &lt; 6") // unclosed head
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

// Made-up lines in a card statement's layout, with the PDF's dropped Turkish letters.
@Test func cardStatementLinesBecomePurchases() throws {
    let text = """
    Hesap Kesim Tarihi : 13/11/2026
    nceki D nem Bakiyeniz 50,014.71 3,762
    23/10/2026 deme - Tesekk r Ederiz - -25,000.00
    20/09/2026 shop.example 693.30 2/3
    Bu alı veri inizin sipari kodu: 2026092017482711
    20/10/2026 CORNER CAFE 1 755.21
    20/10/2026 CORNER CAFE 1 755.21
    14/10/2026 SOME AI SUB (USD 24.00) 1,221.42
    15/10/2026 STORE IADE -120.00
    13/11/2026 20261113shop.example -693.30 1/3
    10/09/2026 20260815OTHER SHOP 3-eski kart -50.00 3/3
    13/11/2026 BSMV 145.40
    ASIL KART Toplamı 32,822.75 3,762
    """
    let lines = try #require(Receipts.statement(text))
    #expect(lines.map(\.merchant) == ["shop.example", "Corner Cafe 1", "Corner Cafe 1", "Some Ai Sub", "Store Iade", "shop.example", "Other Shop 3", "BSMV (faiz vergisi)"])
    #expect(lines[0].day == LocalDay(year: 2026, month: 10, day: 20) && lines[0].amount == Decimal(string: "693.3"))
    #expect(lines[1].amount == Decimal(string: "755.21") && lines[1].key != lines[2].key) // two coffees stay two
    #expect(lines[3].currency == "USD" && lines[3].amount == 24)
    #expect(lines[4].isRefund && lines[4].amount == 120)
    #expect(lines[5].isRefund && lines[5].amount == Decimal(string: "693.3")) // an installment given back, not a card payment
    #expect(lines[6].isRefund && lines[6].day == LocalDay(year: 2026, month: 10, day: 15)) // two months after the refund
    #expect(Receipts.statement("Receipt\nTotal ₺49,99") == nil)
    _ = Receipts.statement("20/10/2026 SHOP 5.00 9223372036854775807/12") // no such month: skipped, not a crash
}

@Test func statementNamesGetTheirLettersBackAndLoseTheCaps() {
    let ocr = ["13/10/2026", "PODIUM PARK PILAV", "Alışveriş faizi", "PODIUM PARK PILAVCI"]
    #expect(Receipts.statementName("POD UM PARK P LAV", ocr: ocr) == "Podium Park Pilav")
    #expect(Receipts.statementName("Alı veri faizi", ocr: ocr) == "Alışveriş faizi")
    #expect(Receipts.statementName("FILE BADEMLI", ocr: ["FILE BADEMLİ X"]) == "File Bademli") // OCR disagrees: the PDF's text
    #expect(Receipts.statementName("KKDF", ocr: []) == "KKDF (faiz fonu)")
    #expect(Receipts.statementName("hm.com", ocr: []) == "hm.com")
    #expect(Receipts.statementName("Alı veri faizi", ocr: []) == "Alışveriş faizi")
    // The fast OCR: İ comes as "i"; a small letter anywhere else is a misread Ş or Ğ, so the PDF's text stays.
    let fast = ["PODIUM PARK PiLAV", "KEMALPAfA OHT", "CORNER GAZi CAD 1-eski kart"]
    #expect(Receipts.statementName("POD UM PARK P LAV", ocr: fast) == "Podium Park Pilav")
    #expect(Receipts.statementName("KEMALPA A OHT", ocr: fast) == "Kemalpa A Oht")
    #expect(Receipts.statementName("CORNER GAZ CAD 1-eski kart", ocr: fast) == "Corner Gazi Cad 1")
}
