import AppKit
import FilchCore
import SwiftData
import SwiftUI

// Colors measured from design/mocks/fis-warm-paper-vivid.png.
enum Theme {
    static let paper = Color.dynamic(light: 0xFCF7F3, dark: 0x424249) // panel
    static let card = Color.dynamic(light: 0xFBF4EB, dark: 0x3D3A37)  // receipt card: warm paper; dark, a lift off the panel
    static let rail = Color.dynamic(light: 0xE6E3DE, dark: 0x1B1B1D)  // details window frame, behind the archive
    static let panel = Color.dynamic(light: 0xF7F6F4, dark: 0x2B2B2E) // the rounded content panel the archive wraps
    static let brand = Color.dynamic(light: 0x1C00CA, dark: 0x8C9BFF) // the icon's cobalt, lifted for dark paper
    /// The Reader's categories, in the fixed order the chart and every palette use.
    static let categories = ["Subscriptions", "Shopping", "Food", "Transport", "Bills", "Travel", "Other"]
    static func color(of category: String, in palette: ChartPalette) -> Color {
        palette.colors[categories.firstIndex(of: category) ?? categories.count - 1]
    }
}

/// Chart colors the user picks in the details window. Each was checked with the dataviz validator in both
/// modes (lightness band, chroma, colorblind and normal-vision separation of ring neighbours, last touching first),
/// so a mood never costs telling two categories apart. Other is the same quiet gray everywhere.
enum ChartPalette: String, CaseIterable, Identifiable {
    case vivid, pastel, ocean, bath, earth
    static let key = "chartPalette"
    var id: Self { self }
    var title: String { rawValue.capitalized }

    /// One color per category (Theme.categories order), light and dark.
    var colors: [Color] {
        let pairs: [(UInt32, UInt32)] = switch self {
        case .vivid: [(0x0A7AFF, 0x3D8EFF), (0xFF8A00, 0xEB7000), (0x00B2A9, 0x00B2A9), (0xA855F7, 0xB77CFA),
                      (0xFF2D6F, 0xFF4D85), (0xE6A100, 0xC98800)]
        // Dark: same hues and lightness order, pushed up the dark band with ~1.2–1.4× chroma (muted read dull there).
        case .pastel: [(0x666DB4, 0x5255B6), (0xB96C49, 0xB95117), (0x4BCACA, 0x05B3B4), (0xC17299, 0xBF558D),
                       (0xB19A43, 0xA68A00), (0x70ADEA, 0x3F9AED)]
        case .ocean: [(0x5073B5, 0x4070CE), (0xBB9643, 0xB48705), (0x1AA0B9, 0x0796AE), (0xB3A8F6, 0x9D89F5),
                      (0x47BEAA, 0x06AF99), (0xBC685B, 0xC85243)]
        case .bath: [(0x9481CB, 0x8567CC), (0xD58366, 0xD2643B), (0x41BEB1, 0x00AC9F), (0xA5612E, 0x974C00),
                     (0xD9AC5E, 0xCD9206), (0x66924C, 0x488416)]
        case .earth: [(0x915B00, 0x996000), (0xE28B6C, 0xE07148), (0x86323E, 0xA22F44), (0x6E8935, 0x6A8B00),
                      (0x59CFB3, 0x08B798), (0x6095D7, 0x428AE1)]
        }
        return pairs.map { Color.dynamic(light: $0.0, dark: $0.1) } + [.dynamic(light: 0x9A9A9A, dark: 0x8A8A8A)]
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

extension LocalDay {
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

    init(_ month: LocalDay, @ViewBuilder content: @escaping ([LedgerEntry]) -> Content) {
        _entries = Query(LedgerStore.monthDescriptor(month))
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
    @State private var month = LocalDay(Date())
    @State private var pointerX: CGFloat?
    @State private var rates: [String: TCMB.Resolved] = [:]
    @State private var ratesAt: [String: Date] = [:]
    @State private var rateFailed = false
    @AppStorage(Display.large) private var large = "TRY"
    @AppStorage(Display.small) private var small = "USD"

    var body: some View {
        MonthEntries(month) { entries in
            Receipt(month: $month, entries: entries, large: $large, small: $small, rates: rates, rateFailed: rateFailed,
                    openDetails: openDetails, openSettings: openSettings, refresh: refresh)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16 + ReceiptShape.pointer)
        .padding(.bottom, 18 + ReceiptShape.tooth)
        .frame(width: 340)
        .background(ReceiptShape(pointerX: pointerX).fill(Theme.paper))
        .overlay(ReceiptShape(pointerX: pointerX).stroke(.black.opacity(0.08), lineWidth: 0.5))
        .onReceive(NotificationCenter.default.publisher(for: .panelPointer)) { // posted on every open
            pointerX = $0.object as? CGFloat
            Task { await refreshRate() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
            NotificationCenter.default.post(name: .panelResized, object: nil) // rows came or went: refit
        }
        .task(id: Set([large, small])) { await refreshRate() } // a swap keeps the set: no download
        .task(id: month) { await sync.importMonth(month) }      // picking a month imports it
    }

    private func refresh() async {
        await refreshRate(force: true)
        await sync.importMonth(month)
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
    @State private var files: (png: URL?, pdf: URL?) = (nil, nil)
    @State private var choosingMonth = false
    @State private var refreshing = false // from the click: before the rate fetch lets the scan start, and 3 s at least

    /// One flag for the arrow and the "Scanning Gmail…" line, so they start and stop together.
    private var scanning: Bool { refreshing || sync.running }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A month's first scan, before any of its receipts has landed. Rows take over as soon as one does.
    private var showsFirstScan: Bool {
        sync.current == month.monthStart && entries.isEmpty && !sync.scanned.contains(month.monthStart.description)
    }

    private var total: MonthTotal { MonthTotal(entries) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(month.date, format: .dateTime.month(.wide).year())
                    .font(.system(size: 15, weight: .medium))
                Spacer()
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
                FirstScan(month: month)
            } else if entries.isEmpty {
                Text(gmail.email == nil ? "No payments yet." : "No payments this month.")
                    .foregroundStyle(.secondary).padding(.vertical, 6)
            } else {
                // Grid: the date column takes the widest date, so merchants start on one line.
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
                    ForEach(entries.prefix(5)) { row($0).transition(.opacity) }
                }
                if total.pending > 0 {
                    Label("\(total.pending) waiting for an exchange rate", systemImage: "clock")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
                }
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
                    refreshing = true
                    Task {
                        async let minimum: () = (try? Task.sleep(for: .seconds(3))) ?? ()
                        await refresh()
                        await minimum // a refresh always looks like one: arrow and "Scanning Gmail…" for 3 s at least
                        refreshing = false
                    }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise").modifier(Spin(active: scanning))
                }
                    .keyboardShortcut("r", modifiers: .command)
                    .help("Refresh (⌘R)")
                    .disabled(scanning)
                shareMenu
            }
            .buttonStyle(.bordered)
            .labelStyle(.iconOnly)
        }
        .animation(reduceMotion ? nil : .smooth, value: total.net) // totals roll as receipts land
        .animation(reduceMotion ? nil : .smooth, value: entries.count)
        .overlay(alignment: .topTrailing) {
            ZStack(alignment: .topTrailing) {
                if choosingMonth {
                    Color.clear.contentShape(Rectangle()) // a click anywhere else on the receipt closes it
                        .onTapGesture { showMonths(false) }
                        .accessibilityHidden(true)
                    MonthMenu(month: $month, close: { showMonths(false) })
                        .padding(.top, 24) // under the chevron; the menu swells out of it
                        .transition(PaperMenu.transition(from: .topTrailing, reduceMotion: reduceMotion))
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .panelPointer)) { _ in choosingMonth = false } // reopen: closed
        .task(id: "\(month)|\(entries.count)|\(total.net)|\(total.pending)") {
            files = Export.files(month: month, entries: entries)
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

    private var monthButton: some View {
        Button { showMonths(!choosingMonth) } label: {
            Image(systemName: "calendar").frame(width: 20, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Choose month")
        .accessibilityLabel("Choose month")
        .accessibilityValue(Text(month.date, format: .dateTime.month(.wide).year()))
    }

    private func showMonths(_ show: Bool) {
        withAnimation(PaperMenu.animation(opening: show, reduceMotion: reduceMotion)) { choosingMonth = show }
    }

    private var shareMenu: some View {
        Menu {
            if let png = files.png { ShareLink("Share Image", item: png) }
            if let pdf = files.pdf { ShareLink("Share PDF Report", item: pdf) }
        } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Share this month")
    }

    /// The month's TRY total in `code`, at the latest TCMB rate (cross rates go through TRY).
    @ViewBuilder private func amount(in code: String) -> some View {
        if code == "TRY" {
            Text(total.net, format: .currency(code: "TRY")).monospacedDigit()
                .contentTransition(.numericText(value: NSDecimalNumber(decimal: total.net).doubleValue))
        } else if let r = rates[code], r.rate > 0 {
            let value = Money.round(total.net / r.rate, scale: 2)
            Text(value, format: .currency(code: code)).monospacedDigit()
                .contentTransition(.numericText(value: NSDecimalNumber(decimal: value).doubleValue))
                .help("TCMB selling rate \(r.rate.formatted()) of \(r.effectiveDay.date.formatted(date: .abbreviated, time: .omitted))")
        } else {
            Text(rateFailed ? "\(code) rate unavailable" : " ").font(.body)
        }
    }

    @ViewBuilder private var gmailLine: some View {
        if scanning {
            Text("Scanning Gmail…") // the mark rides in an overlay: the line keeps the text's height, nothing shifts
                .padding(.leading, 20)
                .overlay(alignment: .leading) { FloatingMark() }
                .font(.caption).foregroundStyle(Theme.brand.opacity(0.7))
        } else if let problem = sync.problem {
            Text(problem).font(.caption).foregroundStyle(.red).lineLimit(2)
        } else if gmail.email != nil {
            Text(sync.lastScan.map { "Gmail scanned \($0.formatted(date: .omitted, time: .shortened))" } ?? "Gmail connected")
                .font(.caption).foregroundStyle(Theme.brand.opacity(0.7)) // status line, not a merchant: brand tint
        } else {
            Button("Connect Gmail in Settings…", action: openSettings)
                .buttonStyle(.link).font(.caption)
        }
    }
}

/// The month picker: a slip of the same paper that swells out of the chevron, months arriving one after another.
/// Hover or arrow keys move a sliding highlight; Return picks, Escape closes. Scrolls when the receipt is short.
private struct MonthMenu: View {
    @Binding var month: LocalDay
    let close: () -> Void

    private let months = (0..<12).map { LocalDay(Calendar.current.date(byAdding: .month, value: -$0, to: Date())!) }

    var body: some View {
        PaperMenu(label: "Months", titles: months.map { $0.date.formatted(.dateTime.month(.wide).year()) },
                  selected: months.firstIndex { $0.monthStart == month.monthStart }, width: 180,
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
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.black.opacity(0.08), lineWidth: 0.5))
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
            .foregroundStyle(lit == i ? Theme.paper : .primary)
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

/// A month's first Gmail scan: the receipt-mask silhouette bobs while receipts are read. Still with Reduce Motion.
private struct FirstScan: View {
    let month: LocalDay
    private static let words = ["Filching…", "Reading…", "Tallying…", "Sorting…", "Counting…"]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: MenuBarIcon.image) // vector: redrawn at this size, not scaled up
                .renderingMode(.template).resizable().frame(width: 48, height: 48)
                .foregroundStyle(Theme.brand)
                .phaseAnimator(reduceMotion ? [false] : [false, true]) { icon, up in
                    icon.offset(y: up ? -5 : 0).rotationEffect(.degrees(up ? -4 : 3))
                } animation: { _ in .easeInOut(duration: 0.55) }
                .accessibilityHidden(true)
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
        .accessibilityLabel("Reading \(month.date.formatted(.dateTime.month(.wide))) receipts")
    }
}

/// The receipt-mask silhouette drifting like a ghost while Gmail is scanned: a slow sway from its top, with
/// a gentle bob. Continuous (no stops between steps). Still with Reduce Motion.
private struct FloatingMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            Image(nsImage: MenuBarIcon.image)
                .renderingMode(.template).resizable().frame(width: 14, height: 14)
                .foregroundStyle(Theme.brand)
                .rotationEffect(.degrees(7 * sin(t * 2.2)), anchor: .top) // 2.9 s per sway
                .offset(x: 1.5 * sin(t * 2.2), y: -1.5 * (1 - cos(t * 4.4)) / 2) // bobs twice per sway
        }
        .accessibilityHidden(true)
    }
}
