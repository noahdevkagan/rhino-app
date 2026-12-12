import CryptoKit
import Foundation

// Mouse+Rhino Sync, the parts with no UI, network or Keychain: sealing,
// the recovery key, the dictation payload, the upload ledger/retry queue and
// restore. Pure so tests/sync can compile it on its own.
//
// The crypto below is copied verbatim from MeetMouse's Models/SyncCore.swift
// (one account key, one format, one web app for both apps). The labels say
// "meetmouse" on purpose: changing them would make Rhino items unreadable by
// the web app and MeetMouse. tests/sync pins the same vectors as MeetMouse's
// tests/sync and the Worker's web-share/test/sync.test.mjs.
//
// Format:
//   items key  = HMAC-SHA256(accountKey, "meetmouse-sync-items-v1")
//   item id    = base64url(HMAC-SHA256(accountKey, "meetmouse-sync-id-v1:<app>:<file>")[0..<16])
//   blob       = 0x01 ‖ nonce(12) ‖ AES-GCM ciphertext ‖ tag(16),
//                AAD "meetmouse-sync-v1:<app>:<item id>"
//   wrap key   = HKDF-SHA256(recoveryKey, salt(16), "meetmouse-sync-recovery-v1")
//   envelope   = {v:1, salt, nonce, ciphertext}: the account key sealed with
//                the wrap key, AAD "meetmouse-sync-envelope-v1"
//   pairing    = nonce(12) ‖ AES-GCM(items key) ‖ tag(16) under
//                HKDF-SHA256(one-time secret(32), no salt, "meetmouse-sync-pairing-v1"),
//                AAD "meetmouse-sync-pairing-v1"; link = <web app>/#pair=<id>.<secret>

enum SyncError: Error, Equatable {
    case badBlob
    case badEnvelope
    case wrongRecoveryKey
    case tooLarge
}

enum SyncCrypto {
    static let blobVersion: UInt8 = 1
    static let maxBlobBytes = 8 * 1024 * 1024

    static func randomBytes(count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    static func hmac(_ key: Data, _ label: String) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(label.utf8), using: SymmetricKey(data: key)))
    }

    static func itemsKey(accountKey: Data) -> Data {
        hmac(accountKey, "meetmouse-sync-items-v1")
    }

    /// Stable per account, app and file name, and says nothing about either.
    static func itemID(accountKey: Data, app: String, fileName: String) -> String {
        base64URL(hmac(accountKey, "meetmouse-sync-id-v1:\(app):\(fileName)").prefix(16))
    }

    static func seal(_ plaintext: Data, accountKey: Data, app: String, itemID: String,
                     nonce: AES.GCM.Nonce = AES.GCM.Nonce()) throws -> Data {
        let box = try AES.GCM.seal(plaintext, using: SymmetricKey(data: itemsKey(accountKey: accountKey)),
                                   nonce: nonce, authenticating: Data("meetmouse-sync-v1:\(app):\(itemID)".utf8))
        let blob = Data([blobVersion]) + Data(nonce) + box.ciphertext + box.tag
        guard blob.count <= maxBlobBytes else { throw SyncError.tooLarge }
        return blob
    }

    static func open(_ blob: Data, accountKey: Data, app: String, itemID: String) throws -> Data {
        let bytes = Data(blob)
        guard bytes.count >= 1 + 12 + 16, bytes.first == blobVersion else { throw SyncError.badBlob }
        do {
            let box = try AES.GCM.SealedBox(combined: bytes.dropFirst())
            return try AES.GCM.open(box, using: SymmetricKey(data: itemsKey(accountKey: accountKey)),
                                    authenticating: Data("meetmouse-sync-v1:\(app):\(itemID)".utf8))
        } catch {
            throw SyncError.badBlob
        }
    }

    static func wrapKey(recoveryKey: Data, salt: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: recoveryKey), salt: salt,
                               info: Data("meetmouse-sync-recovery-v1".utf8), outputByteCount: 32)
    }

    static func makeEnvelope(accountKey: Data, recoveryKey: Data,
                             salt: Data = randomBytes(count: 16),
                             nonce: AES.GCM.Nonce = AES.GCM.Nonce()) throws -> SyncKeyEnvelope {
        let box = try AES.GCM.seal(accountKey, using: wrapKey(recoveryKey: recoveryKey, salt: salt),
                                   nonce: nonce, authenticating: Data("meetmouse-sync-envelope-v1".utf8))
        return SyncKeyEnvelope(v: 1, salt: base64URL(salt), nonce: base64URL(Data(nonce)),
                               ciphertext: base64URL(box.ciphertext + box.tag))
    }

    static func openEnvelope(_ envelope: SyncKeyEnvelope, recoveryKey: Data) throws -> Data {
        guard envelope.v == 1, let salt = dataFromBase64URL(envelope.salt),
              let nonce = dataFromBase64URL(envelope.nonce),
              let sealed = dataFromBase64URL(envelope.ciphertext) else { throw SyncError.badEnvelope }
        do {
            let box = try AES.GCM.SealedBox(combined: nonce + sealed)
            let key = try AES.GCM.open(box, using: wrapKey(recoveryKey: recoveryKey, salt: salt),
                                       authenticating: Data("meetmouse-sync-envelope-v1".utf8))
            guard key.count == 32 else { throw SyncError.badEnvelope }
            return key
        } catch let error as SyncError {
            throw error
        } catch {
            throw SyncError.wrongRecoveryKey
        }
    }

    // One-time pairing: opens the web app already unlocked. The items key
    // (not the account key: the browser can read items but not derive item
    // IDs or open the envelope) is sealed under a fresh random secret and
    // parked on the server for one fetch within 10 minutes; the link's
    // fragment (never sent to the server) carries only the pairing id and
    // the secret. Once used or expired, a copy of the link in browser
    // history opens nothing.

    static let pairingLabel = "meetmouse-sync-pairing-v1"

    static func pairingKey(secret: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: Data(),
                               info: Data(pairingLabel.utf8), outputByteCount: 32)
    }

    /// base64url(nonce ‖ ciphertext ‖ tag), 80 characters.
    static func sealPairing(accountKey: Data, secret: Data,
                            nonce: AES.GCM.Nonce = AES.GCM.Nonce()) throws -> String {
        let box = try AES.GCM.seal(itemsKey(accountKey: accountKey), using: pairingKey(secret: secret),
                                   nonce: nonce, authenticating: Data(pairingLabel.utf8))
        return base64URL(Data(nonce) + box.ciphertext + box.tag)
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func dataFromBase64URL(_ value: String) -> Data? {
        var text = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        return Data(base64Encoded: text)
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Names the envelope this Mac's account key came from. Kept beside the
    /// key so a key left over from before a Start over (on any Mac) or from
    /// another account is noticed and dropped instead of sealing meetings
    /// nobody else can open.
    static func envelopeFingerprint(_ envelope: SyncKeyEnvelope) -> String {
        sha256Hex(Data("\(envelope.v)|\(envelope.salt)|\(envelope.nonce)|\(envelope.ciphertext)".utf8))
    }
}

struct SyncKeyEnvelope: Codable, Equatable, Sendable {
    let v: Int
    let salt: String
    let nonce: String
    let ciphertext: String
}

/// 20 random bytes shown as 8 groups of 4 Crockford base32 characters
/// (no I, L, O or U), e.g. "7K2M-...". Typing is forgiving: case, spaces,
/// dashes, O for 0 and I/L for 1 are all accepted.
enum RecoveryKey {
    static let byteCount = 20
    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    static func generate() -> Data { SyncCrypto.randomBytes(count: byteCount) }

    static func format(_ key: Data) -> String {
        var bits = 0, value = 0
        var out: [Character] = []
        for byte in key {
            value = (value << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                out.append(alphabet[(value >> (bits - 5)) & 31])
                bits -= 5
            }
        }
        if bits > 0 { out.append(alphabet[(value << (5 - bits)) & 31]) }
        return stride(from: 0, to: out.count, by: 4)
            .map { String(out[$0..<min($0 + 4, out.count)]) }
            .joined(separator: "-")
    }

    static func parse(_ text: String) -> Data? {
        var bits = 0, value = 0
        var bytes: [UInt8] = []
        for raw in text.uppercased() {
            if raw == " " || raw == "-" || raw == "\n" || raw == "\t" { continue }
            let char: Character = raw == "O" ? "0" : (raw == "I" || raw == "L") ? "1" : raw
            guard let index = alphabet.firstIndex(of: char) else { return nil }
            value = ((value << 5) | index) & 0xFFFF
            bits += 5
            if bits >= 8 {
                bytes.append(UInt8((value >> (bits - 8)) & 0xFF))
                bits -= 8
            }
        }
        return bytes.count == byteCount ? Data(bytes) : nil
    }
}


/// What one synced dictation carries: the final text and the metadata the
/// History tab and the web app list need. Never audio, never the window
/// title or URL (those can hold document names and private links).
/// The item's name is the dictation's UUID, so the same dictation always
/// lands on the same item id.
struct RhinoDictationPayload: Codable, Equatable, Sendable {
    var schemaVersion = 1
    var kind = "dictation"
    let id: String
    let text: String
    let startedAt: Date
    var durationSec: Double
    var app: String?
    var wordCount: Int
    var model: String?

    init(id: String, text: String, startedAt: Date, durationSec: Double,
         app: String?, model: String?) {
        self.id = id
        self.text = text
        self.startedAt = startedAt
        self.durationSec = durationSec.isFinite ? max(durationSec, 0) : 0
        self.app = app
        self.wordCount = Self.wordCount(text)
        self.model = model
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    /// Only dictations that finished with text sync; failed, in-progress and
    /// empty takes stay local.
    static func shouldSync(status: String, text: String) -> Bool {
        status == "completed" && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// Changes whenever anything uploaded changes, so an edited dictation
    /// uploads a new version.
    func contentHash() throws -> String { SyncCrypto.sha256Hex(try encoded()) }

    static func decode(_ data: Data) throws -> RhinoDictationPayload {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(RhinoDictationPayload.self, from: data)
    }

    /// Restored rows are keyed by this id, so it must be a real UUID.
    var uuid: UUID? { UUID(uuidString: id) }
}

/// What this Mac has uploaded, what still has to go, and the change cursor.
/// Lives in one JSON file in Application Support. Same shape and rules as
/// MeetMouse's ledger, keyed by dictation UUID instead of file name.
struct SyncLedger: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var itemID: String
        var hash: String
        var version: Int?
    }

    enum Operation: String, Codable, Sendable { case upload, delete }

    struct Job: Codable, Equatable, Sendable {
        var name: String
        var operation: Operation
        var attempts = 0
        var notBefore: Date = .distantPast
    }

    /// Dictation UUID → what the server holds for it.
    var entries: [String: Entry] = [:]
    var queue: [Job] = []
    /// Last change seq seen from the server (for restore).
    var cursor = 0
    /// Remote items this Mac will not fetch again: ones it restored and then
    /// lost to the retention setting, so restore doesn't undo retention.
    var knownRemote: Set<String> = []
    /// completedHistorySignature at the last full scan. Rhino's version of
    /// MeetMouse's mtime/size skip: while it is unchanged the scan reads no
    /// rows at all.
    var historySignature: String?
    /// The dictation whose upload is on the wire right now. Not saved: it
    /// only matters between beginUpload and completeUpload/fail.
    var uploading: String?

    enum CodingKeys: String, CodingKey {
        case entries, queue, cursor, knownRemote, historySignature
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = try c.decodeIfPresent([String: Entry].self, forKey: .entries) ?? [:]
        queue = try c.decodeIfPresent([Job].self, forKey: .queue) ?? []
        cursor = try c.decodeIfPresent(Int.self, forKey: .cursor) ?? 0
        knownRemote = try c.decodeIfPresent(Set<String>.self, forKey: .knownRemote) ?? []
        historySignature = try c.decodeIfPresent(String.self, forKey: .historySignature)
    }

    static let maxAttempts = 12

    func isSynced(_ name: String, hash: String? = nil) -> Bool {
        guard let entry = entries[name] else { return false }
        if let hash, entry.hash != hash { return false }
        return !queue.contains { $0.name == name }
    }

    /// Queue an upload when the content differs from what was sent.
    @discardableResult
    mutating func noteContent(name: String, hash: String) -> Bool {
        if entries[name]?.hash == hash { return false }
        enqueue(name, .upload)
        return true
    }

    /// A job already waiting for the same dictation and operation is kept as
    /// it is, so its backoff survives the next scan queueing it again. A
    /// delete for something never uploaded just cancels its upload, unless
    /// its first upload is on the wire: that one may land, so the delete
    /// stays queued and runs after it.
    mutating func enqueue(_ name: String, _ operation: Operation) {
        if queue.contains(where: { $0.name == name && $0.operation == operation }) { return }
        queue.removeAll { $0.name == name }
        if operation == .delete && entries[name] == nil && uploading != name { return }
        queue.append(Job(name: name, operation: operation))
    }

    /// The user deleted these dictations (one, or Clear all). Queued even
    /// while Sync is off, so they come off the server when it is next on.
    mutating func noteDeleted(_ names: [String]) {
        for name in names { enqueue(name, .delete) }
    }

    /// Applies a full scan: `present` is every syncable dictation on this Mac
    /// with its content hash. Changed ones upload. Ones that went missing
    /// without an explicit delete (the retention setting removed them, or
    /// they stopped being syncable) are forgotten here but stay on the
    /// server: retention is a per-Mac setting, and a small limit on a new Mac
    /// must not wipe the account's history.
    mutating func applyScan(present: [String: String]) {
        for (name, hash) in present { noteContent(name: name, hash: hash) }
        for (name, entry) in entries where present[name] == nil {
            if queue.contains(where: { $0.name == name && $0.operation == .delete }) { continue }
            knownRemote.insert(entry.itemID)
            entries[name] = nil
            queue.removeAll { $0.name == name }
        }
        queue.removeAll { $0.operation == .upload && present[$0.name] == nil }
    }

    /// A dictation fetched from the server and written to this Mac.
    mutating func recordRestored(name: String, itemID: String, hash: String, version: Int?) {
        entries[name] = Entry(itemID: itemID, hash: hash, version: version)
        // Re-check on the next scan: a local copy that differs uploads.
        historySignature = nil
    }

    func nextJob(now: Date) -> Job? {
        queue.first { $0.notBefore <= now }
    }

    /// Call before an upload goes on the wire, so a delete that arrives
    /// while it is in flight is kept (see enqueue).
    mutating func beginUpload(_ name: String) {
        uploading = name
    }

    /// The upload landed. If the dictation was deleted meanwhile, its delete
    /// job is still queued and now has an entry (and item id) to delete.
    mutating func completeUpload(_ name: String, itemID: String, hash: String, version: Int?) {
        if uploading == name { uploading = nil }
        entries[name] = Entry(itemID: itemID, hash: hash, version: version)
        queue.removeAll { $0.name == name && $0.operation == .upload }
    }

    mutating func completeDelete(_ name: String) {
        entries[name] = nil
        queue.removeAll { $0.name == name && $0.operation == .delete }
    }

    /// Drops a job for good (the dictation is gone, or it can never upload).
    mutating func drop(_ name: String) {
        if uploading == name { uploading = nil }
        queue.removeAll { $0.name == name }
    }

    /// Backs the job off: 30 s, 1 min, 2 min … capped at 6 h. After
    /// `maxAttempts` it waits the full 6 h each time rather than giving up,
    /// so a long outage still ends with everything uploaded.
    /// `operation` picks the job when both an upload and a delete could be
    /// queued; a failed upload whose job a delete replaced backs nothing off.
    mutating func fail(_ name: String, operation: Operation? = nil, now: Date) {
        if uploading == name { uploading = nil }
        guard let index = queue.firstIndex(where: {
            $0.name == name && (operation == nil || $0.operation == operation)
        }) else { return }
        var job = queue.remove(at: index)
        job.attempts += 1
        job.notBefore = now.addingTimeInterval(Self.backoff(attempts: job.attempts))
        queue.append(job)
    }

    static func backoff(attempts: Int) -> TimeInterval {
        min(30 * pow(2, Double(max(0, attempts - 1))), 6 * 60 * 60)
    }

    var knownItemIDs: Set<String> { Set(entries.values.map(\.itemID)).union(knownRemote) }
}

/// Restore on a new Mac: whether a fetched dictation should be written.
/// Restore only adds: it never overwrites or deletes a local dictation, and
/// remote deletes are not applied (same as MeetMouse).
enum SyncRestore {
    enum Decision: Equatable {
        case write
        case alreadyHere
        case unsafe
        /// "Save transcription history" is off: nothing is written, and the
        /// item counts as handled so the cursor moves past it.
        case historyOff
    }

    static func decide(_ payload: RhinoDictationPayload, existingIDs: Set<String>,
                       saveHistory: Bool = true) -> Decision {
        guard payload.kind == "dictation", let uuid = payload.uuid,
              !payload.text.isEmpty else { return .unsafe }
        if existingIDs.contains(uuid.uuidString) { return .alreadyHere }
        return saveHistory ? .write : .historyOff
    }
}

/// Before every pass: is the account key this Mac holds still the account's?
/// A missing envelope is another device's Start over in progress (it deletes
/// the envelope, then puts a new one): this Mac stops and waits, and never
/// creates an envelope on its own, or it would race that device.
enum SyncKeyCheck: Equatable {
    case current
    /// A different envelope: the key here opens nothing. Ask for the new
    /// recovery key.
    case replaced
    /// No envelope: reset on another device. Wait for the person.
    case missing

    static func decide(envelopeFingerprint: String?, localFingerprint: String?) -> SyncKeyCheck {
        guard let envelopeFingerprint else { return .missing }
        return envelopeFingerprint == localFingerprint ? .current : .replaced
    }
}

/// The pull pass's cursor rule (a review fix in MeetMouse): the cursor only
/// moves past items that were handled (written, already here, or not ours
/// to open), so a network error mid-page retries the rest next time.
enum SyncCursor {
    enum Outcome { case handled, retryLater }

    /// Seqs come in ascending order. Returns the new cursor.
    static func advance(from cursor: Int, outcomes: [(seq: Int, outcome: Outcome)]) -> Int {
        var next = cursor
        for (seq, outcome) in outcomes {
            guard outcome == .handled else { break }
            next = max(next, seq)
        }
        return next
    }
}
