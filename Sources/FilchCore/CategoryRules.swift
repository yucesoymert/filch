import Foundation

/// Categories the user chose, one per store. They win over what the reader put on a receipt, for payments already
/// in the ledger and ones still to come. The receipt's own category stays untouched, so a rule can be undone.
/// A name that isn't built in becomes the user's own category, and lasts as long as some store uses it.
/// Raw value: JSON, so it fits in UserDefaults.
public struct CategoryRules: RawRepresentable, Equatable, Sendable {
    public static let key = "categoryRules"
    /// What the reader picks from. Other is also where unknown categories land.
    public static let builtIn = ["Subscriptions", "Shopping", "Food", "Transport", "Bills", "Travel", "Games", "Other"]

    private struct Saved: Codable, Equatable {
        var stores: [String: String] = [:] // store → category
        var own: [String: Int] = [:]       // the user's category → its color slot, kept while others come and go
    }
    private var saved = Saved()

    public init() {}

    public init(rawValue: String) {
        saved = (try? JSONDecoder().decode(Saved.self, from: Data(rawValue.utf8))) ?? Saved()
    }

    public var rawValue: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(saved)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    /// Every category in chart order: the built-in ones, the user's own, then Other.
    public var categories: [String] {
        Self.builtIn.dropLast() + saved.own.sorted { $0.value < $1.value }.map(\.key) + ["Other"]
    }

    /// The color slot of one of the user's own categories; nil for a built-in one.
    public func slot(of category: String) -> Int? { saved.own[category] }

    /// The category chosen for `merchant`, or nil. A receipt shared by several stores ("Zed+ + Maps") has its own
    /// rule; without one it follows its stores only if all of them were given the same category.
    /// Setting a blank name changes nothing; "games" means the Games there already is.
    public subscript(merchant: String) -> String? {
        get {
            if let own = saved.stores[Self.name(merchant)] { return own }
            let each = Set(merchant.components(separatedBy: " + ").map { saved.stores[Self.name($0)] })
            return each.count == 1 ? each.first! : nil
        }
        set {
            if let typed = newValue?.trimmingCharacters(in: .whitespacesAndNewlines) {
                guard !typed.isEmpty else { return }
                let category = categories.first { Self.name($0) == Self.name(typed) } ?? String(typed.prefix(24))
                if !categories.contains(category) {
                    saved.own[category] = (0...).first { !saved.own.values.contains($0) }
                }
                saved.stores[Self.name(merchant)] = category
            } else {
                saved.stores[Self.name(merchant)] = nil
            }
            saved.own = saved.own.filter { saved.stores.values.contains($0.key) }
        }
    }

    /// True if the rule was made for `merchant` itself, not inherited from the stores on a shared receipt.
    public func isOwn(_ merchant: String) -> Bool { saved.stores[Self.name(merchant)] != nil }

    /// The reader doesn't always spell a store the same way: "Pokémon GO" and "Pokemon Go" are one.
    private static func name(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
