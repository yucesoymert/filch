import AppKit
import CryptoKit
import FilchCore
import Foundation
import Network
import Security

// Gmail, read-only, through the user's own Desktop OAuth client (docs/gmail-setup.md). Filch ships no client.
// Flow: system browser → Google consent → redirect to 127.0.0.1:<random port> → code + PKCE → tokens.

struct GmailError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// The `installed` block of the JSON Google lets you download for a Desktop app client.
struct OAuthClient {
    let id: String, secret: String

    init(json: Data) throws {
        let root = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any]
        guard let root else { throw GmailError("That file isn't a Google OAuth client file.") }
        guard let installed = root["installed"] as? [String: Any] else {
            throw GmailError(root["web"] != nil
                ? "This is a Web application client. Create a Desktop app client instead."
                : "That file isn't a Google OAuth client file.")
        }
        guard let id = installed["client_id"] as? String, id.hasSuffix(".apps.googleusercontent.com"),
              let secret = installed["client_secret"] as? String, !secret.isEmpty
        else { throw GmailError("The client file is missing its client ID or secret.") }
        (self.id, self.secret) = (id, secret)
    }
}

enum Keychain {
    private static let service = "com.yucesoymert.filch"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func get(_ account: String) -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    @discardableResult static func set(_ data: Data, _ account: String) -> Bool {
        delete(account)
        var q = query(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String) { SecItemDelete(query(account) as CFDictionary) }
}

@MainActor
final class GmailConnection: ObservableObject {
    @Published private(set) var hasClient = Keychain.get("client") != nil
    @Published private(set) var email: String?
    @Published private(set) var busy = false
    @Published var status: String?
    @Published private(set) var latest: String? // spike: the newest receipt-like message, "Sender — Subject"

    private var access: (token: String, expires: Date)?
    private var refreshing: Task<String, Error>?
    /// Ephemeral: the shared session would leave whole mails in the on-disk cache.
    private let session = URLSession(configuration: .ephemeral)
    private static let scope = "https://www.googleapis.com/auth/gmail.readonly"
    private static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!

    init() {
        if Keychain.get("refreshToken") != nil { email = UserDefaults.standard.string(forKey: "gmail.email") }
    }

    func loadClient(from url: URL) {
        do {
            let size = (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size < 64_000 else { throw GmailError("That file is too large to be a client file.") }
            let data = try Data(contentsOf: url)
            _ = try OAuthClient(json: data)
            guard Keychain.set(data, "client") else { throw GmailError("Couldn't save the client to the Keychain.") }
            hasClient = true
            status = nil
        } catch {
            status = error.localizedDescription
        }
    }

    func connect() async {
        guard let data = Keychain.get("client"), let client = try? OAuthClient(json: data) else { return }
        busy = true
        defer { busy = false }
        do {
            let server = try LoopbackServer()
            let redirect = "http://127.0.0.1:\(try await server.start())"
            let verifier = Self.random(32)
            let state = Self.random(16)
            var auth = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
            auth.queryItems = [
                .init(name: "client_id", value: client.id), .init(name: "redirect_uri", value: redirect),
                .init(name: "response_type", value: "code"), .init(name: "scope", value: Self.scope),
                .init(name: "code_challenge", value: Data(SHA256.hash(data: Data(verifier.utf8))).base64URL),
                .init(name: "code_challenge_method", value: "S256"), .init(name: "state", value: state),
                .init(name: "access_type", value: "offline"), .init(name: "prompt", value: "consent"),
            ]
            NSWorkspace.shared.open(auth.url!)
            let reply = try await server.callback()
            NSApp.activate(ignoringOtherApps: true)
            guard reply["state"] == state else { throw GmailError("The sign-in reply didn't match. Try again.") }
            if let error = reply["error"] {
                throw GmailError(error == "access_denied" ? "Access wasn't granted." : "Google said: \(error)")
            }
            let json = try await post(Self.tokenURL, [
                "code": reply["code"] ?? "", "client_id": client.id, "client_secret": client.secret,
                "redirect_uri": redirect, "grant_type": "authorization_code", "code_verifier": verifier,
            ])
            guard let refresh = json["refresh_token"] as? String else { throw GmailError("Google sent no refresh token.") }
            Keychain.set(Data(refresh.utf8), "refreshToken")
            keep(json)
            let address = try await api("profile")["emailAddress"] as? String
            email = address ?? "Gmail"
            UserDefaults.standard.set(email, forKey: "gmail.email")
            status = nil
        } catch {
            status = error.localizedDescription
        }
    }

    /// Revokes Google's grant and forgets the client and token. Imported entries are kept.
    func disconnect() async {
        var revoked = true
        if let refresh = Keychain.get("refreshToken").flatMap({ String(data: $0, encoding: .utf8) }) {
            do { _ = try await post(URL(string: "https://oauth2.googleapis.com/revoke")!, ["token": refresh]) } catch {
                revoked = (error as? GmailError)?.errorDescription == "invalid_token" // Google had already ended it
            }
        }
        forgetGrant()
        Keychain.delete("client")
        hasClient = false
        latest = nil
        status = revoked ? nil : "Disconnected on this Mac, but Google couldn't be reached to cancel Filch's access. Remove it at myaccount.google.com/permissions."
    }

    /// Spike check: proves the token works by reading the newest receipt-like message's headers.
    func fetchLatestReceipt() async {
        busy = true
        defer { busy = false }
        do {
            let q = "newer_than:60d -in:spam -in:trash -in:sent (category:purchases OR subject:(receipt OR invoice OR fatura OR makbuz OR dekont OR order))"
            let list = try await api("messages?maxResults=1&q=\(q.addingPercentEncoding(withAllowedCharacters: .urlQueryValue)!)")
            guard let id = (list["messages"] as? [[String: Any]])?.first?["id"] as? String else {
                latest = "No receipt-like mail in the last 60 days."
                return
            }
            let message = try await api("messages/\(id)?format=metadata&metadataHeaders=From&metadataHeaders=Subject")
            let headers = ((message["payload"] as? [String: Any])?["headers"] as? [[String: String]]) ?? []
            func header(_ name: String) -> String { headers.first { $0["name"] == name }?["value"] ?? "?" }
            latest = "\(header("From")) — \(header("Subject"))"
            status = nil
        } catch {
            status = error.localizedDescription
        }
    }

    /// IDs of every message matching `query`, across all result pages.
    func messageIDs(matching query: String) async throws -> [String] {
        var ids: [String] = [], pageToken: String?
        repeat {
            var path = "messages?maxResults=100&q=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryValue)!)"
            if let pageToken { path += "&pageToken=\(pageToken.addingPercentEncoding(withAllowedCharacters: .urlQueryValue)!)" }
            let page = try await api(path)
            ids += (page["messages"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
            pageToken = page["nextPageToken"] as? String
        } while pageToken != nil
        return ids
    }

    func message(_ id: String) async throws -> MailMessage {
        guard let message = MailMessage(gmail: try await api("messages/\(id)?format=full")) else {
            throw GmailError("Couldn't read a message from Gmail.")
        }
        return message
    }

    // MARK: - Tokens and requests

    private func token() async throws -> String {
        if let access, access.expires > Date() { return access.token }
        if let refreshing { return try await refreshing.value } // one refresh at a time
        let task = Task { try await refreshAccessToken() }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    private func refreshAccessToken() async throws -> String {
        guard let refresh = Keychain.get("refreshToken").flatMap({ String(data: $0, encoding: .utf8) }),
              let data = Keychain.get("client"), let client = try? OAuthClient(json: data)
        else { throw GmailError("Gmail isn't connected.") }
        do {
            let json = try await post(Self.tokenURL, ["refresh_token": refresh, "client_id": client.id,
                                                      "client_secret": client.secret, "grant_type": "refresh_token"])
            return keep(json)
        } catch let error as GmailError where error.errorDescription == "invalid_grant" {
            forgetGrant() // revoked or expired: keep the client and all data, ask to reconnect
            throw GmailError("Gmail access ended. Connect again in Settings.")
        }
    }

    @discardableResult private func keep(_ json: [String: Any]) -> String {
        let token = json["access_token"] as? String ?? ""
        let seconds = json["expires_in"] as? Double ?? 3600
        access = (token, Date().addingTimeInterval(seconds - 60))
        return token
    }

    private func forgetGrant() {
        Keychain.delete("refreshToken")
        UserDefaults.standard.removeObject(forKey: "gmail.email")
        access = nil
        email = nil
    }

    private func api(_ path: String, retry: Bool = true) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://gmail.googleapis.com/gmail/v1/users/me/\(path)")!)
        request.setValue("Bearer \(try await token())", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401, retry {
            access = nil
            return try await api(path, retry: false)
        }
        guard code == 200, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GmailError("Gmail request failed (HTTP \(code)).")
        }
        return json
    }

    private func post(_ url: URL, _ form: [String: String]) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryValue)!)" }
            .joined(separator: "&").utf8)
        let (data, response) = try await session.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw GmailError(json["error"] as? String ?? "Google sign-in failed.")
        }
        return json
    }

    private static func random(_ bytes: Int) -> String {
        var buffer = [UInt8](repeating: 0, count: bytes)
        precondition(SecRandomCopyBytes(kSecRandomDefault, bytes, &buffer) == errSecSuccess)
        return Data(buffer).base64URL
    }
}

/// Listens once on 127.0.0.1 (loopback only, random port) for Google's redirect and returns its query.
/// Stops on the first request carrying `code` or `error`, or after the timeout.
final class LoopbackServer: @unchecked Sendable { // all mutable state is touched on `queue` only
    private let listener: NWListener
    private let queue = DispatchQueue(label: "filch.oauth-loopback")
    private var waiter: CheckedContinuation<[String: String], Error>?
    private var early: Result<[String: String], Error>?
    private var done = false, started = false

    init() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: params)
    }

    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { cont in
            listener.stateUpdateHandler = { [self] state in
                guard !started else { return }
                switch state {
                case .ready: started = true; cont.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error): started = true; cont.resume(throwing: error)
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in self?.handle(connection) }
            listener.start(queue: queue)
        }
    }

    func callback(timeout: TimeInterval = 300) async throws -> [String: String] {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                if let early = self.early { return cont.resume(with: early) }
                self.waiter = cont
                self.queue.asyncAfter(deadline: .now() + timeout) {
                    self.finish(.failure(GmailError("Sign-in timed out. Try again.")))
                }
            }
        }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            // Request line: "GET /?state=…&code=…&scope=… HTTP/1.1"
            let line = data.flatMap { String(data: $0, encoding: .utf8) }?.split(separator: "\r\n").first ?? ""
            let target = line.split(separator: " ").dropFirst().first.map(String.init) ?? ""
            let items = URLComponents(string: target)?.queryItems ?? []
            let query = Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
            let isReply = query["code"] != nil || query["error"] != nil
            let body = isReply ? "Filch received Google's reply. You can close this tab." : "Not found"
            let response = "HTTP/1.1 \(isReply ? "200 OK" : "404 Not Found")\r\nContent-Type: text/plain; charset=utf-8\r\n"
                + "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
            if isReply { self?.finish(.success(query)) } // favicon and other requests are ignored
        }
    }

    private func finish(_ result: Result<[String: String], Error>) {
        guard !done else { return }
        done = true
        listener.cancel()
        if let waiter { self.waiter = nil; waiter.resume(with: result) } else { early = result }
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

extension CharacterSet {
    /// RFC 3986 unreserved characters: safe inside a form or query value.
    static let urlQueryValue = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}
