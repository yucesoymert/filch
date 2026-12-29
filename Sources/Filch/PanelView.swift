import AppKit
import FilchCore
import SwiftData
import SwiftUI

// Colors measured from design/mocks/fis-warm-paper-vivid.png.
enum Theme {
    /// The one blue, for fills, text and marks: the logo's; on dark paper opened toward a true blue, not lavender.
    static let brand = Color.dynamic(light: 0x1C00CA, dark: 0x4A7DFF)
    static let onBrand = Color(hex: 0xFCF7F3) // text on it
    static func color(of category: String, in palette: ChartPalette, rules: CategoryRules) -> Color {
        if let slot = rules.slot(of: category) { return palette.own[slot % palette.own.count] }
        return palette.colors[CategoryRules.builtIn.firstIndex(of: category) ?? CategoryRules.builtIn.count - 1]
    }
}

/// The surfaces. Light mode has one look; dark mode has two, picked in Settings.
enum DarkTheme: String, CaseIterable, Identifiable {
    case dark, midnight // macOS's own window gray; violet navy
    static let key = "darkTheme"
    var id: Self { self }
    var title: String { rawValue.capitalized }

    var paper: Color { surface(light: 0xFCF7F3, dark: 0x1E1E1E, midnight: 0x25233A) } // panel and menus
    var card: Color { surface(light: 0xFBF4EB, dark: 0x2A2A2A, midnight: 0x2D2A47) }  // receipt card, a lift off the details panel
    var rail: Color { surface(light: 0xE6E3DE, dark: 0x141414, midnight: 0x171528) }  // details window frame, behind the archive
    var panel: Color { surface(light: 0xF7F6F4, dark: 0x1E1E1E, midnight: 0x201E33) } // the rounded content panel the archive wraps
    var button: Color { surface(light: 0xEDE4DA, dark: 0x363636, midnight: 0x3C3860) } // the panel's buttons

    private func surface(light: UInt32, dark: UInt32, midnight: UInt32) -> Color {
        .dynamic(light: light, dark: self == .dark ? dark : midnight)
    }
}

/// Chart colors the user picks in the details window, each a mood of its own: Vivid is the full wheel, Pastel the same
/// wheel soft and light, Neon highlighter pens, Warm and Cool half a wheel each, Heist the logo's blue with stolen gold
/// and a black mask, Ink black tones only (white on dark paper).
/// Colors that touch on the ring stay apart, also for colorblind eyes (OKLab ΔE ≥ 15, and ≥ 8 simulated); a test checks
/// the first. Pale ones are faint on light paper on purpose: the legend beside the ring names every slice.
/// Other is the same quiet gray everywhere.
enum ChartPalette: String, CaseIterable, Identifiable {
    case vivid, pastel, neon, warm, cool, heist, ink
    static let key = "chartPalette"
    var id: Self { self }
    var title: String { rawValue.capitalized }

    /// One color per built-in category, in their order, light and dark.
    var colors: [Color] {
        let pairs: [(UInt32, UInt32)] = switch self {
        case .vivid: [(0x0A7AFF, 0x3D8EFF), (0xFF8A00, 0xEB7000), (0x00B2A9, 0x00B2A9), (0xA855F7, 0xB77CFA),
                      (0xFF2D6F, 0xFF4D85), (0xF5B800, 0xFFCC33), (0x159425, 0x1B8030)]
        case .pastel: [(0xBCD4FE, 0x99B7EA), (0xF5B18E, 0xF8BB97), (0x76C4DB, 0xC0EFFF), (0xE28A9A, 0xE596AF),
                       (0x96E4C1, 0x98E1BC), (0xC7A8E7, 0xE1C2FF), (0xEFD46B, 0xFFE48E)]
        case .neon: [(0xDD1AA7, 0xFD59BB), (0xFAD31B, 0xFFE641), (0x0ED5E8, 0x19E6F3), (0x8A3DFC, 0x9B5BFF),
                     (0xFD6F24, 0xFF7B2E), (0x3157FC, 0x4874FE), (0x9EEB00, 0xB4FF14)]
        case .warm: [(0xDB4623, 0xED5942), (0x811F37, 0xAB3351), (0xFF8765, 0xFE9875), (0x875123, 0xAB7039),
                     (0xF2B7A5, 0xFCCAB8), (0xE60C66, 0xF73381), (0xF5B130, 0xFFC14C)]
        case .cool: [(0x1D4ED6, 0x5A80FE), (0x007A7F, 0x02979F), (0x7DC7F1, 0x8ED0F1), (0x172964, 0x4460BC),
                     (0x409DE9, 0x4BADF6), (0x64D9BB, 0x7DEFD3), (0x9A88F8, 0xACA0FF)]
        case .heist: [(0x1C00CA, 0x4A7DFF), (0xFBBF03, 0xFECC3D), (0x18142B, 0xFAF5F1), (0xDBCAA6, 0x836E43),
                      (0x7BACFD, 0xA3C6FE), (0xB37B08, 0xBD7A06), (0x4D69EB, 0x2B5AD4)]
        case .ink: [(0x131313, 0xFCFCFC), (0x5A5A5A, 0xA8A8A8), (0xC8C8C8, 0x6B6B6B), (0x3D3D3D, 0xC2C2C2),
                    (0xB1B1B1, 0x7A7A7A), (0x797979, 0xDEDEDE), (0x282828, 0x5C5C5C)]
        }
        return pairs.map { Color.dynamic(light: $0.0, dark: $0.1) } + [.dynamic(light: 0x9A9A9A, dark: 0x8A8A8A)]
    }

    /// For the user's own categories, which sit between Games and Other on the ring. Checked against their neighbours
    /// like the rest. ponytail: four, then they repeat (the legend still names each); search more if someone needs them.
    var own: [Color] {
        let pairs: [(UInt32, UInt32)] = switch self {
        case .vivid: [(0x384302, 0x8FDE34), (0x921A4F, 0xF2AEC2), (0x5D07A4, 0x8855A6), (0x9F6252, 0xAF4A47)]
        case .pastel: [(0x73D5D7, 0x81C6C3), (0xEDBF92, 0xF7D6B5), (0xEB97D7, 0xEBA2DA), (0xBEDA89, 0xC7E296)]
        case .neon: [(0x00A3FB, 0x2EAEFA), (0xFEA4C6, 0xFEABCC), (0xD803E1, 0xE733F5), (0x1FD58A, 0x02EFA4)]
        case .warm: [(0xB5546D, 0xF096A9), (0x492314, 0x885237), (0xB56C02, 0xDA8F2F), (0xEEC455, 0xFFE49F)]
        case .cool: [(0xA7D2E5, 0xD1ECF7), (0x5A34B4, 0x7D5BD5), (0x058A72, 0x35C2A6), (0x5169B5, 0x83A2F9)]
        case .heist: [(0x705E32, 0xE1B662), (0xEDC867, 0xFFEDBE), (0x383E75, 0x5863B0), (0xE0BD7A, 0xD5CCB9)]
        case .ink: [(0x696969, 0xBCBCBC), (0x0A0A0A, 0x5B5B5B), (0xCBCBCB, 0xD1D1D1), (0x464646, 0x5C5C5C)]
        }
        return pairs.map { Color.dynamic(light: $0.0, dark: $0.1) }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(Color(hex: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light))
        })
    }
}

/// The day the user's months close on, picked in Settings: the card's closing day, or the calendar's.
enum Closing {
    static let key = "closingDay"
    static var day: Int { UserDefaults.standard.object(forKey: key) as? Int ?? LocalDay.calendarMonths }
}

extension LocalDay {
    /// The period that closes in this month: "December 2026", or a card's "14 Nov – 13 Dec 2026"; without the year
    /// "December" or "14 Nov – 13 Dec".
    func title(closing: Int, year: Bool = true) -> String {
        guard closing < Self.calendarMonths else {
            return date.formatted(year ? .dateTime.month(.wide).year() : .dateTime.month(.wide))
        }
        let days = periodDays(closing: closing), first = days.lowerBound.date, last = days.upperBound.adding(days: -1).date
        if year { return (first..<last).formatted(.interval.day().month(.abbreviated).year()) }
        // Not an interval: that adds the years back when the period crosses into a new one.
        return [first, last].map { $0.formatted(.dateTime.day().month(.abbreviated)) }.joined(separator: "\u{2009}–\u{2009}")
    }

    var date: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = LocalDay.istanbul
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}

/// Receipt outline: pointer at the top (under the menu bar icon), rounded top corners, zigzag tear at the bottom.
struct ReceiptShape: Shape {
    var pointerX: CGFloat?
    static let pointer: CGFloat = 8, tooth: CGFloat = 5

    func path(in r: CGRect) -> Path {
        var p = Path()
        let top = r.minY + Self.pointer, bottom = r.maxY - Self.tooth, radius: CGFloat = 12
        p.move(to: CGPoint(x: r.minX, y: bottom))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: top), tangent2End: CGPoint(x: r.maxX, y: top), radius: radius)
        if let x = pointerX {
            let x = min(max(x, r.minX + radius + 10), r.maxX - radius - 10)
            p.addLine(to: CGPoint(x: x - 9, y: top))
            p.addLine(to: CGPoint(x: x, y: r.minY))
            p.addLine(to: CGPoint(x: x + 9, y: top))
        }
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: top), tangent2End: CGPoint(x: r.maxX, y: bottom), radius: radius)
        p.addLine(to: CGPoint(x: r.maxX, y: bottom))
        // Teeth across the bottom, evenly spread so both ends land on a full tooth.
        let count = max(Int(r.width / 12), 1), w = r.width / CGFloat(count)
        for i in stride(from: count, to: 0, by: -1) {
            let x = r.minX + CGFloat(i) * w
            p.addLine(to: CGPoint(x: x - w / 2, y: r.maxY))
            p.addLine(to: CGPoint(x: x - w, y: bottom))
        }
        p.closeSubpath()
        return p
    }
}

/// Runs a SwiftData query for one month's entries (newest first) and hands them to `content`.
struct MonthEntries<Content: View>: View {
    @Query private var entries: [LedgerEntry]
    private let content: ([LedgerEntry]) -> Content

    init(_ month: LocalDay, closing: Int, @ViewBuilder content: @escaping ([LedgerEntry]) -> Content) {
        _entries = Query(LedgerStore.monthDescriptor(month, closing: closing))
        self.content = content
    }

    var body: some View { content(entries) }
}

/// The panel's two amounts. Changed in Settings; clicking the large one swaps them.
enum Display {
    static let large = "display.large", small = "display.small"
    // ponytail: fixed list; TCMB quotes ~20 currencies, read them from the bulletin if someone needs another
    static let currencies = ["TRY", "USD", "EUR", "GBP", "CHF", "JPY"]
}

struct PanelView: View {
    let openDetails: () -> Void
    let openSettings: () -> Void
    @EnvironmentObject private var gmail: GmailConnection
    @EnvironmentObject private var sync: Sync
    @AppStorage(Closing.key) private var closing = LocalDay.calendarMonths
    @State private var today = LocalDay(Date()) // as of the last opening: the app runs for weeks
    @State private var picked: LocalDay?        // nil: the current period, also once a new one starts
    @State private var pointerX: CGFloat?
    @State private var rates: [String: TCMB.Resolved] = [:]
    @State private var ratesAt: [String: Date] = [:]
    @State private var rateFailed = false
    @AppStorage(Display.large) private var large = "TRY"
    @AppStorage(Display.small) private var small = "USD"
    @AppStorage(DarkTheme.key) private var theme = DarkTheme.dark
    @AppStorage(Receipt.byStoreKey) private var byStore = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HangFromTop { paper }
    }

    private var month: LocalDay { picked ?? today.period(closing: closing) }

    private var paper: some View {
        MonthEntries(month, closing: closing) { entries in
            Receipt(month: Binding(get: { month }, set: { picked = $0 == today.period(closing: closing) ? nil : $0 }), entries: entries, large: $large, small: $small, rates: rates, rateFailed: rateFailed,
                    openDetails: openDetails, openSettings: openSettings, refresh: refresh)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16 + ReceiptShape.pointer)
        .padding(.bottom, 18 + ReceiptShape.tooth)
        .frame(width: 340)
        .background(ReceiptShape(pointerX: pointerX).fill(theme.paper))
        .overlay(ReceiptShape(pointerX: pointerX).stroke(.primary.opacity(0.1), lineWidth: 0.5))
        .onReceive(NotificationCenter.default.publisher(for: .panelPointer)) { // posted on every open
            pointerX = $0.object as? CGFloat
            today = LocalDay(Date())
            Task { await refreshRate() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
            NotificationCenter.default.post(name: .panelResized, object: nil) // rows came or went: refit
        }
        .task(id: Set([large, small])) { await refreshRate() } // a swap keeps the set: no download
        .task(id: "\(month)|\(closing)|\(sync.isSample)") { await sync.importMonth(month) } // picking a month imports it
        .onChange(of: closing) { picked = nil }
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.35), value: byStore) // rows, paper, buttons
    }

    private func refresh() async {
        async let rates: () = refreshRate(force: true) // TCMB can take seconds: the scan doesn't wait for it
        await sync.importMonth(month)
        await rates
    }

    /// Latest published TCMB selling rate for each shown currency (today's after 15:30, else the last bulletin).
    /// A rate is kept for 4 hours; Refresh fetches anyway.
    private func refreshRate(force: Bool = false) async {
        let stale = Set([large, small]).subtracting(["TRY"]).filter { code in
            force || ratesAt[code].map { Date().timeIntervalSince($0) > 4 * 3600 } ?? true
        }
        guard !stale.isEmpty else { return }
        let book = RateBook() // one download for both currencies
        var found: [String: TCMB.Resolved] = [:], failed = false
        for code in stale {
            if let r = try? await book.resolve(code, on: LocalDay(Date())) { found[code] = r } else { failed = true }
        }
        guard !Task.isCancelled else { return } // superseded by a newer request: keep what's shown
        rates.merge(found) { $1 }
        for code in found.keys { ratesAt[code] = Date() }
        rateFailed = failed
    }
}

/// Keeps the receipt at its own height and its top at the window's, also while the window is taller or (for the one
/// frame before it grows) shorter; a plain frame would center it then. Asked with height 0, it tells that height.
private struct HangFromTop: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let own = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: own.width, height: proposal.height.flatMap { $0 > 0 ? $0 : nil } ?? own.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

private struct Receipt: View {
    @Binding var month: LocalDay
    let entries: [LedgerEntry]
    @Binding var large: String
    @Binding var small: String
    let rates: [String: TCMB.Resolved]
    let rateFailed: Bool
    let openDetails: () -> Void
    let openSettings: () -> Void
    let refresh: () async -> Void
    @EnvironmentObject private var gmail: GmailConnection
    @EnvironmentObject private var sync: Sync
    @Query(MailSource.allHeld) private var held: [MailSource]
    @AppStorage(Closing.key) private var closing = LocalDay.calendarMonths
    @State private var choosingMonth = false
    static let byStoreKey = "panel.byStore"
    @AppStorage(byStoreKey) private var byStore = false
    @State private var refreshing = false // from the click: before the rate fetch lets the scan start, and 3 s at least

    /// How far the receipt is pulled down by hand. At `refreshPull` it refreshes; let go and it slides back.
    @GestureState(resetTransaction: Transaction(animation: .smooth(duration: 0.45))) private var hand = CGPoint.zero // see PullMark
    private var pull: CGFloat { hand.y }
    private static let maxPull: CGFloat = 120, refreshPull: CGFloat = 48, slack: CGFloat = 8

    /// One flag for the arrow and the "Scanning Gmail…" line, so they start and stop together.
    private var scanning: Bool { refreshing || sync.running }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A month's first scan, before any of its receipts has landed. Rows take over as soon as one does.
    private var showsFirstScan: Bool {
        sync.current == month && entries.isEmpty && !sync.scanned.contains(month.description)
    }

    private var total: MonthTotal { MonthTotal(entries) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(month.title(closing: closing))
                    .font(.system(size: 15, weight: .medium))
                Spacer()
                if !entries.isEmpty { groupButton }
                monthButton
            }
            Button { (large, small) = (small, large) } label: {
                amount(in: large).font(.system(size: 32, weight: .bold)).foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .help("Click to show \(small) here")
            .accessibilityHint("Switches the large and small currency")
            .padding(.top, 6)
            amount(in: small).foregroundStyle(.secondary).padding(.top, 2)

            Divider().padding(.vertical, 12)

            if showsFirstScan {
                FirstScan(label: "Reading \(month.title(closing: closing, year: false)) receipts")
            } else if entries.isEmpty {
                Text(gmail.email == nil ? "No payments yet." : "No payments this month.")
                    .foregroundStyle(.secondary).padding(.vertical, 6)
            } else {
                let groups = byStore ? StoreGroup.of(entries) : []
                let list = list(groups)
                ZStack(alignment: .top) {
                    Group {
                        if (byStore ? groups.count : entries.count) <= Self.fullRows {
                            list
                        } else {
                            ScrollView { list.contentShape(Rectangle()).gesture(pulling) } // a scroll view keeps drags from the receipt
                                .frame(height: Self.scrollHeight)
                        }
                    }
                    .id("\(month)|\(byStore)") // another month, or the other view, starts at its top
                    .transition(reduceMotion ? .opacity : .asymmetric( // one list leaves, then the other arrives: never both readable
                        insertion: .scale(scale: 0.94, anchor: .top).combined(with: .opacity)
                            .animation(.smooth(duration: 0.25).delay(0.1)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))))
                }
                .clipped() // the longer list doesn't run over the buttons while the receipt closes up
                .padding(.trailing, -16) // the scroller runs in the receipt's margin, clear of the amounts
                if total.pending > 0 {
                    Label("\(total.pending) waiting for an exchange rate", systemImage: "clock")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
                }
            }

            if !held.isEmpty {
                Button("^[\(held.count) receipt](inflect: true) to check in Details", action: openDetails)
                    .buttonStyle(.link).font(.caption).padding(.top, 12)
            }
            if !showsFirstScan { gmailLine.padding(.top, 12) } // FirstScan already says it's scanning

            Divider().padding(.vertical, 12)

            HStack(spacing: 8) {
                Button(action: openDetails) {
                    HStack(spacing: 6) {
                        Text("Details")
                        Text("⇧⌘D").foregroundStyle(.secondary)
                    }
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                Spacer()
                Button {
                    openDetails()
                    sync.choosingReceipt = true
                } label: { Label("Add Receipt", systemImage: "doc.badge.plus") }
                    .keyboardShortcut("o", modifiers: .command)
                    .help("Add a PDF receipt or card statement (⌘O)")
                ShareMenu(month: month, entries: entries).menuIndicator(.hidden).fixedSize().help("Share this month")
                Button(action: startRefresh) {
                    Label("Refresh", systemImage: "arrow.clockwise").modifier(Spin(active: scanning))
                }
                    .keyboardShortcut("r", modifiers: .command)
                    .help("Refresh (⌘R)")
                    .disabled(scanning)
                Button(action: openSettings) { Label("Settings", systemImage: "gearshape") }
                    .keyboardShortcut(",", modifiers: .command)
                    .help("Settings (⌘,)")
            }
            .buttonStyle(PaperButton())
            .menuStyle(.button) // Share is a menu: same look as its neighbours
            .labelStyle(.iconOnly)
        }
        .padding(.top, pull) // more paper comes out of the menu bar
        .contentShape(Rectangle().inset(by: -18)) // the margins too
        .highPriorityGesture(pulling) // also from a button; a click stays a click
        .onChange(of: pull >= Self.refreshPull) { _, reached in if reached && !scanning { startRefresh() } }
        .overlay(alignment: .top) { PullMark(hand: hand, held: pull > 0).offset(y: -PullMark.margin) }
        .overlay(alignment: .topTrailing) {
            ZStack(alignment: .topTrailing) {
                if choosingMonth {
                    Color.clear.contentShape(Rectangle()) // a click anywhere else on the receipt closes it
                        .onTapGesture { showMonths(false) }
                        .accessibilityHidden(true)
                    MonthMenu(month: $month, closing: closing, close: { showMonths(false) })
                        .padding(.top, 24) // under the chevron; the menu swells out of it
                        .padding(.bottom, -8) // past the buttons: ending level with them, its round corner let one peek out
                        .transition(PaperMenu.transition(from: .topTrailing, reduceMotion: reduceMotion))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .geometryGroup() // a closing menu stays put while the panel resizes to the picked month
        }
        .onReceive(NotificationCenter.default.publisher(for: .panelPointer)) { _ in choosingMonth = false } // reopen: closed
    }

    private var pulling: some Gesture {
        DragGesture(minimumDistance: Self.slack, coordinateSpace: .global).updating($hand) { drag, hand, _ in // global: the rows move with the pull
            let far = max(drag.translation.height - Self.slack, 0)
            hand.x = min(max(drag.location.x / 170 - 1, -1), 1) // the paper is 340 wide
            hand.y = Self.maxPull * far / (far + Self.maxPull) // gives less the further it goes
        }
    }

    private func startRefresh() {
        refreshing = true
        Task {
            async let minimum: () = (try? Task.sleep(for: .seconds(3))) ?? ()
            await refresh()
            await minimum // a refresh always looks like one: arrow and "Scanning Gmail…" for 3 s at least
            refreshing = false
        }
    }

    /// Up to this many payments the receipt just gets longer; past it the list scrolls, cut mid-row to show there's
    /// more. About 500 pt in all, so it fits under the menu bar of every Mac display. Rows are 16 pt, 8 apart.
    private static let fullRows = 11, scrollHeight: CGFloat = 10.5 * 24

    /// Every payment, or one line per store. Grid: the first column (date or count) takes its widest text, so
    /// merchants start on one line.
    private func list(_ groups: [StoreGroup]) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
            if byStore {
                ForEach(groups) { row($0) }
            } else {
                ForEach(entries) { row($0) }
            }
        }
        .padding(.trailing, 16)
    }

    private func row(_ g: StoreGroup) -> some View {
        GridRow {
            Text("\(g.count)×").monospacedDigit()
                .accessibilityLabel(g.count == 1 ? "1 payment" : "\(g.count) payments")
            Text(g.merchant).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if g.pending > 0 {
                    Image(systemName: "clock").font(.caption).foregroundStyle(.secondary)
                        .accessibilityLabel("\(g.pending) waiting for an exchange rate")
                }
                if let net = g.net {
                    Text(net, format: .currency(code: "TRY"))
                } else {
                    Text("rate pending").foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            .gridColumnAlignment(.trailing)
            .help(g.pending > 0 ? "\(g.pending) of \(g.count) waiting for an exchange rate, not in this sum" : "")
        }
    }

    private func row(_ e: LedgerEntry) -> some View {
        GridRow {
            Text(e.localDay.date, format: .dateTime.day().month(.abbreviated)).monospacedDigit()
            Text(e.merchant).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if let value = e.signedTRY {
                    Text(value, format: .currency(code: "TRY"))
                } else {
                    Text(e.originalAmount, format: .currency(code: e.currency)).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            .gridColumnAlignment(.trailing)
            .help(e.rate.map { "\(e.originalAmount.formatted(.currency(code: e.currency))) at TCMB \($0) of \(e.rateDay ?? "")"
                + (e.rateProvisional ? " (nearest available; updates when that day's rate is fetched)" : "") } ?? "")
        }
    }

    private var groupButton: some View {
        Button { byStore.toggle() } label: {
            Image(systemName: byStore ? "storefront.fill" : "storefront")
                .foregroundStyle(byStore ? Theme.brand : .primary)
                .contentTransition(.opacity) // fills in place; the symbol "replace" effect shrinks it away and back
                .frame(width: 20, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(SwitchButton())
        .help(byStore ? "Show every payment" : "Group by store")
        .accessibilityLabel("Group by store")
        .accessibilityAddTraits(byStore ? [.isToggle, .isSelected] : .isToggle)
    }

    private var monthButton: some View {
        Button { showMonths(!choosingMonth) } label: {
            Image(systemName: "calendar").frame(width: 20, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Choose month")
        .accessibilityLabel("Choose month")
        .accessibilityValue(month.title(closing: closing))
    }

    private func showMonths(_ show: Bool) {
        withAnimation(PaperMenu.animation(opening: show, reduceMotion: reduceMotion)) { choosingMonth = show }
    }

    /// The month's TRY total in `code`, at the latest TCMB rate (cross rates go through TRY).
    @ViewBuilder private func amount(in code: String) -> some View {
        if code == "TRY" {
            CountUp(value: total.net, code: code)
        } else if let r = rates[code], r.rate > 0 {
            let value = Money.round(total.net / r.rate, scale: 2)
            CountUp(value: value, code: code)
                .id(code) // another currency is another number: no counting from one to the other
                .help("TCMB selling rate \(r.rate.formatted()) of \(r.effectiveDay.date.formatted(date: .abbreviated, time: .omitted))")
        } else {
            Text(rateFailed ? "\(code) rate unavailable" : " ").font(.body)
        }
    }

    @ViewBuilder private var gmailLine: some View {
        if sync.isSample {
            HStack {
                Text("Sample data, all made up").foregroundStyle(.secondary) // not blue: it isn't the link
                Spacer()
                Button("Close Sample") { sync.showSample(false) }.buttonStyle(.link)
            }
            .font(.caption)
        } else if scanning {
            Text("Scanning Gmail…").modifier(Shimmer()) // the mark rides in an overlay: the line keeps the text's height, nothing shifts
                .padding(.leading, 20)
                .overlay(alignment: .leading) { FloatingMark() }
                .font(.caption).foregroundStyle(Theme.brand)
        } else if let problem = sync.problem {
            Text(problem).font(.caption).foregroundStyle(.red).lineLimit(2)
        } else if gmail.email != nil {
            Text(sync.lastScan.map { "Gmail scanned \($0.formatted(date: .omitted, time: .shortened))" } ?? "Gmail connected")
                .font(.caption).foregroundStyle(Theme.brand) // status line, not a merchant: brand tint
        } else {
            HStack {
                Button("Connect Gmail in Settings…", action: openSettings)
                Spacer()
                if entries.isEmpty { Button("Try Sample Data") { sync.showSample(true) } }
            }
            .buttonStyle(.link).font(.caption)
        }
    }
}

/// The panel's buttons, in the theme's own color. Lights up under the pointer, a bit more while pressed.
private struct PaperButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @AppStorage(DarkTheme.key) private var theme = DarkTheme.dark
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        var body: some View {
            configuration.label
                .opacity(enabled ? 1 : 0.4)
                .padding(.horizontal, 8)
                .frame(minWidth: 30, minHeight: 22)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                    shape.fill(theme.button)
                        .overlay(shape.fill(.primary.opacity(configuration.isPressed ? 0.14 : hovered && enabled ? 0.07 : 0)))
                }
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .onHover { hovered = $0 }
        }
    }
}

/// An icon that switches something on and off: gives a little under the click, no bounce.
private struct SwitchButton: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: configuration.isPressed ? 0.08 : 0.2), value: configuration.isPressed)
    }
}

/// An amount that counts from its old value to the new one, fast then easing out. Only the digits animate:
/// the geometry group keeps the panel's resize (rows coming and going) out of it.
private struct CountUp: View {
    let value: Decimal
    let code: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Digits(value: NSDecimalNumber(decimal: value).doubleValue, code: code)
            .animation(reduceMotion ? nil : .timingCurve(0.33, 1, 0.68, 1, duration: 1), value: value)
            .geometryGroup()
    }

    private struct Digits: View, Animatable {
        var value: Double
        let code: String
        var animatableData: Double {
            get { value }
            set { value = newValue }
        }
        var body: some View { Text(value, format: .currency(code: code)).monospacedDigit() }
    }
}

/// The month picker: a slip of the same paper that swells out of the chevron, months arriving one after another.
/// Hover or arrow keys move a sliding highlight; Return picks, Escape closes. Scrolls when the receipt is short.
private struct MonthMenu: View {
    @Binding var month: LocalDay
    let closing: Int
    let close: () -> Void

    var body: some View {
        let now = LocalDay(Date()).period(closing: closing), months = (0..<12).map { now.adding(months: -$0) }
        PaperMenu(label: "Months", titles: months.map { $0.title(closing: closing) }, selected: months.firstIndex(of: month),
                  width: closing < LocalDay.calendarMonths ? 230 : 180, // "14 Dec 2025 – 13 Jan 2026"
                  pick: { month = months[$0] }, close: close)
    }
}

/// The app's own dropdown, on receipt paper: the panel's months and the details window's stores.
/// Hover or ↑↓ lights a row, ⏎ or a click picks it, Escape closes.
struct PaperMenu: View {
    let label: String
    let titles: [String]
    let selected: Int?
    let width: CGFloat
    let pick: (Int) -> Void
    let close: () -> Void
    @AppStorage(DarkTheme.key) private var theme = DarkTheme.dark
    @State private var lit: Int?
    @State private var shown = false
    @FocusState private var focused: Bool
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Swells out of its button (at `anchor`), fades away in place.
    static func transition(from anchor: UnitPoint, reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 0.15, anchor: anchor).combined(with: .opacity),
                                              removal: .scale(scale: 0.94, anchor: anchor).combined(with: .opacity))
    }

    static func animation(opening: Bool, reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : opening ? .spring(duration: 0.38, bounce: 0.28) : .easeOut(duration: 0.18)
    }

    var body: some View {
        let list = VStack(spacing: 0) {
            ForEach(titles.indices, id: \.self) { item($0) }
        }
        .padding(5)
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: lit)

        ScrollViewReader { scroll in
            ViewThatFits(in: .vertical) {
                list
                ScrollView { list }.scrollIndicators(.never)
            }
            .frame(width: width)
            .background(theme.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.primary.opacity(0.1), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(.downArrow) { move(1, scroll) }
            .onKeyPress(.upArrow) { move(-1, scroll) }
            .onKeyPress(.return) { lit.map(choose); return .handled }
            .onKeyPress(.escape) { close(); return .handled }
        }
        .onAppear {
            lit = selected
            focused = true
            shown = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func item(_ i: Int) -> some View {
        Button { choose(i) } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).opacity(i == selected ? 1 : 0)
                Text(titles[i]).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .foregroundStyle(lit == i ? Theme.onBrand : .primary)
            .background {
                if lit == i {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.brand)
                        .matchedGeometryEffect(id: "lit", in: highlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { lit = i } }
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduceMotion ? 0 : -8)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3).delay(0.04 + Double(i) * 0.016), value: shown)
        .accessibilityLabel(titles[i])
        .accessibilityAddTraits(i == selected ? .isSelected : [])
    }

    private func move(_ step: Int, _ scroll: ScrollViewProxy) -> KeyPress.Result {
        let next = min(max((lit ?? -1) + step, 0), titles.count - 1)
        lit = next
        scroll.scrollTo(next)
        return .handled
    }

    private func choose(_ i: Int) {
        pick(i)
        close()
    }
}

/// Turns the refresh arrow while a scan runs; stops the moment the scan ends.
struct Spin: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.symbolEffect(.rotate.clockwise, options: .speed(4), isActive: active)
                .id(active) // a new view on stop: halts mid-turn, in step with the "Scanning Gmail…" line
        } else {
            content // ponytail: no spin on macOS 14; a TimelineView rotation if anyone runs it there
        }
    }
}

/// A month's first Gmail scan, or a PDF being read: the receipt-mask silhouette floats while receipts are read.
/// Still with Reduce Motion.
struct FirstScan: View {
    let label: String // for VoiceOver
    private static let words = ["Filching…", "Reading…", "Tallying…", "Sorting…", "Counting…"]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            FloatingMark(size: 48)
            // One word at a time, like a status line; holds still on the first word with Reduce Motion.
            TimelineView(.periodic(from: .now, by: 1.8)) { context in
                let word = reduceMotion ? Self.words[0]
                    : Self.words[Int(context.date.timeIntervalSinceReferenceDate / 1.8) % Self.words.count]
                Text(word).font(.callout).foregroundStyle(.secondary)
                    .id(word).transition(.opacity)
                    .animation(.easeInOut(duration: 0.3), value: word)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// Text being worked on: dimmed, with a full-strength band gliding across it. Plain with Reduce Motion.
private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate / 1.6 // seconds per sweep
                let x = -0.5 + 2 * t.truncatingRemainder(dividingBy: 1)   // band center: off one end to off the other
                content.mask {
                    LinearGradient(colors: [.black.opacity(0.55), .black, .black.opacity(0.55)],
                                   startPoint: UnitPoint(x: x - 0.5, y: 0.5), endPoint: UnitPoint(x: x + 0.5, y: 0.5))
                }
            }
        }
    }
}

/// The receipt-mask silhouette adrift like a sheet of paper on the air: it swings from side to side, rising a little at
/// each end, and its tilt trails the swing. A slower wave on top keeps any two swings from being quite alike.
/// Continuous (no stops between steps). Still with Reduce Motion.
private struct FloatingMark: View {
    var size: CGFloat = 14
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let swing = t * 2.2, drift = reduceMotion ? 0 : sin(t * 0.83), reach = size / 9 // 2.9 s per swing
            Image(nsImage: MenuBarIcon.image) // vector: redrawn at this size, not scaled up
                .renderingMode(.template).resizable().frame(width: size, height: size)
                .foregroundStyle(Theme.brand)
                .rotationEffect(.degrees(reduceMotion ? 0 : 6 * sin(swing - 0.5) + 2 * drift), anchor: .top)
                .offset(x: reach * sin(swing), y: -reach * (1 - cos(2 * swing)) / 2 - reach * 0.3 * drift)
        }
        .accessibilityHidden(true)
    }
}
