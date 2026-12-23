import Foundation

public struct ParsedReceipt: Equatable, Codable, Sendable {
    public var merchant: String
    public var amount: Decimal        // always positive; `isRefund` gives the sign
    public var currency: String       // ISO 4217
    public var day: LocalDay?         // from the document; nil → fall back to the mail's date
    public var orderID: String?
    public var isRefund: Bool
    public var category: String?
}

public enum Receipts {
    /// Bump when reading changes: mail an older version couldn't read gets another try.
    public static let parserVersion = 4

    /// Gmail search for likely receipts. Broad on purpose: the reader drops what isn't a payment.
    public static let gmailQuery = "{subject:receipt subject:invoice subject:fatura subject:makbuz subject:refund "
        + "subject:iade subject:payment subject:ödeme subject:\"order confirmation\" subject:\"sipariş onayı\"} "
        + "-in:spam -in:trash -in:sent -in:drafts"

    /// What a language model proposes for one mail. Strings as the model wrote them; `checked` decides.
    public struct Fields: Sendable {
        public var isPayment: Bool, isRefund: Bool
        public var merchant: String, total: String, currency: String, date: String, orderID: String, category: String
        public var itemPrices: [String]
        public init(isPayment: Bool, isRefund: Bool, merchant: String, total: String, currency: String,
                    date: String, orderID: String, category: String, itemPrices: [String] = []) {
            (self.isPayment, self.isRefund, self.merchant, self.total) = (isPayment, isRefund, merchant, total)
            self.itemPrices = itemPrices
            (self.currency, self.date, self.orderID, self.category) = (currency, date, orderID, category)
        }
    }

    /// Accepts a model's proposal only if the total is written in the mail as proposed, so a made-up or
    /// misread number never reaches the ledger, and isn't below any item's price, so one line of a
    /// several-item receipt isn't taken for its total. The amount itself is parsed here, not by the model.
    public static func checked(_ f: Fields, in message: MailMessage) -> ParsedReceipt? {
        let merchant = f.merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard f.isPayment, !merchant.isEmpty, states(f.total, in: message.text) else { return nil }
        let code = f.currency.uppercased()
        let bare = capture(#"([0-9][0-9.,]*[0-9]|[0-9])"#, in: f.total).flatMap(normalizeNumber)
        guard let total = parseAmount(f.total)
                ?? bare.flatMap({ code.count == 3 && code.allSatisfy(\.isLetter) ? (amount: $0, currency: code) : nil }),
              total.amount > 0,
              !f.itemPrices.contains(where: { parseAmount($0).map { $0.currency == total.currency && $0.amount > total.amount } ?? false })
        else { return nil }
        let orderID = f.orderID.trimmingCharacters(in: .whitespacesAndNewlines)
        let day = LocalDay(key: f.date).flatMap { valid($0.year, $0.month, $0.day) }
        return ParsedReceipt(merchant: merchant, amount: total.amount, currency: total.currency, day: day,
                             orderID: orderID.isEmpty ? nil : orderID, isRefund: f.isRefund,
                             category: f.category.isEmpty ? nil : f.category)
    }

    /// True if `text` has `total` as a whole amount, whatever the spacing: "59,99 TL" isn't in "159,99 TL" or
    /// "1.059,99 TL", nor "₺1.007" in "₺1.007,98".
    static func states(_ total: String, in text: String) -> Bool {
        let chars = total.filter { !$0.isWhitespace }
        guard let first = chars.first, let last = chars.last else { return false }
        let amount = chars.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"\s*"#)
        let pattern = (first.isNumber ? #"(?<![0-9]|[0-9][.,])"# : "") + amount + (last.isNumber ? "(?![0-9]|[.,][0-9])" : "")
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    public static func parse(_ message: MailMessage) -> ParsedReceipt? {
        if ["@apple.com", ".apple.com"].contains(where: message.fromAddress.hasSuffix) { return apple(message) } // not notapple.com
        return nil
    }

    /// "Your receipt from Apple." / "Apple'dan faturanız." / refunds. Marketing and security mail is skipped.
    static func apple(_ m: MailMessage) -> ParsedReceipt? {
        let subject = m.subject.lowercased()
        let isRefund = subject.contains("refund") || subject.contains("iade")
        guard isRefund || ["receipt", "fatura", "makbuz"].contains(where: subject.contains),
              let total = labeledAmount(m.text, labels: "total|toplam|genel toplam|refund total|iade toplamı|İADE TOPLAMI")
        else { return nil }
        return ParsedReceipt(
            merchant: "Apple", amount: total.amount, currency: total.currency,
            day: labeledDay(m.text, labels: "date|tarih|TARİH|fatura tarihi|FATURA TARİHİ|invoice date"), // unlabeled dates may be renewals
            orderID: capture(#"(?i)(?:order id|order number|(?:sipariş|SİPARİŞ) (?:no|numarası|NUMARASI|kimliği|KİMLİĞİ))\.?\s*:?\s*([A-Z0-9]{8,})"#, in: m.text),
            isRefund: isRefund, category: "Subscriptions")
    }

    // MARK: - Card statements

    /// One purchase on a card statement ("ekstre"). `key` is the same for the same line in any export of it.
    public struct StatementLine: Equatable, Sendable {
        public var key: String
        public var merchant: String
        public var day: LocalDay
        public var amount: Decimal   // always positive
        public var currency: String  // the original currency when the line names one: "(USD 24.00)"
        public var isRefund: Bool
    }

    /// The purchases on a card statement's text, or nil when it isn't one (fewer than three dated amount lines).
    /// A line is "dd/mm/yyyy DESCRIPTION 1,234.56 [2/3]". An installment counts in its own month: purchase day plus
    /// one month per installment before it. Negative lines are refunds when they say so ("iade", "iptal") or are an
    /// installment given back; the rest are payments to the card, not spending, and are skipped. Interest and taxes (BSMV, KKDF) count:
    /// they are money spent. ponytail: tuned on one bank's layout (QNB); another bank's may need its own pattern.
    /// `ocr` is the page text as OCR read it, used only to restore names (`statementName`).
    public static func statement(_ text: String, ocr: [String] = []) -> [StatementLine]? {
        let line = #"^(\d{2})[./](\d{2})[./](\d{4})\s+(.+?)\s+(-?[0-9][0-9.,]*[0-9])(?:\s+(\d{1,2})/(\d{1,2}))?\s*$"#
        let foreign = #"\((USD|EUR|GBP)\s+([0-9][0-9.,]*)\)"#
        var lines: [StatementLine] = [], seen: [String: Int] = [:]
        var dated = 0
        for raw in text.split(separator: "\n") {
            guard let g = captures(line, in: String(raw)), g.count >= 5, let d = Int(g[0]), let m = Int(g[1]), let y = Int(g[2]),
                  var purchased = valid(y, m, d), var value = normalizeNumber(g[4]) else { continue }
            dated += 1
            var text = g[3].trimmingCharacters(in: .whitespaces)
            let isRefund = value < 0
            let says = { (word: String) in text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            if isRefund && g.count < 7 && !["iade", "iptal", "refund"].contains(where: says) { continue } // IADE, İADE, iade
            value = abs(value)
            // An installment given back starts with the day of the refund ("20260715SHOP"); the line's own date is another.
            if let given = captures(#"^(20\d{2})(\d{2})(\d{2})\D"#, in: text)?.compactMap({ Int($0) }), given.count == 3,
               let day = valid(given[0], given[1], given[2]) { purchased = day }
            var currency = "TRY"
            if let f = captures(foreign, in: text), f.count == 2, let original = normalizeNumber(f[1]) {
                (currency, value) = (f[0], original)
                text = text.replacingOccurrences(of: foreign, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            }
            let installment = g.count == 7 ? Int(g[5]) ?? 1 : 1
            let day = installment > 1 ? purchased.adding(months: installment - 1) : purchased
            // The same purchase twice on one day (two coffees) stays two entries.
            let id = "\(purchased)|\(text)|\(value)|\(currency)|\(g.count == 7 ? "\(g[5])/\(g[6])" : "")"
            seen[id, default: 0] += 1
            lines.append(StatementLine(key: "\(id)|\(seen[id]!)", merchant: statementName(text, ocr: ocr), day: day,
                                       amount: value, currency: currency, isRefund: isRefund))
        }
        return dated >= 3 ? lines : nil
    }

    /// Some banks' PDFs lose Turkish letters in their text ("POD UM PARK P LAV", "Alı veri faizi") while the page
    /// shows them. An OCR line restores them only if every letter the PDF kept matches it, with at most two characters
    /// in each gap; otherwise the PDF's text stays. All-caps names then get title case; taxes say what they are.
    /// The fast OCR, which knows no Turkish, reads İ as "i" amid capitals; any other small letter there is a misreading.
    public static func statementName(_ raw: String, ocr: [String]) -> String {
        let clean = { (s: String) in s.replacingOccurrences(of: bankNotes, with: "", options: .regularExpression) }
        let raw = clean(raw), caps = !raw.contains(where: \.isLowercase)
        let ocr = ocr.map { caps ? clean($0).replacingOccurrences(of: "i", with: "I") : clean($0) }
        let gaps = raw.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
            .joined(separator: caps ? #"[^\p{Ll}]{0,2}"# : ".{0,2}")
        let pattern = "^\\s*" + gaps + "\\s*$"
        var name = ocr.first { $0.range(of: pattern, options: .regularExpression) != nil }?
            .trimmingCharacters(in: .whitespaces) ?? raw
        if let known = statementFees[name.uppercased()] { return known }
        if !name.contains(where: \.isLowercase) { // "SASSO GIDA" → "Sasso Gida": the bank's I is mostly İ, so i
            name = name.replacingOccurrences(of: "İ", with: "I").capitalized(with: Locale(identifier: "en_US_POSIX"))
        }
        return name
    }

    /// What the bank glues to a shop's name: the day of a refund ("20261213hm.com"), the card before a renewal.
    private static let bankNotes = #"^20\d{6}(?=\D)|-eski kart\s*$"#
    private static let statementFees = ["BSMV": "BSMV (faiz vergisi)", "KKDF": "KKDF (faiz fonu)", "ALI VERI FAIZI": "Alışveriş faizi"]

    // MARK: - Amounts

    /// The amount on the last line that starts with one of `labels` ("TOTAL ₺49,99"), or on the line after it.
    /// Anchored at line start, so "Subtotal" and "Ara Toplam" don't match.
    static func labeledAmount(_ text: String, labels: String) -> (amount: Decimal, currency: String)? {
        let lines = text.split(separator: "\n").map(String.init)
        var found: (Decimal, String)?
        for (i, line) in lines.enumerated() {
            guard let rest = capture("(?i)^\\s*(?:\(labels))\\b\\s*:?(.*)$", in: line) else { continue }
            if let amount = parseAmount(rest) ?? (i + 1 < lines.count ? parseAmount(lines[i + 1]) : nil) {
                found = amount
            }
        }
        return found
    }

    private static let currencies: [String: String] = [
        "₺": "TRY", "TL": "TRY", "TRY": "TRY", "$": "USD", "US$": "USD", "USD": "USD",
        "€": "EUR", "EUR": "EUR", "£": "GBP", "GBP": "GBP",
    ]

    /// "₺1.007,98", "1.007,98 TL", "$43.21", "USD 1,234.50" → amount and ISO code. Needs a currency marker,
    /// so stray numbers (order IDs, VAT rates) never parse as money.
    public static func parseAmount(_ s: String) -> (amount: Decimal, currency: String)? {
        // Letter codes must stand alone: "TL" inside "TITLE" isn't a currency.
        let symbol = #"(US\$|₺|\$|€|£|(?<![A-Za-z])(?:TL|TRY|USD|EUR|GBP)(?![A-Za-z]))"#
        let number = #"([0-9][0-9.,]*[0-9]|[0-9])"#
        let patterns = ["\(symbol)\\s*-?\\s*\(number)", "-?\(number)\\s*\(symbol)"]
        for (i, pattern) in patterns.enumerated() {
            guard let groups = captures(pattern, in: s), groups.count == 2 else { continue }
            let (sym, num) = i == 0 ? (groups[0], groups[1]) : (groups[1], groups[0])
            if let code = currencies[sym], let value = normalizeNumber(num) { return (value, code) }
        }
        return nil
    }

    /// Picks the decimal separator: with both "." and "," the last one is decimal; a lone separator followed by
    /// exactly three digits is a thousands separator ("1.007" → 1007), otherwise decimal ("43.21", "0,99").
    static func normalizeNumber(_ raw: String) -> Decimal? {
        let s = raw
        let lastDot = s.lastIndex(of: "."), lastComma = s.lastIndex(of: ",")
        var digits = s
        switch (lastDot, lastComma) {
        case let (dot?, comma?):
            let decimal = max(dot, comma), thousands: Character = decimal == dot ? "," : "."
            digits = s.replacingOccurrences(of: String(thousands), with: "")
            digits = digits.replacingOccurrences(of: String(s[decimal]), with: ".")
        case let (sep?, nil), let (nil, sep?):
            let char = s[sep], tail = s[s.index(after: sep)...]
            let occurrences = s.filter { $0 == char }.count
            digits = occurrences > 1 || tail.count == 3
                ? s.replacingOccurrences(of: String(char), with: "")
                : s.replacingOccurrences(of: String(char), with: ".")
        case (nil, nil): break
        }
        return Decimal(string: digits, locale: Locale(identifier: "en_US_POSIX"))
    }

    // MARK: - Dates

    private static let months: [String: Int] = {
        var m: [String: Int] = [:]
        for (i, names) in [["jan", "oca"], ["feb", "şub"], ["mar"], ["apr", "nis"], ["may"], ["jun", "haz"],
                           ["jul", "tem"], ["aug", "ağu"], ["sep", "eyl"], ["oct", "eki"], ["nov", "kas"],
                           ["dec", "ara"]].enumerated() {
            for n in names { m[n] = i + 1 }
        }
        return m
    }()

    static func labeledDay(_ text: String, labels: String) -> LocalDay? {
        for line in text.split(separator: "\n") {
            if let rest = capture("(?i)^\\s*(?:\(labels))\\b\\s*:?(.*)$", in: String(line)), let day = firstDay(rest) {
                return day
            }
        }
        return nil
    }

    /// "27 Nov 2026", "27 Kasım 2026", "Nov 27, 2026", "27.11.2026".
    static func firstDay(_ s: String) -> LocalDay? {
        let word = #"([A-Za-zÇĞİÖŞÜçğıöşü]{3,})\.?"#
        if let g = captures(#"\b(\d{1,2})\s+"# + word + #",?\s+(\d{4})\b"#, in: s),
           let month = monthNumber(g[1]), let d = Int(g[0]), let y = Int(g[2]) {
            return valid(y, month, d)
        }
        if let g = captures(word + #"\s+(\d{1,2}),?\s+(\d{4})\b"#, in: s),
           let month = monthNumber(g[0]), let d = Int(g[1]), let y = Int(g[2]) {
            return valid(y, month, d)
        }
        if let g = captures(#"\b(\d{1,2})\.(\d{1,2})\.(\d{4})\b"#, in: s), let d = Int(g[0]), let mo = Int(g[1]), let y = Int(g[2]) {
            return valid(y, mo, d)
        }
        return nil
    }

    private static func monthNumber(_ word: String) -> Int? {
        months[String(word.lowercased(with: Locale(identifier: "tr_TR")).prefix(3))]
            ?? months[String(word.lowercased().prefix(3))]
    }

    private static func valid(_ y: Int, _ m: Int, _ d: Int) -> LocalDay? {
        (1...12).contains(m) && (1...31).contains(d) && (2000...2100).contains(y) ? LocalDay(year: y, month: m, day: d) : nil
    }
}

// MARK: - Regex helpers

/// The first capture group of the first match.
func capture(_ pattern: String, in s: String) -> String? {
    captures(pattern, in: s)?.first
}

/// All capture groups of the first match (unmatched optional groups are skipped).
func captures(_ pattern: String, in s: String) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let match = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
    return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: s).map { String(s[$0]) } }
}
