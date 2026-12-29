import AppKit
import FilchCore
import Foundation
import SwiftUI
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
}

/// A color per category, and no two that touch on the ring look alike: OKLab ΔE of 15 or more, in light and dark.
@Test func paletteNeighborsStayApart() {
    func lab(_ c: Color, _ look: NSAppearance.Name) -> [Double] {
        var rgb = [0.0, 0, 0]
        NSAppearance(named: look)!.performAsCurrentDrawingAppearance {
            let n = NSColor(c).usingColorSpace(.sRGB)!
            rgb = [n.redComponent, n.greenComponent, n.blueComponent].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        }
        let l = cbrt(0.4122214708 * rgb[0] + 0.5363325363 * rgb[1] + 0.0514459929 * rgb[2])
        let m = cbrt(0.2119034982 * rgb[0] + 0.6806995451 * rgb[1] + 0.1073969566 * rgb[2])
        let s = cbrt(0.0883024619 * rgb[0] + 0.2817188376 * rgb[1] + 0.6299787005 * rgb[2])
        return [0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s]
    }
    for p in ChartPalette.allCases {
        #expect(p.colors.count == CategoryRules.builtIn.count)
        let builtIn = p.colors.dropLast(), other = p.colors.last!
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            for own in 0...p.own.count { // the ring with none of the user's own categories, one, two…
                let ring = (builtIn + p.own.prefix(own) + [other]).map { lab($0, look) }
                for (a, b) in zip(ring, ring.dropFirst() + ring.prefix(1)) {
                    #expect(100 * sqrt(zip(a, b).map { ($0 - $1) * ($0 - $1) }.reduce(0, +)) >= 15, "\(p) \(look.rawValue) \(own)")
                }
            }
        }
    }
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
