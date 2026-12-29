import FilchCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var gmail: GmailConnection
    @EnvironmentObject private var sync: Sync
    @State private var dropTargeted = false
    @AppStorage(Display.large) private var large = "TRY"
    @AppStorage(Display.small) private var small = "USD"
    @AppStorage(Closing.key) private var closing = LocalDay.calendarMonths
    @AppStorage(DarkTheme.key) private var theme = DarkTheme.dark
    private let guide = URL(string: "https://github.com/yucesoymert/filch/blob/main/docs/gmail-setup.md")!

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Dark mode theme", selection: $theme) { ForEach(DarkTheme.allCases) { Text($0.title) } }
            }
            Section {
                Picker("Statement closing day", selection: $closing) {
                    Text("None (calendar month)").tag(LocalDay.calendarMonths)
                    ForEach(1..<LocalDay.calendarMonths, id: \.self) { Text("Day \($0)").tag($0) }
                }
            } header: {
                Text("Period")
            } footer: {
                footer(closing < LocalDay.calendarMonths
                    ? "Now showing \(LocalDay(Date()).period(closing: closing).title(closing: closing)). The closing day is the last day of a period, as on a card statement."
                    : "Pick your card's closing day to see spending by statement period instead.")
            }
            Section {
                currencyPicker("Main currency", $large, other: small)
                currencyPicker("Second currency", $small, other: large)
            } header: {
                Text("Panel Total")
            } footer: {
                footer("Converted at the latest TCMB selling rate. Click the total in the panel to swap the two.")
            }
            Section {
                if let email = gmail.email {
                    HStack(spacing: 12) { // not LabeledContent: it cuts the address short to keep room for the label
                        Text("Connected")
                        Spacer()
                        Text(email).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Button("Disconnect", role: .destructive) { Task { await gmail.disconnect() } }
                    }
                } else if gmail.hasClient {
                    Text("Client file saved. Connect to open Google's consent screen in your browser.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Connect Gmail…") {
                            Task {
                                await gmail.connect()
                                if gmail.email != nil { sync.showSample(false) }
                                await sync.importMonth(LocalDay(Date()).period(closing: closing)) // first import: this month
                            }
                        }
                        .keyboardShortcut(.defaultAction)
                        Spacer()
                        Button("Replace Client File…", action: chooseFile)
                    }
                } else {
                    dropZone
                }
                if gmail.busy { ProgressView().controlSize(.small) }
                if let status = gmail.status { Text(status).foregroundStyle(.red).font(.callout) }
            } header: {
                Text("Gmail")
            } footer: {
                footer("Read-only. Filch uses your own Google client, so your mail goes only between Google and this Mac.")
            }
            Section {
                Link("Buy Me a Coffee", destination: URL(string: "https://buymeacoffee.com/mertyucesoy")!)
            } footer: {
                footer("Filch is free and stays free. This opens your browser.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A grouped form sets footers flush right; this lines them up with the section titles and row labels.
    private func footer(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 10)
    }

    /// Leaves out the other picker's currency: the same one twice would show one total two times.
    private func currencyPicker(_ label: String, _ selection: Binding<String>, other: String) -> some View {
        Picker(label, selection: selection) {
            ForEach(Display.currencies.filter { $0 != other || $0 == selection.wrappedValue }, id: \.self) { Text($0) }
        }
    }

    private var dropZone: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.badge.plus").font(.title)
            Text("Drop your client_secret_….json here")
            HStack(spacing: 16) {
                Button("Choose File…", action: chooseFile)
                Link("How to get this file (5 minutes)", destination: guide)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
            .foregroundStyle(dropTargeted ? Color.accentColor : .secondary.opacity(0.5)))
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { Task { @MainActor in gmail.loadClient(from: url) } }
            }
            return true
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose the client file you downloaded from Google Cloud"
        if panel.runModal() == .OK, let url = panel.url { gmail.loadClient(from: url) }
    }
}
