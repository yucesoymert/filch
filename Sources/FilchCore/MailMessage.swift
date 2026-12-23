import Foundation

/// The parts of an email the receipt parsers need. Bodies are dropped once parsed; only the ID is kept.
public struct MailMessage: Sendable {
    public let id: String
    public let from: String      // "Apple <no_reply@email.apple.com>"
    public let subject: String
    public let date: Date        // Gmail's internalDate: the low-confidence fallback for the payment day
    public let text: String      // text/plain if present, else text from the HTML part
    public let isVerified: Bool  // Gmail confirmed the sender; a file the user picked needs no such proof

    public init(id: String, from: String, subject: String, date: Date, text: String, isVerified: Bool = true) {
        (self.id, self.from, self.subject, self.date, self.text) = (id, from, subject, date, text)
        self.isVerified = isVerified
    }

    /// Lowercased address inside angle brackets (or the whole header when there are none).
    public var fromAddress: String { Self.address(from) }

    private static func address(_ from: String) -> String {
        let inner = from.split(separator: "<").last.map { $0.replacingOccurrences(of: ">", with: "") } ?? from
        return inner.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// A Gmail API `users.messages.get` (format=full) response.
    public init?(gmail json: [String: Any]) {
        guard let id = json["id"] as? String, let payload = json["payload"] as? [String: Any] else { return nil }
        let headers = Self.headers(payload)
        let millis = Double(json["internalDate"] as? String ?? "") ?? 0
        var plain: String?, html: String?
        Self.walk(payload, plain: &plain, html: &html)
        let from = headers["from"] ?? ""
        self.init(id: id, from: from, subject: headers["subject"] ?? "",
                  date: Date(timeIntervalSince1970: millis / 1000),
                  text: plain ?? html.map(Self.text(fromHTML:)) ?? "",
                  isVerified: Self.isVerified(headers["authentication-results"] ?? "", from: Self.address(from)))
    }

    /// True if Gmail confirmed that a mail comes from the domain in its From address: DMARC passed or, for a domain
    /// without DMARC, that domain signed it (DKIM). `results` is Gmail's own Authentication-Results header, the topmost
    /// one. Senders can add lookalikes below it, and get text of their own into its quotes and comments.
    static func isVerified(_ results: String, from address: String) -> Bool {
        let plain = results.replacingOccurrences(of: #""(?:[^"\\]|\\.)*"|\([^()]*\)"#, with: "", options: .regularExpression)
        let parts = plain.lowercased().split(separator: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.first == "mx.google.com", !plain.contains("\""), address.contains("@"),
              let domain = address.split(separator: "@").last.map(String.init) else { return false }
        func names(_ part: String, _ field: String) -> Bool { // the same domain, or one inside the other
            guard let d = capture(field + #"=([^\s;]+)"#, in: part)?.split(separator: "@").last.map(String.init) else { return false }
            return d == domain || domain.hasSuffix("." + d) || d.hasSuffix("." + domain)
        }
        if let dmarc = parts.first(where: { $0.hasPrefix("dmarc=") }), !dmarc.hasPrefix("dmarc=none") {
            return dmarc.hasPrefix("dmarc=pass") && names(dmarc, #"header\.from"#)
        }
        return parts.contains { $0.hasPrefix("dkim=pass") && names($0, #"header\.[id]"#) }
    }

    private static func headers(_ part: [String: Any]) -> [String: String] {
        let list = part["headers"] as? [[String: String]] ?? []
        return Dictionary(list.compactMap { h in h["name"].map { ($0.lowercased(), h["value"] ?? "") } },
                          uniquingKeysWith: { first, _ in first })
    }

    /// Depth-first: the first text/plain and text/html parts that aren't attachments.
    private static func walk(_ part: [String: Any], plain: inout String?, html: inout String?) {
        let mime = (part["mimeType"] as? String ?? "").lowercased()
        let isAttachment = !(part["filename"] as? String ?? "").isEmpty
        if !isAttachment, mime == "text/plain" || mime == "text/html",
           let body = part["body"] as? [String: Any], let data = (body["data"] as? String).flatMap(Self.base64URL) {
            let text = decode(data, contentType: headers(part)["content-type"])
            if mime == "text/plain", plain == nil { plain = text }
            if mime == "text/html", html == nil { html = text }
        }
        for child in part["parts"] as? [[String: Any]] ?? [] { walk(child, plain: &plain, html: &html) }
    }

    private static func base64URL(_ s: String) -> Data? {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b += String(repeating: "=", count: (4 - b.count % 4) % 4)
        return Data(base64Encoded: b)
    }

    /// Honors the part's charset (older Turkish mail is often ISO-8859-9); UTF-8 otherwise.
    private static func decode(_ data: Data, contentType: String?) -> String {
        if let charset = contentType.flatMap({ capture(#"(?i)charset="?([^";\s]+)"#, in: $0) }) {
            let cf = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
            if cf != kCFStringEncodingInvalidId,
               let s = String(data: data, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))) {
                return s
            }
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Offline HTML → text: no WebKit, so no remote images or tracking pixels load.
    /// Table cells become spaces and rows become lines, so "TOTAL | ₺49,99" stays on one line.
    public static func text(fromHTML html: String) -> String {
        var s = html
        if let head = s.range(of: #"(?i)<head\b[^<>]*>"#, options: .regularExpression),
           let end = s.range(of: "</head>", options: .caseInsensitive, range: head.upperBound..<s.endIndex) {
            s.replaceSubrange(head.lowerBound..<end.upperBound, with: " ")
        }
        // Every pattern must stay linear on hostile mail: no match may scan to the end of the text and then fail, or
        // a few KB of unclosed tags freeze the app. So a tag stops at the next "<", and an unclosed style runs to the end.
        for (pattern, replacement) in [
            (#"(?is)<(script|style)\b[^<>]*>.*?(?:</\1>|\z)"#, " "),
            (#"(?i)<br\s*/?>|</(p|div|tr|li|h[1-6]|table|title)>"#, "\n"),
            (#"(?i)</t[dh]>"#, " "),
            (#"<[^<>]+>"#, ""),
        ] { s = s.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression) }
        s = decodeEntities(s)
        return s.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.replacingOccurrences(of: #"[ \t\u{00A0}\u{200B}]+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func decodeEntities(_ s: String) -> String {
        let ns = s as NSString, regex = try! NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);")
        var out = "", copied = 0 // one pass: replacing in place is quadratic in the number of entities
        for match in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let hex = ns.substring(with: match.range(at: 1)) == "x"
            guard let code = UInt32(ns.substring(with: match.range(at: 2)), radix: hex ? 16 : 10),
                  let scalar = Unicode.Scalar(code) else { continue }
            out += ns.substring(with: NSRange(location: copied, length: match.range.location - copied))
            out.unicodeScalars.append(scalar)
            copied = NSMaxRange(match.range)
        }
        out += ns.substring(from: copied)
        for (entity, char) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"),
                               ("&amp;", "&")] { // last, so "&amp;lt;" stays the text "&lt;"
            out = out.replacingOccurrences(of: entity, with: char)
        }
        return out
    }
}
