import Charts
import FilchCore
import SwiftData
import SwiftUI

/// The details window (design/mocks/fis-warm-paper-vivid.png): the archive of months on the left, the chosen
/// month's categories and payments on the right. A payment's category can be changed here,
/// for its whole store. ponytail: other edits, search and review come in phase 3.
struct DetailsView: View {
    let openSettings: () -> Void
    @EnvironmentObject private var sync: Sync
    @Query(sort: [SortDescriptor(\LedgerEntry.day, order: .reverse), SortDescriptor(\LedgerEntry.createdAt, order: .reverse)])
    private var all: [LedgerEntry]
    @AppStorage(Closing.key) private var closing = LocalDay.calendarMonths
    @State private var month: LocalDay? = LocalDay(Date()).period(closing: Closing.day)
    @State private var store: String? // nil = every store
    @AppStorage("archiveWidth") private var archiveWidth = 240.0
    @AppStorage("archiveWideWidth") private var lastWide = 240.0 // where the sidebar button opens it back to
    @AppStorage(DarkTheme.key) private var theme = DarkTheme.dark
    @State private var dragStart: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let rail = 72.0, wide = 236.0...320.0 // wide's floor fits "September · 12 payments · ₺12,6k" on one line

    /// Where a dragged sidebar lands: a rail of tiles or the wide archive, never in between.
    static func snap(_ width: Double) -> Double {
        width < (rail + wide.lowerBound) / 2 ? rail : min(max(width, wide.lowerBound), wide.upperBound)
    }

    var body: some View {
        var byMonth = Dictionary(grouping: all) { $0.localDay.period(closing: closing) }
        let now = LocalDay(Date()).period(closing: closing)
        if byMonth[now] == nil { byMonth[now] = [] } // this month is always there, payments or not

        let width = Self.snap(archiveWidth)
        let shown = byMonth.mapValues { Self.filter($0, store: store) } // months stay listed, even with no match
        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                Archive(byMonth: shown, closing: closing, selection: $month, compact: width == Self.rail)
                Button(action: toggleArchive) {
                    Image(systemName: "sidebar.left").font(.system(size: 15)).frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut("s", modifiers: [.command, .control]) // macOS's own sidebar shortcut
                .help("Toggle sidebar (⌃⌘S)")
                .accessibilityLabel("Toggle Sidebar")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, (Self.rail - 32) / 2).padding(.bottom, 10) // the rail's center, in both widths: it never moves
            }
            .frame(width: width)
            .clipped() // months scroll away below the title bar, not over the window buttons
            .overlay(alignment: .trailing) { resizeHandle(width) }
            Group {
                if let month {
                    MonthDetail(month: month, entries: shown[month] ?? [], whole: byMonth[month] ?? [],
                                stores: Self.stores(byMonth[month] ?? [], keeping: store), store: $store, openSettings: openSettings)
                } else {
                    Text("Choose a month").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) // the archive wraps around it
            .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
            .padding([.top, .bottom, .trailing], 8)
        }
        .background(theme.rail)
        .onChange(of: closing) { month = LocalDay(Date()).period(closing: closing) }
        .onChange(of: sync.isSample) { (month, store) = (LocalDay(Date()).period(closing: closing), nil) }
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: width)
        .frame(minWidth: 900, minHeight: 560)
    }
}

extension DetailsView {
    /// The stores on a receipt: the Reader joins several with " + " ("Zed+ + Maps").
    static func stores(of e: LedgerEntry) -> [String] { e.merchant.components(separatedBy: " + ") }

    /// The month's stores for the menu, plus the chosen one, so the filter still shows in a month without it.
    static func stores(_ entries: [LedgerEntry], keeping chosen: String? = nil) -> [String] {
        Set(entries.flatMap(stores(of:)) + [chosen].compactMap { $0 }).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// ponytail: a receipt shared by two stores counts in full under both; the ledger has no per-item amounts.
    static func filter(_ entries: [LedgerEntry], store: String?) -> [LedgerEntry] {
        guard let store else { return entries }
        return entries.filter { stores(of: $0).contains(store) }
    }

    /// Reads the stored width itself, not a captured one.
    fileprivate func toggleArchive() {
        let width = Self.snap(archiveWidth)
        if width == Self.rail {
            archiveWidth = lastWide
        } else {
            lastWide = width
            archiveWidth = Self.rail
        }
    }

    /// The archive's right edge: drag to resize the wide archive, or below halfway to fold it into the rail.
    fileprivate func resizeHandle(_ width: Double) -> some View {
        Color.clear
            .frame(width: 10)
            .contentShape(Rectangle())
            .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let start = dragStart ?? width
                    dragStart = start
                    archiveWidth = Self.snap(start + drag.translation.width)
                }
                .onEnded { _ in dragStart = nil })
            .offset(x: 5)
            .accessibilityHidden(true)
    }
}

/// The month archive. Wide: a month tile, the name, the payment count and a short total. Rail: the tiles only.
/// ↑↓ move the selection.
private struct Archive: View {
    let byMonth: [LocalDay: [LedgerEntry]]
    let closing: Int
    @Binding var selection: LocalDay?
    let compact: Bool
    @State private var hovered: LocalDay?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let months = byMonth.keys.sorted(by: >)
        let years = Dictionary(grouping: months, by: \.year).sorted { $0.key > $1.key }
        ScrollView {
            VStack(alignment: compact ? .center : .leading, spacing: 2) {
                ForEach(years, id: \.key) { year, inYear in
                    Text(String(year)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal, compact ? 0 : 8).padding(.top, 10).padding(.bottom, 4)
                    ForEach(inYear, id: \.self) { row($0) }
                }
            }
            .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
            .padding(.horizontal, compact ? 6 : 10)
            .padding(.bottom, 10)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.downArrow) { step(1, in: months) }
        .onKeyPress(.upArrow) { step(-1, in: months) }
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: compact)
        .animation(reduceMotion ? nil : .smooth(duration: 0.15), value: hovered)
    }

    private func row(_ m: LocalDay) -> some View {
        let entries = byMonth[m] ?? [], total = MonthTotal(entries), selected = m == selection
        return Button { selection = m } label: {
            HStack(spacing: 10) {
                Text(m.date, format: .dateTime.month(.abbreviated))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Theme.onBrand : .primary)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(selected ? Theme.brand : .primary.opacity(hovered == m ? 0.1 : 0.06)))
                if !compact {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.title(closing: closing, year: false)).fontWeight(.medium).lineLimit(1)
                            .font(closing < LocalDay.calendarMonths ? .callout : .body).minimumScaleFactor(0.85) // "14 Nov – 13 Dec" fits
                        Text("^[\(entries.count) payment](inflect: true)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if total.pending > 0 { Image(systemName: "clock").font(.caption).foregroundStyle(.secondary) }
                    Text(shortLira(total.net)).font(.callout.weight(.semibold)).monospacedDigit().fixedSize()
                        .foregroundStyle(selected ? .primary : .secondary)
                }
            }
            .padding(compact ? 2 : 6)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(!compact && (selected || hovered == m) ? Color.primary.opacity(selected ? 0.07 : 0.04) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? m : (hovered == m ? nil : hovered) }
        .help(compact ? "\(m.title(closing: closing)) · \(entries.count) · \(total.net.formatted(.currency(code: "TRY")))" : "")
        .accessibilityLabel("\(m.title(closing: closing)), \(entries.count) payments, \(total.net.formatted(.currency(code: "TRY")))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func step(_ by: Int, in months: [LocalDay]) -> KeyPress.Result {
        let i = selection.flatMap(months.firstIndex(of:)) ?? -by
        selection = months[min(max(i + by, 0), months.count - 1)]
        return .handled
    }
}

/// ₺640 · ₺1k · ₺12,6k: whole lira under a thousand, thousands with at most one decimal.
func shortLira(_ value: Decimal, locale: Locale = .current) -> String {
    let lira = NSDecimalNumber(decimal: value).doubleValue
    return abs(lira) < 1000 ? "₺" + lira.formatted(.number.precision(.fractionLength(0)).locale(locale))
        : "₺" + (lira / 1000).formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + "k"
}

/// One category's share of the month, in TRY.
struct Slice: Equatable {
    let name: String
    let value: Decimal

    /// Per category in chart order. Unknown or missing categories count as Other; payments still
    /// waiting for a rate are left out, and so is a category whose refunds cancel it out.
    static func of(_ entries: [LedgerEntry], rules: CategoryRules = CategoryRules()) -> [Slice] {
        let sums = Dictionary(grouping: entries) { category($0, rules: rules) }
            .mapValues { $0.compactMap(\.signedTRY).reduce(0, +) }
        return rules.categories.compactMap { c in sums[c].flatMap { $0 > 0 ? Slice(name: c, value: $0) : nil } }
    }

    /// The entry's category as charted: the user's choice for the store, else the reader's. Unknown or missing → Other.
    static func category(_ e: LedgerEntry, rules: CategoryRules = CategoryRules()) -> String {
        (rules[e.merchant] ?? e.category).flatMap { rules.categories.contains($0) ? $0 : nil } ?? "Other"
    }

    /// The slice under a point on the ring, as a fraction of a turn clockwise from 12 o'clock (how Charts draws it).
    static func at(fraction: Double, in slices: [Slice]) -> Slice? {
        let sum = slices.reduce(0) { $0 + $1.value }
        guard sum > 0 else { return nil }
        var start: Decimal = 0
        for s in slices {
            start += s.value
            if Decimal(fraction) < start / sum { return s }
        }
        return slices.last
    }

    var double: Double { NSDecimalNumber(decimal: value).doubleValue }
}

private struct MonthDetail: View {
    let month: LocalDay
    let entries: [LedgerEntry] // what the store filter lets through
    let whole: [LedgerEntry]   // the full month: what Share exports, whatever the filter
    let stores: [String]
    @Binding var store: String?
    let openSettings: () -> Void
    @EnvironmentObject private var sync: Sync
    @Query(MailSource.allHeld) private var held: [MailSource]
    @State private var hovered: String?
    @State private var hoveredRow: PersistentIdentifier?
    @State private var naming: String? // the store getting a new category, while its name is typed
    @State private var newCategory = ""
    @State private var choosingPalette = false
    @State private var choosingStore = false
    @State private var storeLit = false
    @State private var receiptLit = false
    @AppStorage(Closing.key) private var closing = LocalDay.calendarMonths
    @AppStorage(ChartPalette.key) private var palette = ChartPalette.vivid
    @AppStorage(CategoryRules.key) private var rules = CategoryRules()
    @AppStorage(DarkTheme.key) private var theme = DarkTheme.dark
    @State private var refreshing = false
    @State private var receiptNote: String? // what adding a receipt did, shown once
    @State private var readingReceipts = false
    @AppStorage(Display.large) private var large = "TRY"
    @AppStorage(Display.small) private var small = "USD"
    @State private var rate: TCMB.Resolved? // today's, for the panel's other currency
    /// The panel's currency that isn't TRY (its small one first), or nil when both are TRY.
    private var other: String? { [small, large].first { $0 != "TRY" } }
    /// A TRY amount in `other`, as the panel shows it: at today's TCMB rate.
    private func inOther(_ value: Decimal) -> Decimal? {
        guard other != nil, let rate, rate.rate > 0 else { return nil }
        return Money.round(value / rate.rate, scale: 2)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let ring = 0.64 // inner radius of the donut, as a share of the outer one
    private var total: MonthTotal { MonthTotal(entries) }
    private var scanning: Bool { refreshing || sync.running }
    /// Where the month's payments came from: "Gmail + Statement + Receipt".
    private var sources: String {
        let found = Set(whole.map { Self.fileSource($0) ?? "Gmail" })
        return ["Gmail", "Statement", "Receipt"].filter(found.contains).joined(separator: " + ")
    }

    var body: some View {
        let slices = Slice.of(entries, rules: rules)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) { // the sources sit on the title's baseline
                    Text(month.title(closing: closing, year: closing == LocalDay.calendarMonths)).lineLimit(1) // a card period is long; the sidebar has its year
                        .font(.system(size: 26, weight: .bold)).layoutPriority(1) // a long store name gives way first
                    if !sources.isEmpty {
                        Text(sources).font(.system(size: 11, weight: .light)).foregroundStyle(Theme.brand).lineLimit(1)
                            .accessibilityLabel("From \(sources)")
                    }
                    Spacer()
                    HStack(spacing: 8) { receiptButton; storeButton }.layoutPriority(0.5) // whole before the sources get room
                }
                if !held.isEmpty { heldReceipts.padding(.top, 18) }
                if entries.isEmpty {
                    Text(sync.current == month && whole.isEmpty ? "Reading this month's receipts…"
                         : store.map { "No \($0) payments this month." } ?? "No payments this month.")
                        .foregroundStyle(.secondary).padding(.top, 12)
                } else {
                    HStack(spacing: 36) {
                        // One chart per month, store and set of rules: Charts traps (EXC_BREAKPOINT in its renderer) when it animates
                        // one set of slices into another, so they cross-fade instead of morphing.
                        donut(slices).id("\(month)|\(store ?? "")|\(rules.rawValue)|\(sync.isSample)").transition(.opacity).frame(width: 180, height: 180)
                        legend(slices)
                    }
                    .padding(.top, 22)
                    ledger.padding(.top, 24)
                }
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity) // the scroll view spans the column: its bar sits at the window edge
        }
        .overlayPreferenceValue(StoreButtonBounds.self) { anchor in
            GeometryReader { g in
                if let anchor { storeMenu(under: g[anchor], in: g.size) }
            }
        }
        .onChange(of: month) { showStores(false) }
        .alert("New Category", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }), presenting: naming) { store in
            TextField("Name", text: $newCategory)
            Button("Add") { rules[store] = newCategory; newCategory = "" }
            Button("Cancel", role: .cancel) { newCategory = "" }
        } message: { store in
            Text("Every \(store) payment moves there, and so will the next ones.")
        }
        .contentMargins(.vertical, 14, for: .scrollIndicators) // the bar ends before the panel's rounded corners cut it
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: hovered)
        .animation(reduceMotion ? nil : .smooth(duration: 0.15), value: hoveredRow)
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: palette)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: month) // rows, ring and totals glide between months
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: store)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: rules)
        .dropDestination(for: URL.self) { urls, _ in
            let pdfs = urls.filter { $0.pathExtension.lowercased() == "pdf" }
            Task { await addReceipts(pdfs) }
            return !pdfs.isEmpty
        }
        .fileImporter(isPresented: $sync.choosingReceipt, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
            Task { await addReceipts((try? result.get()) ?? []) }
        }
        .overlay {
            if readingReceipts { // the same mark as a Gmail scan, over the month until the PDFs are read
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    FirstScan(label: "Reading receipts").frame(width: 220).padding(.vertical, 18)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.panel)
                            .shadow(color: .black.opacity(0.2), radius: 16, y: 6))
                }
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: readingReceipts)
        .alert("Receipts", isPresented: Binding(get: { receiptNote != nil }, set: { if !$0 { receiptNote = nil } })) {
            Button("OK") {}
        } message: {
            Text(receiptNote ?? "")
        }
        .toolbar {
            ToolbarItemGroup {
                Button { choosingPalette.toggle() } label: { Label("Colors", systemImage: "paintpalette") }
                    .help("Chart colors")
                    .popover(isPresented: $choosingPalette, arrowEdge: .bottom) { PalettePicker(palette: $palette) }
                ShareMenu(month: month, entries: whole)
                .help("Share this month (all stores)")
                .disabled(whole.isEmpty)
                Button {
                    refreshing = true
                    Task {
                        async let minimum: () = (try? Task.sleep(for: .seconds(3))) ?? ()
                        await sync.importMonth(month)
                        await minimum // same promise as the panel: a refresh looks like one
                        refreshing = false
                    }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise").modifier(Spin(active: scanning))
                }
                .help("Refresh this month from Gmail")
                .disabled(scanning)
                Button(action: openSettings) { Label("Settings", systemImage: "gearshape") }
                    .keyboardShortcut(",", modifiers: .command)
                    .help("Settings (⌘,)")
            }
        }
        .task(id: other) { rate = nil; if let other { rate = try? await RateBook().resolve(other, on: LocalDay(Date())) } }
    }

    /// Picker URLs can be security-scoped; asking for access is harmless when they aren't.
    private func addReceipts(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        readingReceipts = true
        defer { readingReceipts = false }
        var notes: [String] = []
        async let minimum: () = (try? Task.sleep(for: .seconds(3))) ?? () // as a refresh: the mark never just flashes by
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            notes.append(await sync.addReceipt(url))
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        await minimum
        if !notes.isEmpty { receiptNote = notes.joined(separator: "\n") }
    }

    /// Shaped like the store button beside it.
    private var receiptButton: some View {
        Button { sync.choosingReceipt = true } label: {
            Label("Add Receipt", systemImage: "doc.badge.plus")
                .font(.callout.weight(.medium))
                .foregroundStyle(receiptLit ? Theme.onBrand : .primary)
                .padding(.horizontal, 12).frame(height: 28)
                .background(alignment: .bottom) { // hover: blue rises from the bottom
                    ZStack(alignment: .bottom) {
                        Color.primary.opacity(0.06)
                        Theme.brand.frame(height: receiptLit ? 28 : 0)
                    }
                    .clipShape(Capsule())
                }
                .contentShape(Capsule())
                .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: receiptLit)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { receiptLit = $0 }
        .keyboardShortcut("o")
        .help("Add a PDF receipt or card statement (or drop one on this window)")
    }

    /// Filled like the chosen month's tile while a filter is on, so a partial total never passes for the whole.
    private var storeButton: some View {
        Button { showStores(!choosingStore) } label: {
            HStack(spacing: 6) {
                Text(store ?? "All Stores").lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(choosingStore ? 180 : 0))
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(store == nil ? .primary : Theme.onBrand)
            .padding(.horizontal, 12).frame(height: 28)
            .background(Capsule().fill(store == nil ? .primary.opacity(storeLit || choosingStore ? 0.1 : 0.06) : Theme.brand))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { storeLit = $0 }
        .anchorPreference(key: StoreButtonBounds.self, value: .bounds) { $0 }
        .help("Show one store's payments, in every month")
        .accessibilityLabel("Store")
        .accessibilityValue(store ?? "All Stores")
    }

    private func storeMenu(under button: CGRect, in size: CGSize) -> some View {
        ZStack(alignment: .topTrailing) {
            if choosingStore {
                Color.clear.contentShape(Rectangle()) // a click anywhere else on the month closes it
                    .onTapGesture { showStores(false) }
                    .accessibilityHidden(true)
                PaperMenu(label: "Stores", titles: ["All Stores"] + stores,
                          selected: store.map { (stores.firstIndex(of: $0) ?? -1) + 1 } ?? 0, width: 240,
                          pick: { store = $0 == 0 ? nil : stores[$0 - 1] }, close: { showStores(false) })
                    .padding(.top, button.maxY + 6)
                    .padding(.trailing, size.width - button.maxX)
                    .padding(.bottom, 16)
                    .frame(width: size.width, height: size.height, alignment: .topTrailing)
                    .transition(PaperMenu.transition(from: UnitPoint(x: button.maxX / size.width, y: button.maxY / size.height),
                                                     reduceMotion: reduceMotion))
            }
        }
    }

    private func showStores(_ show: Bool) {
        withAnimation(PaperMenu.animation(opening: show, reduceMotion: reduceMotion)) { choosingStore = show }
    }

    private func donut(_ slices: [Slice]) -> some View {
        let focus = slices.first { $0.name == hovered }
        return Chart(slices, id: \.name) { s in
            SectorMark(angle: .value("TRY", s.double), innerRadius: .ratio(Self.ring), angularInset: 1.5)
                .cornerRadius(4)
                .foregroundStyle(Theme.color(of: s.name, in: palette, rules: rules))
                .opacity(hovered == nil || hovered == s.name ? 1 : 0.3)
        }
        .chartLegend(.hidden)
        .overlay {
            VStack(spacing: 2) {
                Text(focus?.name ?? "Total").font(.caption).foregroundStyle(.secondary)
                let shown = focus?.value ?? total.net
                Text(shown, format: .currency(code: "TRY"))
                    .font(.system(size: 16, weight: .semibold)).monospacedDigit()
                    .contentTransition(.numericText(value: NSDecimalNumber(decimal: shown).doubleValue))
                if let other, let converted = inOther(shown) {
                    Text(converted, format: .currency(code: other)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        .contentTransition(.numericText(value: NSDecimalNumber(decimal: converted).doubleValue))
                }
            }
            .allowsHitTesting(false)
        }
        .overlay {
            GeometryReader { g in
                Color.clear.contentShape(Circle()).onContinuousHover { phase in
                    guard case .active(let p) = phase else { hovered = nil; return }
                    let dx = p.x - g.size.width / 2, dy = p.y - g.size.height / 2
                    let r = hypot(dx, dy), outer = min(g.size.width, g.size.height) / 2
                    guard r <= outer, r >= outer * Self.ring else { hovered = nil; return }
                    let turn = atan2(dx, -dy) / (2 * .pi) // 0 at 12 o'clock, clockwise
                    hovered = Slice.at(fraction: turn < 0 ? turn + 1 : turn, in: slices)?.name
                }
            }
        }
        .accessibilityHidden(true) // the legend beside it reads out every category
    }

    private func legend(_ slices: [Slice]) -> some View {
        let sum = slices.reduce(0) { $0 + $1.value }
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 0) { // centered: dots sit on the text line
            ForEach(slices, id: \.name) { s in
                GridRow {
                    Circle().fill(Theme.color(of: s.name, in: palette, rules: rules)).frame(width: 9, height: 9)
                    Text(s.name).frame(maxWidth: .infinity, alignment: .leading)
                    Text(s.value, format: .currency(code: "TRY")).monospacedDigit().gridColumnAlignment(.trailing)
                    Text((s.value / sum), format: .percent.precision(.fractionLength(0)))
                        .foregroundStyle(.secondary).monospacedDigit().gridColumnAlignment(.trailing)
                }
                .padding(.vertical, 7)
                .opacity(hovered == nil || hovered == s.name ? 1 : 0.45)
                .contentShape(Rectangle())
                .onHover { hovered = $0 ? s.name : nil }
                if s != slices.last { Divider().gridCellUnsizedAxes(.horizontal) }
            }
        }
        .frame(maxWidth: 360)
    }

    /// Receipts from senders Gmail couldn't confirm, whatever their month: shown until the user decides.
    private var heldReceipts: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Are these yours?").font(.headline)
                Text("Gmail couldn't confirm who sent them, so they aren't in any total yet.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(held) { source in
                if let h = source.held {
                    Divider()
                    HStack(spacing: 14) {
                        Text(h.day.date, format: .dateTime.day().month(.abbreviated))
                            .monospacedDigit().foregroundStyle(.secondary).frame(width: 54, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(h.receipt.merchant).fontWeight(.medium)
                            Text(h.from).font(.caption).foregroundStyle(.secondary).truncationMode(.middle)
                        }
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        Text(h.receipt.amount * (h.receipt.isRefund ? -1 : 1), format: .currency(code: h.receipt.currency))
                            .fontWeight(.semibold).monospacedDigit()
                        Button("Add") { Task { await sync.decide(source, add: true) } }
                            .accessibilityLabel("Add \(h.receipt.merchant)")
                        Button("Ignore") { Task { await sync.decide(source, add: false) } }
                            .accessibilityLabel("Ignore \(h.receipt.merchant)")
                    }
                }
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.primary.opacity(0.1), lineWidth: 0.5))
    }

    /// Every payment of the month on a receipt card, its tip pointing up at the donut.
    private var ledger: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Payments").font(.headline)
                Spacer()
                Text("^[\(entries.count) payment](inflect: true)").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10).padding(.bottom, 8)
            let foreign = entries.contains { $0.currency != "TRY" } // the original-amount column only when needed
            ForEach(entries) { e in
                row(e, foreign: foreign).transition(.opacity.combined(with: .offset(y: 6)))
            }
            Dashes().stroke(.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(height: 1).padding(.horizontal, 10).padding(.vertical, 12)
            HStack(alignment: .firstTextBaseline) {
                Text("Total").font(.headline)
                Spacer()
                if let other, let converted = inOther(total.net) {
                    Text(converted, format: .currency(code: other)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                        .contentTransition(.numericText(value: NSDecimalNumber(decimal: converted).doubleValue))
                }
                Text(total.net, format: .currency(code: "TRY")).font(.system(size: 17, weight: .bold)).monospacedDigit()
                    .contentTransition(.numericText(value: NSDecimalNumber(decimal: total.net).doubleValue))
            }
            .padding(.horizontal, 10)
            if total.pending > 0 {
                Label("\(total.pending) waiting for an exchange rate", systemImage: "clock")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.top, 6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 16 + ReceiptShape.pointer)
        .padding(.bottom, 16 + ReceiptShape.tooth)
        .background(ReceiptShape(pointerX: 90).fill(theme.card).shadow(color: .black.opacity(0.12), radius: 14, y: 6))
        .overlay(ReceiptShape(pointerX: 90).stroke(.primary.opacity(0.1), lineWidth: 0.5))
    }

    /// date · merchant · category · original amount (foreign only) · TRY. Fixed columns, so rows can light up.
    private func row(_ e: LedgerEntry, foreign: Bool) -> some View {
        let category = Slice.category(e, rules: rules)
        return HStack(spacing: 14) {
            Text(e.localDay.date, format: .dateTime.day().month(.abbreviated))
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 54, alignment: .leading)
            HStack(spacing: 6) {
                Text(e.merchant).fontWeight(.medium).lineLimit(1)
                if let file = Self.fileSource(e) { // added from a PDF, not read from Gmail
                    Text(file).font(.caption).foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(.primary.opacity(0.06)))
                        .fixedSize()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1) // the name keeps its room; other columns are fixed
            categoryMenu(e, category).frame(width: 116, alignment: .leading)
            if foreign {
                Text(e.currency == "TRY" ? "" : e.originalAmount.formatted(.currency(code: e.currency)))
                    .foregroundStyle(.secondary).monospacedDigit().frame(width: 70, alignment: .trailing)
            }
            Group {
                if let value = e.signedTRY {
                    Text(value, format: .currency(code: "TRY"))
                } else {
                    Label("rate pending", systemImage: "clock").labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }
            .fontWeight(.semibold).monospacedDigit().frame(width: 88, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.primary.opacity(hoveredRow == e.id ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { over in
            if over { hoveredRow = e.id } else if hoveredRow == e.id { hoveredRow = nil } // the next row may report first
        }
        .opacity((hovered == nil || hovered == category) && sharesHoveredStore(e) ? 1 : 0.35)
        .help(e.currency == "TRY" && e.signedTRY.map { abs($0) != e.originalAmount } == true
              ? "Receipt \(e.originalAmount.formatted(.currency(code: "TRY"))), card charged \((e.signedTRY.map(abs) ?? 0).formatted(.currency(code: "TRY")))"
              : e.rate.map { "\(e.originalAmount.formatted(.currency(code: e.currency))) at TCMB \($0) of \(e.rateDay ?? "")"
            + (e.rateProvisional ? " (nearest available; updates when that day's rate is fetched)" : "") } ?? (e.tryKurus == nil ? "Waiting for an exchange rate" : "")) // TRY needs no rate
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            ForEach(rules.categories, id: \.self) { c in Button("Move \(e.merchant) to \(c)") { rules[e.merchant] = c } }
            Button("New category for \(e.merchant)") { naming = e.merchant }
        }
    }

    static func fileSource(_ e: LedgerEntry) -> String? {
        let file = Importer.fileAccount + "|"
        guard e.sourceKey.hasPrefix(file) else { return nil }
        return e.sourceKey.hasPrefix(file + "statement|") ? "Statement" : "Receipt"
    }

    /// With the pointer on a payment, the others to its store stay lit and the rest dim.
    private func sharesHoveredStore(_ e: LedgerEntry) -> Bool {
        guard let over = entries.first(where: { $0.id == hoveredRow }) else { return true }
        return !Set(DetailsView.stores(of: over)).isDisjoint(with: DetailsView.stores(of: e))
    }

    /// The category, and a menu to change it for every payment to this store, past and future.
    private func categoryMenu(_ e: LedgerEntry, _ category: String) -> some View {
        Menu {
            Section("All \(e.merchant) payments") {
                Picker("Category", selection: Binding(get: { category }, set: { rules[e.merchant] = $0 })) {
                    ForEach(rules.categories, id: \.self) { Text($0) }
                }
                .pickerStyle(.inline).labelsHidden()
            }
            Button("New Category…") { naming = e.merchant }
            if rules.isOwn(e.merchant) {
                Button("Let Filch Decide") { rules[e.merchant] = nil }
            }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(Theme.color(of: category, in: palette, rules: rules)).frame(width: 7, height: 7)
                Text(category)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).opacity(hoveredRow == e.id ? 1 : 0)
            }
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("Change the category of every \(e.merchant) payment")
    }
}

/// Where the store button sits, so its menu opens right under it.
private struct StoreButtonBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// Palette strips, like a swatch book: pick one and the chart, legend and rows recolor in place.
private struct PalettePicker: View {
    @Binding var palette: ChartPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Chart Colors").font(.headline)
            ForEach(ChartPalette.allCases) { p in
                Button { palette = p } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 0) {
                            ForEach(p.colors.indices.dropLast(), id: \.self) { p.colors[$0] }
                        }
                        .frame(width: 220, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(p == palette ? Color.accentColor : .black.opacity(0.1), lineWidth: p == palette ? 2 : 0.5)
                        }
                        HStack {
                            Text(p.title)
                            Spacer()
                            if p == palette { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                        .font(.callout)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(p.title)
                .accessibilityAddTraits(p == palette ? .isSelected : [])
            }
        }
        .padding(16)
    }
}

/// The receipt's dashed rule above the total.
private struct Dashes: Shape {
    func path(in r: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) }
    }
}
