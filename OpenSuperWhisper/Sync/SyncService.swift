import Foundation

/// The Mouse+Rhino Sync API on meetmouse.com (MeetMouse repo,
/// web-share/src/accounts.js, billing.js, sync.js). Ported from MeetMouse's
/// Engine/SyncService.swift with app "rhino". This is Rhino's only network
/// code besides model downloads and Sparkle, and it runs only after the user
/// turns Sync on (decisions.md 2026-12-11). Only sealed bytes and the sealed
/// key envelope are sent; the account key and dictation text never leave
/// this Mac in the clear, and audio is never sent at all.
struct SyncService: Sendable {
    static let app = "rhino"

    let baseURL: URL
    let session: URLSession

    init(baseURL: URL? = nil, session: URLSession = .shared) {
        // Overridable for a local `wrangler dev` Worker.
        self.baseURL = baseURL
            ?? ProcessInfo.processInfo.environment["RHINO_SYNC_API_BASE_URL"].flatMap(URL.init(string:))
            ?? URL(string: "https://meetmouse.com")!
        self.session = session
    }

    enum Failure: Error, Equatable {
        case signedOut
        case needsSubscription
        case notFound
        case conflict
        case server(status: Int, message: String?)
    }

    struct Me: Decodable, Sendable {
        let email: String
        let entitled: Bool
        let plan: String?
        let status: String?
        /// False once the account has had a subscription: Checkout then
        /// charges right away, so the app mustn't offer a trial.
        let trialAvailable: Bool?

        enum CodingKeys: String, CodingKey {
            case email, entitled, plan, status
            case trialAvailable = "trial_available"
        }
    }

    struct Change: Decodable, Sendable {
        let id: String
        let version: Int
        let size: Int
        let deleted: Bool
        let seq: Int
    }

    struct ChangesPage: Decodable, Sendable {
        let items: [Change]
        let cursor: Int
        let more: Bool
        let writable: Bool
    }

    struct PutResult: Decodable, Sendable {
        let version: Int
        let seq: Int
    }

    // MARK: Sign-in and billing

    /// Emails a 6-digit code. Code-only: no returnUrl or challenge, so the
    /// email's link (which opens MeetMouse) isn't needed; the user types the code.
    func startSignIn(email: String) async throws {
        let body: [String: Any] = ["email": email, "app": Self.app]
        _ = try await json("api/auth/start", method: "POST", body: body, token: nil, expecting: [200, 202])
    }

    /// The 6-digit code from the email → a session token.
    func verify(email: String, code: String, deviceName: String) async throws -> String {
        struct Reply: Decodable { let session: String }
        let body: [String: Any] = ["email": email, "code": code,
                                   "device": ["app": Self.app, "name": deviceName]]
        let data = try await json("api/auth/verify", method: "POST", body: body, token: nil, expecting: [200])
        return try JSONDecoder().decode(Reply.self, from: data).session
    }

    func me(token: String) async throws -> Me {
        try JSONDecoder().decode(Me.self, from: await json("api/me", token: token, expecting: [200]))
    }

    /// Stripe Checkout (or the Billing Portal when the account already has
    /// a subscription), opened in the browser.
    func checkoutURL(token: String, plan: String = "monthly") async throws -> URL {
        // A 409 carries the billing page's url when there's already a
        // subscription, or just an error message when there's nothing to open.
        struct Reply: Decodable { let url: String?; let error: String? }
        let data = try await json("api/billing/checkout", method: "POST", body: ["plan": plan],
                                  token: token, expecting: [200, 409])
        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        guard let link = reply?.url, let url = URL(string: link) else {
            throw Failure.server(status: 409, message: reply?.error ?? "No checkout link.")
        }
        return url
    }

    func logout(token: String) async {
        _ = try? await json("api/auth/logout", method: "POST", body: [:], token: token, expecting: [200, 204])
    }

    // MARK: Account key envelope

    func keyEnvelope(token: String) async throws -> SyncKeyEnvelope? {
        struct Reply: Decodable { let envelope: SyncKeyEnvelope }
        do {
            let data = try await json("api/sync/key", token: token, expecting: [200])
            return try JSONDecoder().decode(Reply.self, from: data).envelope
        } catch Failure.notFound {
            return nil
        }
    }

    /// Create-only: `.conflict` when another Mac set Sync up first.
    func putKeyEnvelope(_ envelope: SyncKeyEnvelope, token: String) async throws {
        let body: [String: Any] = ["envelope": ["v": envelope.v, "salt": envelope.salt,
                                                "nonce": envelope.nonce, "ciphertext": envelope.ciphertext]]
        _ = try await json("api/sync/key", method: "PUT", body: body, token: token, expecting: [201])
    }

    /// Start over: deletes the envelope and every synced item.
    func deleteEverything(token: String) async throws {
        _ = try await json("api/sync/key", method: "DELETE", token: token, expecting: [204])
    }

    // MARK: Items

    func putItem(_ blob: Data, app: String = SyncService.app, itemID: String, token: String) async throws -> PutResult {
        var request = request("api/sync/items/\(app)/\(itemID)", method: "PUT", token: token)
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = blob
        request.timeoutInterval = 60
        return try JSONDecoder().decode(PutResult.self, from: await send(request, expecting: [200, 201]))
    }

    func getItem(app: String = SyncService.app, itemID: String, token: String) async throws -> Data? {
        var request = request("api/sync/items/\(app)/\(itemID)", method: "GET", token: token)
        request.timeoutInterval = 60
        do {
            return try await send(request, expecting: [200])
        } catch Failure.notFound {
            return nil
        }
    }

    func deleteItem(app: String = SyncService.app, itemID: String, token: String) async throws {
        _ = try await send(request("api/sync/items/\(app)/\(itemID)", method: "DELETE", token: token),
                           expecting: [204])
    }

    func changes(app: String = SyncService.app, since: Int, token: String) async throws -> ChangesPage {
        let data = try await json("api/sync/changes?app=\(app)&since=\(since)", token: token, expecting: [200])
        return try JSONDecoder().decode(ChangesPage.self, from: data)
    }

    // MARK: Plumbing

    private func request(_ path: String, method: String, token: String?) -> URLRequest {
        var request = URLRequest(url: URL(string: path, relativeTo: baseURL)!)
        request.httpMethod = method
        request.timeoutInterval = 15
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private func json(_ path: String, method: String = "GET", body: [String: Any]? = nil,
                      token: String?, expecting: Set<Int>) async throws -> Data {
        var request = request(path, method: method, token: token)
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return try await send(request, expecting: expecting)
    }

    private func send(_ request: URLRequest, expecting: Set<Int>) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if expecting.contains(status) { return data }
        switch status {
        case 401: throw Failure.signedOut
        case 402: throw Failure.needsSubscription
        case 404: throw Failure.notFound
        case 409: throw Failure.conflict
        default:
            struct ErrorBody: Decodable { let error: String }
            throw Failure.server(status: status,
                                 message: (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error)
        }
    }
}
