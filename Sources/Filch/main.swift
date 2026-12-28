import AppKit
import FilchCore
import SwiftUI

// Menu bar app, no Dock icon. AppKit owns the status item and windows; SwiftUI draws their contents.
// A borderless panel (not MenuBarExtra / NSPopover) because the receipt's own shape is the window edge:
// rounded top with a pointer, zigzag bottom.

final class ReceiptPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var onEscape: () -> Void = {}
    override func cancelOperation(_ sender: Any?) { onEscape() } // Escape
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var panel: ReceiptPanel!
    private var panelContent: NSHostingController<AnyView>!
    private var outsideClick: Any?
    private var following: Task<Void, Never>?
    private var windows: [String: NSWindow] = [:]
    let gmail = GmailConnection()
    private var store: LedgerStore!
    private var sync: Sync!

    func applicationDidFinishLaunching(_ note: Notification) {
        URLCache.shared.removeAllCachedResponses() // builds before 2026-12-13 left mails in there; now only TCMB's rates
        Export.clear()
        do {
            store = try LedgerStore()
        } catch {
            // Never recreate the store on failure: that would silently drop the user's ledger.
            let alert = NSAlert()
            alert.messageText = "Filch couldn't open its ledger"
            alert.informativeText = "\(error.localizedDescription)\n\nYour data in ~/Library/Containers/com.yucesoymert.filch was left untouched."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        sync = Sync(store: store, gmail: gmail)
        if UserDefaults.standard.bool(forKey: "sample") { sync.showSample(true) } // open Filch.app --args -sample YES
        Task { // this month, then last month (receipts that arrive late). ponytail: scheduled sync is phase 3
            let now = LocalDay(Date()).period(closing: Closing.day)
            await sync.importMonth(now)
            await sync.importMonth(now.adding(months: -1))
        }

        statusItem.button?.image = MenuBarIcon.image
        statusItem.button?.setAccessibilityLabel("Filch")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)

        panel = ReceiptPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: true)
        panel.onEscape = { [weak self] in self?.closePanel() }
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panelContent = NSHostingController(rootView: AnyView(PanelView(
            openDetails: { [weak self] in self?.show("details") },
            openSettings: { [weak self] in self?.show("settings") }
        ).modifier(OpenLedger()).environmentObject(gmail).environmentObject(sync)))
        panelContent.sizingOptions = []
        panel.contentViewController = panelContent
        NotificationCenter.default.addObserver(forName: .panelResized, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.panel.isVisible == true { self?.followContent() } }
        }
    }

    @objc private func togglePanel() {
        panel.isVisible ? closePanel() : openPanel()
    }

    private func openPanel() {
        guard let x = fitPanel() else { return }
        NotificationCenter.default.post(name: .panelPointer, object: x)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(nil) // no focus ring on open; Tab still reaches every control
        panel.invalidateShadow()
        // Clicks in other apps close it. Our own menus/share sheet don't, so sharing from the panel works.
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePanel()
        }
    }

    /// Height 0 asks the receipt for its own height (HangFromTop).
    private var fittingSize: CGSize { panelContent.sizeThatFits(in: CGSize(width: 340, height: 0)) }

    /// The receipt changed height, maybe animated. The window grows at once but shrinks only when the animation
    /// (0.35 s) is over, so it never cuts the paper; what it has too much is see-through. The shadow follows.
    private func followContent() {
        if fittingSize.height > panel.frame.height { fitPanel() }
        following?.cancel()
        following = Task {
            let end = Date().addingTimeInterval(0.45)
            while Date() < end {
                panel.invalidateShadow()
                try? await Task.sleep(for: .milliseconds(16))
                if Task.isCancelled { return }
            }
            fitPanel()
        }
    }

    /// Sizes the panel to its content, centered under the icon with its top edge just below it, inside the
    /// icon's screen. Returns the icon's x inside the panel, for the pointer.
    @discardableResult private func fitPanel() -> CGFloat? {
        guard let button = statusItem.button, let buttonWindow = button.window else { return nil }
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let size = fittingSize
        let screen = buttonWindow.screen?.visibleFrame ?? .zero
        var x = anchor.midX - size.width / 2
        x = min(max(x, screen.minX + 8), screen.maxX - size.width - 8)
        panel.setFrame(NSRect(x: x, y: anchor.minY - size.height - 4, width: size.width, height: size.height),
                       display: true)
        panel.invalidateShadow()
        return anchor.midX - x
    }

    private func closePanel() {
        panel.orderOut(nil)
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        outsideClick = nil
    }

    func show(_ id: String) {
        closePanel()
        let window = windows[id] ?? makeWindow(id)
        windows[id] = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow(_ id: String) -> NSWindow {
        let root: AnyView = id == "settings"
            ? AnyView(SettingsView().environmentObject(gmail).environmentObject(sync))
            : AnyView(DetailsView(openSettings: { [weak self] in self?.show("settings") }).modifier(OpenLedger()).environmentObject(sync))
        let host = NSHostingController(rootView: root)
        host.sceneBridgingOptions = [.toolbars, .title] // SwiftUI .toolbar / title reach the AppKit window
        let window = NSWindow(contentViewController: host)
        window.title = id == "settings" ? "Filch Settings" : "Filch"
        if id == "settings" {
            window.styleMask.remove(.resizable)
        } else { // the theme's own background runs up behind the title bar
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
        }
        window.isReleasedWhenClosed = false
        if !window.setFrameUsingName(id) { window.center() }
        window.setFrameAutosaveName(id) // reopens where it was left, on the same display
        return window
    }
}

/// Points the queries inside at the ledger Sync shows.
struct OpenLedger: ViewModifier {
    @EnvironmentObject private var sync: Sync
    func body(content: Content) -> some View { content.modelContainer(sync.store.container) }
}

extension Notification.Name {
    /// Posted with the pointer's x offset inside the panel, so the receipt's tip sits under the icon.
    static let panelPointer = Notification.Name("FilchPanelPointer")
    static let panelResized = Notification.Name("FilchPanelResized")
}

/// Monochrome template of the app icon (design/icons/receipt-mask-icon-square.svg), drawn from its geometry.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            // SVG receipt body spans x 263…925, y 199…1039.5; scale it to 16 pt tall, centered.
            let s: CGFloat = 16 / 840, ox = (18 - 662 * s) / 2, oy: CGFloat = 1
            func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: ox + (x - 263) * s, y: oy + (y - 199) * s) }
            let body = NSBezierPath()
            body.move(to: p(263, 1033))
            body.appendArc(from: p(263, 199), to: p(925, 199), radius: 78 * s)
            body.appendArc(from: p(925, 199), to: p(925, 1033), radius: 78 * s)
            for (x, y) in [(925.0, 1033.0), (838.5, 971), (756.5, 1035), (675.5, 971), (594, 1035),
                           (512.5, 971), (431.5, 1035), (349.5, 971), (263, 1033)] { body.line(to: p(x, y)) }
            body.close()
            NSColor.black.setFill()
            body.fill()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            for (x, y, w, h, r) in [(344.0, 436.5, 240.0, 58.0, 29.0), (604, 436.5, 240, 58, 29), (474, 592.5, 240, 102, 37)] {
                NSBezierPath(roundedRect: NSRect(origin: p(x, y), size: NSSize(width: w * s, height: h * s)),
                             xRadius: r * s, yRadius: r * s).fill()
            }
            for cx in [263.0, 925] {
                let c = p(cx, 840), r = 30 * s
                NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }()
}

MainActor.assumeIsolated { // top-level code runs on the main thread
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.run()
}
