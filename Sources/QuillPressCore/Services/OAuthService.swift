import AppKit
import CryptoKit
import Foundation
import Network

struct OAuthTokenResult: Sendable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: Int?
}

/// Handles macOS native custom URL callbacks (quillpress://wp-callback) for WordPress Application Passwords
public final class NativeURLCallbackBroker {
    public static let shared = NativeURLCallbackBroker()
    static var scheme: String { Bundle.main.bundleIdentifier?.hasSuffix("QuillPressPro") == true ? "quillpress-pro" : "quillpress-core" }
    private let lock = NSLock()
    private var wpWaiterId: UUID?
    private var wpContinuation: CheckedContinuation<(username: String, appPassword: String), Error>?

    @discardableResult
    func registerWordPressWaiter(token: UUID, _ cont: CheckedContinuation<(username: String, appPassword: String), Error>) -> UUID {
        lock.lock()
        let previous = wpContinuation
        wpWaiterId = token
        wpContinuation = cont
        lock.unlock()
        previous?.resume(throwing: NSError(domain: "QuillPress.WP", code: -999, userInfo: [NSLocalizedDescriptionKey: "Replaced by a newer browser sign-in attempt."]))
        return token
    }

    func cancelWordPressWaiter(token: UUID, message: String) {
        lock.lock()
        guard wpWaiterId == token else {
            lock.unlock()
            return
        }
        let cont = wpContinuation
        wpContinuation = nil
        wpWaiterId = nil
        lock.unlock()
        cont?.resume(throwing: NSError(domain: "QuillPress.WP", code: 408, userInfo: [NSLocalizedDescriptionKey: message]))
    }

    public func handleIncomingURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == Self.scheme, url.host == "wp-callback" else { return false }
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        let items = comps.queryItems ?? []
        let userLogin = items.first(where: { $0.name == "user_login" })?.value ?? ""
        let password = items.first(where: { $0.name == "password" })?.value ?? ""
        guard let value = items.first(where: { $0.name == "state" })?.value, let nonce = UUID(uuidString: value) else { return false }
        lock.lock()
        guard wpWaiterId == nonce else { lock.unlock(); return false }
        let cont = wpContinuation
        wpContinuation = nil
        wpWaiterId = nil
        lock.unlock()

        if !userLogin.isEmpty && !password.isEmpty {
            cont?.resume(returning: (userLogin, password))
        } else {
            cont?.resume(throwing: NSError(domain: "QuillPress.WP", code: 401, userInfo: [NSLocalizedDescriptionKey: "WordPress browser authorization was cancelled or did not return credentials."]))
        }
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }
}

/// Loopback OAuth 2.0 + PKCE for AI providers + native quillpress://wp-callback for WordPress 5.6+
enum OAuthService {
    /// Strict RFC 3986 / application/x-www-form-urlencoded component encoding (encodes +, &, =, /, spaces)
    private static let formAllowedChars: CharacterSet = {
        var cs = CharacterSet.alphanumerics
        cs.insert(charactersIn: "-._~")
        return cs
    }()

    static func formURLEncode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: formAllowedChars) ?? value
    }

    /// Universal WordPress 5.6+ browser sign-in (works on EVERY HTTPS WordPress blog without any plugin)
    static func authorizeWordPressInBrowser(baseURL: String) async throws -> (username: String, appPassword: String) {
        let hostName = Host.current().localizedName ?? "Mac"
        let appName = "QuillPress (\(hostName))"
        let appUUID = "7c4e9b2a-3f81-4d90-a52e-91b7c3e4f201"
        let nonce = UUID()
        let callbackSchemeURL = "\(NativeURLCallbackBroker.scheme)://wp-callback?state=\(nonce.uuidString)"

        var clean = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix("/") { clean.removeLast() }

        var comps = URLComponents(string: "\(clean)/wp-admin/authorize-application.php")
        comps?.queryItems = [
            URLQueryItem(name: "app_name", value: appName),
            URLQueryItem(name: "app_id", value: appUUID),
            URLQueryItem(name: "success_url", value: callbackSchemeURL)
        ]
        guard let authURL = comps?.url else {
            throw NSError(domain: "QuillPress.WP", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid WordPress URL."])
        }

        return try await withCheckedThrowingContinuation { continuation in
            let token = NativeURLCallbackBroker.shared.registerWordPressWaiter(token: nonce, continuation)
            DispatchQueue.main.async {
                NSWorkspace.shared.open(authURL)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 240) {
                NativeURLCallbackBroker.shared.cancelWordPressWaiter(
                    token: token,
                    message: "WordPress browser sign-in timed out after 4 minutes. Please try again."
                )
            }
        }
    }

    static func startPKCEFlow(provider: AIProvider, settings: OAuthProviderSettings) async throws -> OAuthTokenResult {
        guard provider != .ollama else {
            throw NSError(domain: "QuillPress.OAuth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Ollama runs locally and does not use OAuth."])
        }

        let verifier = generateCodeVerifier()
        let challenge = sha256Base64URL(verifier)
        let stateToken = UUID().uuidString.replacingOccurrences(of: "-", with: "")

        let server = LoopbackCallbackServer()
        let port = try await server.start()
        defer { server.stop() }
        let redirectURI = "http://127.0.0.1:\(port)/callback"

        var comps = URLComponents(string: settings.authorizeURL)
        if provider == .openrouter {
            comps?.queryItems = [
                URLQueryItem(name: "callback_url", value: redirectURI),
                URLQueryItem(name: "code_challenge", value: challenge),
                URLQueryItem(name: "code_challenge_method", value: "S256")
            ]
        } else {
            guard !settings.clientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw NSError(
                    domain: "QuillPress.OAuth",
                    code: 400,
                    userInfo: [NSLocalizedDescriptionKey: "Enter an OAuth Client ID for \(provider.rawValue) in Preferences → AI, or use OpenRouter for zero-config 1-click OAuth."]
                )
            }
            var items = [
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "client_id", value: settings.clientId.trimmingCharacters(in: .whitespacesAndNewlines)),
                URLQueryItem(name: "redirect_uri", value: redirectURI),
                URLQueryItem(name: "code_challenge", value: challenge),
                URLQueryItem(name: "code_challenge_method", value: "S256"),
                URLQueryItem(name: "state", value: stateToken)
            ]
            if !settings.scopes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                items.append(URLQueryItem(name: "scope", value: settings.scopes))
            }
            if provider == .gemini {
                items.append(URLQueryItem(name: "access_type", value: "offline"))
                items.append(URLQueryItem(name: "prompt", value: "consent"))
            }
            comps?.queryItems = items
        }

        guard let authURL = comps?.url else {
            throw NSError(domain: "QuillPress.OAuth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid OAuth Authorize URL."])
        }

        _ = await MainActor.run { NSWorkspace.shared.open(authURL) }
        let queryParams = try await server.waitForCallback(timeoutSeconds: 180)

        if let err = queryParams["error"] {
            throw NSError(domain: "QuillPress.OAuth", code: 401, userInfo: [NSLocalizedDescriptionKey: "OAuth denied: \(queryParams["error_description"] ?? err)"])
        }
        guard let code = queryParams["code"], !code.isEmpty else {
            throw NSError(domain: "QuillPress.OAuth", code: 400, userInfo: [NSLocalizedDescriptionKey: "No authorization code received."])
        }
        if provider != .openrouter {
            guard let returnedState = queryParams["state"], returnedState == stateToken else {
                throw NSError(domain: "QuillPress.OAuth", code: 403, userInfo: [NSLocalizedDescriptionKey: "OAuth state mismatch or missing state parameter."])
            }
        }

        if provider == .openrouter {
            return try await exchangeOpenRouterCode(code: code, verifier: verifier, tokenURL: settings.tokenURL)
        } else {
            return try await exchangeStandardOAuthCode(code: code, verifier: verifier, redirectURI: redirectURI, settings: settings)
        }
    }

    /// Exchanges a stored OAuth 2.0 refresh_token for a fresh access_token (keeps Google Gemini / OpenAI / Claude sessions alive past 1 hour)
    static func refreshAccessToken(provider: AIProvider, refreshToken: String, settings: OAuthProviderSettings) async throws -> OAuthTokenResult {
        let trimmedRefresh = refreshToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard provider != .ollama, provider != .openrouter, !trimmedRefresh.isEmpty else {
            throw NSError(domain: "QuillPress.OAuth", code: 401, userInfo: [NSLocalizedDescriptionKey: "No refresh token available for \(provider.rawValue)."])
        }
        guard let url = URL(string: settings.tokenURL) else {
            throw NSError(domain: "QuillPress.OAuth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid OAuth Token URL."])
        }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        var params: [(String, String)] = [
            ("grant_type", "refresh_token"),
            ("refresh_token", trimmedRefresh),
            ("client_id", settings.clientId.trimmingCharacters(in: .whitespacesAndNewlines))
        ]
        let secret = settings.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if !secret.isEmpty {
            params.append(("client_secret", secret))
        }
        let encoded = params.map { "\(formURLEncode($0.0))=\(formURLEncode($0.1))" }.joined(separator: "&")
        req.httpBody = Data(encoded.utf8)

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "QuillPress.OAuth", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Token refresh failed (\(http.statusCode)): \(String(msg.prefix(200)))"])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String, !access.isEmpty else {
            throw NSError(domain: "QuillPress.OAuth", code: 500, userInfo: [NSLocalizedDescriptionKey: "Missing access_token in OAuth refresh response."])
        }
        return OAuthTokenResult(
            accessToken: access,
            refreshToken: (json["refresh_token"] as? String) ?? trimmedRefresh,
            expiresIn: json["expires_in"] as? Int
        )
    }

    private static func exchangeOpenRouterCode(code: String, verifier: String, tokenURL: String) async throws -> OAuthTokenResult {
        guard let url = URL(string: tokenURL) else {
            throw NSError(domain: "QuillPress.OAuth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid OpenRouter token URL."])
        }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "code": code,
            "code_verifier": verifier,
            "code_challenge_method": "S256"
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw NSError(domain: "QuillPress.OAuth", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "OpenRouter OAuth failed (\(http.statusCode))."])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let key = json["key"] as? String, !key.isEmpty else {
            throw NSError(domain: "QuillPress.OAuth", code: 500, userInfo: [NSLocalizedDescriptionKey: "OpenRouter did not return a key."])
        }
        return OAuthTokenResult(accessToken: key, refreshToken: nil, expiresIn: nil)
    }

    private static func exchangeStandardOAuthCode(code: String, verifier: String, redirectURI: String, settings: OAuthProviderSettings) async throws -> OAuthTokenResult {
        guard let url = URL(string: settings.tokenURL) else {
            throw NSError(domain: "QuillPress.OAuth", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid OAuth Token URL."])
        }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        var params: [(String, String)] = [
            ("grant_type", "authorization_code"),
            ("code", code),
            ("redirect_uri", redirectURI),
            ("client_id", settings.clientId.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("code_verifier", verifier)
        ]
        let secret = settings.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if !secret.isEmpty {
            params.append(("client_secret", secret))
        }
        let encoded = params.map { "\(formURLEncode($0.0))=\(formURLEncode($0.1))" }.joined(separator: "&")
        req.httpBody = Data(encoded.utf8)

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "QuillPress.OAuth", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Token exchange failed (\(http.statusCode)): \(String(msg.prefix(200)))"])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String else {
            throw NSError(domain: "QuillPress.OAuth", code: 500, userInfo: [NSLocalizedDescriptionKey: "Missing access_token in OAuth response."])
        }
        return OAuthTokenResult(
            accessToken: access,
            refreshToken: json["refresh_token"] as? String,
            expiresIn: json["expires_in"] as? Int
        )
    }

    private static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func sha256Base64URL(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

final class LoopbackCallbackServer: @unchecked Sendable {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "org.quillpress.oauth.loopback")
    private var continuation: CheckedContinuation<[String: String], Error>?
    private var isCompleted = false

    func start() async throws -> UInt16 {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: params)
        self.listener = listener

        return try await withCheckedThrowingContinuation { cont in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if let port = listener.port?.rawValue {
                        cont.resume(returning: port)
                    } else {
                        cont.resume(throwing: NSError(domain: "QuillPress.OAuth", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not bind loopback port."]))
                    }
                    listener.stateUpdateHandler = nil
                case .failed(let err):
                    cont.resume(throwing: err)
                    listener.stateUpdateHandler = nil
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener.start(queue: queue)
        }
    }

    func waitForCallback(timeoutSeconds: Double) async throws -> [String: String] {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                self.continuation = cont
                self.queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                    if !self.isCompleted {
                        self.isCompleted = true
                        self.continuation?.resume(throwing: NSError(domain: "QuillPress.OAuth", code: 408, userInfo: [NSLocalizedDescriptionKey: "OAuth sign-in timed out."]))
                        self.continuation = nil
                    }
                }
            }
        }
    }

    func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
        }
    }

    private func handleConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self, let data, let reqStr = String(data: data, encoding: .utf8) else {
                conn.cancel()
                return
            }
            let firstLine = reqStr.components(separatedBy: "\r\n").first ?? ""
            let parts = firstLine.split(separator: " ")
            let path = parts.count >= 2 ? String(parts[1]) : "/"

            // Ignore browser auxiliary requests like /favicon.ico so they never prematurely resolve OAuth
            guard let comps = URLComponents(string: "http://127.0.0.1\(path)"),
                  comps.path == "/callback" else {
                let notFound = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                conn.send(content: Data(notFound.utf8), completion: .contentProcessed { _ in conn.cancel() })
                return
            }

            var parsed: [String: String] = [:]
            if let items = comps.queryItems {
                for item in items { parsed[item.name] = item.value ?? "" }
            }

            let html = """
            <!doctype html><html><head><meta charset="utf-8"><title>QuillPress Connected</title></head>
            <body style="font-family:-apple-system,Georgia,serif;background:#FAF8F4;color:#1D1B18;text-align:center;padding:80px 24px;">
            <div style="max-width:420px;margin:0 auto;background:#fff;border:1px solid #E5DEC9;border-radius:16px;padding:36px;">
              <h2 style="margin:0 0 10px;color:#C43B2B;">Connected to QuillPress</h2>
              <p style="font-family:-apple-system,sans-serif;color:#5C564D;margin:0;">You can close this tab and return to QuillPress.</p>
            </div></body></html>
            """
            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n\(html)"
            conn.send(content: Data(response.utf8), completion: .contentProcessed { _ in conn.cancel() })

            if !self.isCompleted {
                self.isCompleted = true
                self.continuation?.resume(returning: parsed)
                self.continuation = nil
                DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
            }
        }
    }
}
