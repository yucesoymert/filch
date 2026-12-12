import Foundation
import Testing
@testable import FilchCore

@MainActor @Test func storeGroupsAddUpToTheMonth() {
    func entry(_ merchant: String, _ kurus: Int64?, refund: Bool = false) -> LedgerEntry {
        let e = LedgerEntry(sourceKey: UUID().uuidString, merchant: merchant, category: nil,
                            day: LocalDay(year: 2026, month: 11, day: 3), dayFromMessage: false,
                            amount: 1, currency: "USD", orderID: nil, isRefund: refund)
        e.tryKurus = kurus
        return e
    }
    let entries = [
        entry("Pokémon GO", 30_00), entry("Pokemon Go ", 20_50),     // one store, two spellings
        entry("Zed+ + Pokémon GO", 15_00),                           // shared receipt: a line of its own
        entry("Acme", 90_00), entry("Acme", 25_00, refund: true), entry("Acme", nil), // refund subtracts, pending is left out
        entry("Waiting", nil),                                       // no rate yet: no sum, not 0
    ]
    let groups = StoreGroup.of(entries)
    #expect(groups.map(\.merchant) == ["Acme", "Pokémon GO", "Zed+ + Pokémon GO", "Waiting"])
    #expect(groups.map(\.net) == [65, Decimal(string: "50.5"), 15, nil])
    #expect(groups.map(\.count) == [3, 2, 1, 1])
    #expect(groups.map(\.pending) == [1, 0, 0, 1])
    #expect(groups.compactMap(\.net).reduce(0, +) == entries.compactMap(\.signedTRY).reduce(0, +))
    #expect(StoreGroup.of([]).isEmpty)
}
