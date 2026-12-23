import FilchCore
import Foundation
import os
import FoundationModels // weak-linked (Package.swift): missing before macOS 26, never touched there

/// Reads one receipt mail. Apple's on-device model proposes the fields and `Receipts.checked` verifies them;
/// on Macs without Apple Intelligence the built-in Apple-receipt rules run instead. Mail never leaves the Mac.
enum Reader {
    private static let log = Logger(subsystem: "com.yucesoymert.filch", category: "reader")

    /// Throws when the model can't read right now (not ready, rate limited, safety service down): the mail
    /// stays unprocessed and the next scan tries again. Returns nil for mail that was read and isn't a receipt.
    static func read(_ message: MailMessage) async throws -> ParsedReceipt? {
        if #available(macOS 26, *), SystemLanguageModel.default.isAvailable {
            let fields: Receipts.Fields
            do { fields = try await propose(message) } catch {
                log.notice("model error \(String(describing: error).prefix(160), privacy: .public)") // no mail content
                switch error as? LanguageModelSession.GenerationError {
                // Too long stays unread rather than truncated: a cut-off receipt could make the model pick a
                // line item as the total. ponytail: these go to the review queue (phase 3).
                // The rest say no to this mail every time; thrown, they would stop each scan here, before the older mail.
                // ponytail: macOS 27 has new error types, but only for apps linked against its SDK. `swift build` stamps
                // the deployment target (14), so these still arrive; handle LanguageModelError if that changes.
                case .exceededContextWindowSize?, .guardrailViolation?, .refusal?, .unsupportedLanguageOrLocale?, .decodingFailure?:
                    return nil
                default: throw ModelUnavailable()
                }
            }
            let receipt = Receipts.checked(fields, in: message)
            if receipt == nil { // reasons only: no mail content, subjects or addresses in the log
                log.notice("unread: \(fields.isPayment ? "rejected by check" : "not a payment", privacy: .public)")
            }
            return receipt
        }
        return Receipts.parse(message)
    }

    struct ModelUnavailable: LocalizedError {
        var errorDescription: String? { "Apple's on-device model isn't available right now. Filch will try again." }
    }

    @available(macOS 26, *)
    private static func propose(_ m: MailMessage) async throws -> Receipts.Fields {
        let session = LanguageModelSession(instructions: """
            You read one email and report the payment it confirms. Copy values exactly as they appear in the email.
            """) // a fresh session per mail, so one receipt never leaks into the next
        let r = try await session.respond(
            to: "From: \(m.from)\nSubject: \(m.subject)\n\n\(m.text)", generating: Proposal.self,
            options: GenerationOptions(samplingMode: .greedy)).content // same mail, same answer
        return .init(isPayment: r.isPayment, isRefund: r.isRefund, merchant: r.merchant, total: r.total,
                     currency: r.currency, date: r.date, orderID: r.orderID, category: r.category,
                     itemPrices: r.items.map(\.price))
    }
}

@available(macOS 26, *)
@Generable
private struct Proposal {
    @Guide(description: "True only if the email confirms money already charged or refunded. False for ads, offers, carts, shipping updates, reminders and failed payments.")
    var isPayment: Bool
    @Guide(description: "True if money was refunded to the customer")
    var isRefund: Bool
    @Guide(description: "Every purchased item listed in the email, in order")
    var items: [Item] // listed before the total, so the total is read with all items in view
    @Guide(description: "Who the money went to. On App Store, Google Play or marketplace receipts: the app or service names of the items above, without plan, period or package details, joined with ' + ', for example 'ChatGPT' or 'YouTube Premium + iCloud+'. Otherwise the company that charged, for example Getir. Never the customer's own name, never 'App Store'.")
    var merchant: String
    @Guide(description: "The final total charged or refunded, copied exactly as written including its currency symbol, for example ₺59,99 or $43.21. Not a subtotal, tax or single item.")
    var total: String
    @Guide(description: "ISO 4217 code of the total, for example TRY, USD, EUR")
    var currency: String
    @Guide(description: "Payment or invoice date as YYYY-MM-DD, or empty if the email states none")
    var date: String
    @Guide(description: "Order or invoice number, or empty")
    var orderID: String
    @Guide(description: "Spending category. Games: a video game or anything bought inside one, such as coins, gems, tickets or a pass.", .anyOf(CategoryRules.builtIn))
    var category: String
}

@available(macOS 26, *)
@Generable
private struct Item {
    @Guide(description: "The app, service or product name as written on the item line")
    var name: String
    @Guide(description: "The item's price copied exactly as written, including its currency symbol")
    var price: String
}
