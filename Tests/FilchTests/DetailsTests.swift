import FilchCore
import Foundation
import Testing
@testable import Filch

@MainActor @Test func slicesSumPerCategoryAndHoverFindsThem() {
    func entry(_ category: String?, _ kurus: Int64?, refund: Bool = false) -> LedgerEntry {
        let e = LedgerEntry(sourceKey: UUID().uuidString, merchant: "Shop", category: category,
                            day: LocalDay(year: 2026, month: 11, day: 3), dayFromMessage: false,
                            amount: 1, currency: "TRY", orderID: nil, isRefund: refund)
        e.tryKurus = kurus
        return e
    }
    let slices = Slice.of([
        entry("Food", 30_00), entry("Subscriptions", 50_00), entry("Subscriptions", 20_00),
        entry("Pets", 10_00), entry(nil, 10_00),            // unknown and missing → Other
        entry("Food", nil),                                  // rate pending: left out
        entry("Travel", 40_00), entry("Travel", 40_00, refund: true), // refunded away: no slice
    ])
    #expect(slices == [Slice(name: "Subscriptions", value: 70), Slice(name: "Food", value: 30),
                       Slice(name: "Other", value: 20)])
    // 70 / 30 / 20 of 120: Subscriptions to 0.583, Food to 0.833, Other to the end.
    #expect(Slice.at(fraction: 0, in: slices)?.name == "Subscriptions")
    #expect(Slice.at(fraction: 0.6, in: slices)?.name == "Food")
    #expect(Slice.at(fraction: 0.9, in: slices)?.name == "Other")
    #expect(Slice.at(fraction: 0.5, in: []) == nil)
    #expect([100, 150, 160, 200, 300, 900].map(DetailsView.snap) == [72, 72, 236, 236, 300, 320]) // rail or wide
    var rules = CategoryRules()
    rules["Shop"] = "Pets" // the user's own category takes every payment to the store
    #expect(Slice.of([entry("Food", 30_00), entry(nil, 10_00)], rules: rules) == [Slice(name: "Pets", value: 40)])
    let tr = Locale(identifier: "tr_TR")
    #expect([shortLira(640.4, locale: tr), shortLira(1031.5, locale: tr), shortLira(12648.3, locale: tr)]
            == ["₺640", "₺1k", "₺12,6k"])
    #expect(ChartPalette.allCases.allSatisfy { $0.colors.count == CategoryRules.builtIn.count }) // a color per category
}

@MainActor @Test func storeFilterFindsStoresOnSharedReceipts() {
    let entries = ["Maps", "Zed+ + Maps", "Zed+", "Getir"].map {
        LedgerEntry(sourceKey: UUID().uuidString, merchant: $0, category: nil, day: LocalDay(year: 2026, month: 11, day: 3),
                    dayFromMessage: false, amount: 1, currency: "TRY", orderID: nil, isRefund: false)
    }
    #expect(DetailsView.stores(entries) == ["Getir", "Maps", "Zed+"])
    #expect(DetailsView.stores([entries[3]], keeping: "Acme") == ["Acme", "Getir"]) // chosen store stays in the menu
    #expect(DetailsView.filter(entries, store: "Maps").map(\.merchant) == ["Maps", "Zed+ + Maps"])
    #expect(DetailsView.filter(entries, store: nil).count == 4)
}
