import FilchCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var gmail: GmailConnection
    @EnvironmentObject private var sync: Sync
    @State private var dropTargeted = false
    @AppStorage(Display.large) private var large = "TRY"
    @AppStorage(Display.small) private var small = "USD"
    private let guide = URL(string: "https://github.com/yucesoymert/filch/blob/main/docs/gmail-setup.md")!

    var body: some View {
        Form {
            Section {
                Picker("Large amount", selection: $large) { ForEach(Display.currencies, id: \.self) { Text($0) } }
                Picker("Small amount", selection: $small) { ForEach(Display.currencies, id: \.self) { Text($0) } }
            } header: {
                Text("Panel Total")
            } footer: {
                Text("Converted at the latest TCMB selling rate. Click the total in the panel to swap them.")
                    .foregroundStyle(.secondary)
            }
            Section {
                if let email = gmail.email {
                    LabeledContent("Connected", value: email)
                    HStack {
                        Button("Check Latest Receipt") { Task { await gmail.fetchLatestReceipt() } }
                        Spacer()
                        Button("Disconnect", role: .destructive) { Task { await gmail.disconnect() } }
                    }
                    if let latest = gmail.latest { Text(latest).font(.callout).textSelection(.enabled) }
                } else if gmail.hasClient {
                    Text("Client file saved. Connect to open Google's consent screen in your browser.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Connect Gmail…") {
                            Task {
                                await gmail.connect()
                                await sync.importMonth(LocalDay(Date())) // first import: this month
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
                Text("Read-only. Filch uses your own Google client, so your mail goes only between Google and this Mac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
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

// ponytail: placeholder until phase 4 builds the details window from the Vivid mock.
struct DetailsView: View {
    var body: some View {
        Text("The details window (donut, transactions, archive) arrives in a later build.")
            .foregroundStyle(.secondary)
            .frame(minWidth: 720, minHeight: 480)
    }
}
