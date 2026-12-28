import FilchCore
import Foundation

/// The made-up payments behind "Try Sample Data": half a year of them, in memory only. The same ones as in the README.
@MainActor enum Sample {
    private static let payments = [ // one month, in the order of its days
        (merchant: "Noodle House", category: "Food", amount: 420, from: "file|statement|"),
        ("Power & Light", "Bills", 928.40, "mail|"),
        ("Green Grocer", "Food", 862.75, "file|statement|"),
        ("City Taxi", "Transport", 200, "file|statement|"),
        ("Pixel Editor Pro", "Subscriptions", 12, "mail|"), // the one in dollars
        ("Corner Bakery", "Food", 90, "file|statement|"),
        ("Northwind Books", "Shopping", 876, "file|"),
        ("City Taxi", "Transport", 142.50, "file|statement|"),
        ("Green Grocer", "Food", 600, "file|statement|"),
        ("Cloud Storage+", "Subscriptions", 129.99, "mail|"),
        ("Corner Bakery", "Food", 95, "file|statement|"),
    ] as [(merchant: String, category: String, amount: Decimal, from: String)]

    /// This period holds all of them, squeezed into its days so far: also on the 1st there's a month to look at.
    static func ledger(today: LocalDay = LocalDay(Date()), closing: Int = Closing.day) throws -> LedgerStore {
        let store = try LedgerStore(inMemory: true)
        for back in 0..<6 {
            let days = today.period(closing: closing).adding(months: -back).periodDays(closing: closing)
            let last = min(days.upperBound.adding(days: -1), today)
            let span = Int((last.start().timeIntervalSince(days.lowerBound.start()) / 86400).rounded())
            for (i, p) in payments.enumerated() {
                // Earlier months differ a little: some card payments are missing, and only subscriptions cost the same.
                if back > 0, p.from == "file|statement|", (i + back) % 4 == 3 { continue }
                let change = back == 0 || p.category == "Subscriptions" ? 1 : Decimal(85 + (i * 7 + back * 11) % 31) / 100
                let dollars = p.merchant == "Pixel Editor Pro", rate = Decimal(string: "51.11")!
                let amount = Money.round(p.amount * change, scale: 2)
                let day = days.lowerBound.adding(days: i * span / (payments.count - 1))
                let entry = LedgerEntry(sourceKey: "\(p.from)sample|\(back)|\(i)", merchant: p.merchant, category: p.category, day: day,
                                        dayFromMessage: false, amount: amount, currency: dollars ? "USD" : "TRY", orderID: nil, isRefund: false)
                entry.tryKurus = Importer.kurus(dollars ? Money.tryValue(amount, rate: rate) : amount)
                if dollars { (entry.rate, entry.rateDay) = (rate.description, day.description) }
                store.context.insert(entry)
            }
        }
        try store.context.save()
        return store
    }

    /// Category choices made while trying things out don't stay among the user's own.
    static func forgetRules(in defaults: UserDefaults = .standard) {
        guard let saved = defaults.string(forKey: CategoryRules.key) else { return }
        var rules = CategoryRules(rawValue: saved)
        for p in payments { rules[p.merchant] = nil }
        if rules != CategoryRules(rawValue: saved) { defaults.set(rules.rawValue, forKey: CategoryRules.key) }
    }
}
