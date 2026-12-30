import AppKit
import Foundation
import Observation

// Mouse+Rhino Sync on this Mac (decisions.md 2026-12-11). Off by default;
// while off nothing here touches the network. Ported from MeetMouse's
// Views/SyncViews.swift (same stages, same review fixes), with dictations
// from RecordingStore in place of session files. Sealing, the ledger and
// restore rules live in SyncCore.swift, the HTTP calls in SyncService.swift.

/// Device-only Keychain items for Sync: the session token and the account
/// key. Never synchronizable (iCloud Keychain would copy the key off the Mac).
enum SyncKeychain {
    private static let service = "com.rhinovoice.sync"
    static let sessionAccount = "session"
    static let accountKeyAccount = "account-key"
    /// The recovery key shown at setup, kept until the person ticks "I saved
    /// it": quitting before Done shows it again instead of losing it.
    static let unconfirmedRecoveryAccount = "recovery-key-unconfirmed"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false]
    }

    static func read(_ account: String) -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    @discardableResult
    static func save(_ data: Data, _ account: String) -> Bool {
        let attributes: [String: Any] = [kSecValueData as String: data,
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query(account).merging(attributes) { _, new in new } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}

@MainActor @Observable
final class SyncManager {
    static let shared = SyncManager()

    enum Stage: Equatable {
        case off
        case code
        case subscribe
        case enterRecoveryKey
        case saveRecoveryKey(String)
        /// Another device deleted the envelope (Start over). Wait for the
        /// person: enter the new key, or set up again from this Mac.
        case resetElsewhere
        case on
    }

    private(set) var stage: Stage = .off
    private(set) var email = ""
    private(set) var busy = false
    private(set) var message: String?
    private(set) var messageIsError = false
    /// Uploads refused because Sync lapsed (reads still work for 30 days).
    private(set) var paused = false
    /// Whether Checkout will give this account its free month.
    private(set) var trialAvailable = true
    private(set) var lastSynced: Date?
    private(set) var pendingCount = 0
    private(set) var syncedCount = 0

    static let enabledKey = "syncEnabled"
    static let emailKey = "syncEmail"
    /// `SyncCrypto.envelopeFingerprint` of the envelope the Keychain key belongs to.
    static let keyFingerprintKey = "syncKeyFingerprint"
    /// Set when the envelope vanished or changed under a running Sync. While
    /// set, setup never creates an envelope on its own (that would race the
    /// device doing Start over); only "Set up again" does.
    static let resetElsewhereKey = "syncResetElsewhere"
    nonisolated static let app = SyncService.app
    static let deviceName = Host.current().localizedName ?? "Mac"

    private let service: SyncService
    private var ledger: SyncLedger
    private var loop: Task<Void, Never>?
    private var running = false
    private var rerun = false
    private var pollTask: Task<Void, Never>?
    private var setupTask: Task<Void, Never>?
    private var changeDebounce: Task<Void, Never>?

    var isOn: Bool { stage == .on }

    init(service: SyncService = SyncService()) {
        self.service = service
        ledger = Self.loadLedger()
        email = UserDefaults.standard.string(forKey: Self.emailKey) ?? ""
        refreshIndicators()

        // Explicit deletes: queued even while Sync is off.
        NotificationCenter.default.addObserver(
            forName: RecordingStore.userDidDeleteRecordingsNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let ids = note.userInfo?["ids"] as? [String] else { return }
            MainActor.assumeIsolated { self?.dictationsDeleted(ids) }
        }
        // New or edited dictations: sync soon after they land (debounced, since
        // progress updates post this many times per dictation).
        NotificationCenter.default.addObserver(
            forName: RecordingStore.recordingsDidUpdateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.historyChanged() }
        }

        if UserDefaults.standard.bool(forKey: Self.enabledKey),
           SyncKeychain.read(SyncKeychain.sessionAccount) != nil,
           SyncKeychain.read(SyncKeychain.accountKeyAccount) != nil,
           SyncKeychain.read(SyncKeychain.unconfirmedRecoveryAccount) == nil {
            stage = .on
            startLoop()
        } else if SyncKeychain.read(SyncKeychain.sessionAccount) != nil {
            // Signed in but setup didn't finish (Checkout or the recovery
            // key step): pick up where it stopped.
            Task { await continueSetup() }
        }
    }

    // MARK: Turning Sync on

    func sendCode(to address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.contains("@"), trimmed.contains(".") else {
            return show("Type the email address you want to use for Sync.", error: true)
        }
        run {
            try await self.service.startSignIn(email: trimmed)
            self.email = trimmed
            UserDefaults.standard.set(trimmed, forKey: Self.emailKey)
            self.stage = .code
            self.show("We emailed a 6-digit code to \(trimmed).")
        }
    }

    func verify(code: String) {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else { return show("Type the 6-digit code from the email.", error: true) }
        run {
            let token = try await self.service.verify(email: self.email, code: digits, deviceName: Self.deviceName)
            SyncKeychain.save(Data(token.utf8), SyncKeychain.sessionAccount)
            await self.continueSetup()
        }
    }

    func useDifferentEmail() {
        stopPolling()
        if let token { Task { await service.logout(token: token) } }
        SyncKeychain.delete(SyncKeychain.sessionAccount)
        stage = .off
        message = nil
    }

    func openCheckout() {
        guard let token else { return useDifferentEmail() }
        run {
            NSWorkspace.shared.open(try await self.service.checkoutURL(token: token))
            guard self.stage == .subscribe else { return }   // Manage: the billing page
            self.show("Finish in your browser. This page moves on by itself once Sync is active.")
            self.pollForSubscription()
        }
    }

    func checkSubscription() {
        run { await self.continueSetup() }
    }

    /// "Sync was reset on another device": look again. Goes to the recovery
    /// key step once that device has put its new envelope.
    func checkAfterReset() {
        run {
            await self.continueSetup()
            if self.stage == .resetElsewhere {
                self.show("Sync isn't set up again yet. Finish on the other device, or set up again from this Mac.")
            }
        }
    }

    /// The explicit choice to make a new envelope from this Mac after a reset.
    func setUpAgainAfterReset() {
        UserDefaults.standard.removeObject(forKey: Self.resetElsewhereKey)
        run { await self.continueSetup() }
    }

    func enterRecoveryKey(_ text: String) {
        guard let recovery = RecoveryKey.parse(text) else {
            return show("That isn't a recovery key. It's 32 letters and numbers in groups of 4.", error: true)
        }
        guard let token else { return useDifferentEmail() }
        run {
            guard let envelope = try await self.service.keyEnvelope(token: token) else {
                await self.continueSetup()
                return
            }
            do {
                let key = try SyncCrypto.openEnvelope(envelope, recoveryKey: recovery)
                self.saveAccountKey(key, envelope: envelope)
                self.turnOn()
                self.show("Sync is on. Dictations from your other Mac are coming down now.")
            } catch {
                self.show("That recovery key doesn't match this account. Check it and try again.", error: true)
            }
        }
    }

    func recoveryKeySaved() {
        SyncKeychain.delete(SyncKeychain.unconfirmedRecoveryAccount)
        turnOn()
        show("Sync is on. Your dictations upload in the background.")
    }

    /// Lost recovery key: wipe the envelope and everything synced (MeetMouse
    /// meetings too: one account key covers both apps), then set up fresh from
    /// this Mac. Dictations on this Mac are untouched.
    func startOver() {
        guard let token else { return useDifferentEmail() }
        run {
            try await self.service.deleteEverything(token: token)
            self.dropAccountKey()
            UserDefaults.standard.removeObject(forKey: Self.resetElsewhereKey)
            await self.continueSetup()
        }
    }

    /// Where setup goes next, from the server's view of the account. One at a
    /// time: the Checkout poll and "check again" can both ask, and a second
    /// pass racing the first would hit its own envelope's 409. The work runs
    /// in its own task, so cancelling a caller (the poll) can't cancel it halfway.
    private func continueSetup() async {
        if let setupTask { return await setupTask.value }
        let task = Task { @MainActor in await self.continueSetupOnce() }
        setupTask = task
        await task.value
        setupTask = nil
    }

    private func continueSetupOnce() async {
        guard let token else { stage = .off; return }
        do {
            let me = try await service.me(token: token)
            email = me.email
            trialAvailable = me.trialAvailable ?? true
            guard me.entitled else {
                if stage != .subscribe { stage = .subscribe }
                return
            }
            let envelope = try await service.keyEnvelope(token: token)
            if let envelope, SyncKeychain.read(SyncKeychain.accountKeyAccount) != nil,
               UserDefaults.standard.string(forKey: Self.keyFingerprintKey) != SyncCrypto.envelopeFingerprint(envelope) {
                // A key from before a Start over (here, on another Mac or in
                // MeetMouse) or from another account: it opens nothing.
                dropAccountKey()
            }
            if envelope != nil { UserDefaults.standard.removeObject(forKey: Self.resetElsewhereKey) }
            let localKey = SyncKeychain.read(SyncKeychain.accountKeyAccount)
            switch (envelope, localKey) {
            case (.some, .some):
                if let unconfirmed = SyncKeychain.read(SyncKeychain.unconfirmedRecoveryAccount)
                    .flatMap({ String(data: $0, encoding: .utf8) }) {
                    // Quit before "I saved it": show the same key again.
                    stage = .saveRecoveryKey(unconfirmed)
                } else {
                    // This Mac already holds the key (turned Sync off and on).
                    turnOn()
                }
            case (.some, .none):
                // Set up already, in MeetMouse or Rhino on another Mac.
                stage = .enterRecoveryKey
            case (.none, _) where UserDefaults.standard.bool(forKey: Self.resetElsewhereKey):
                // Reset on another device that hasn't put its new envelope
                // yet (or never will). Making one here would race it.
                stage = .resetElsewhere
            case (.none, _):
                // First device on this account, or after Start over.
                let accountKey = SyncCrypto.randomBytes(count: 32)
                let recovery = RecoveryKey.generate()
                let sealed = try SyncCrypto.makeEnvelope(accountKey: accountKey, recoveryKey: recovery)
                do {
                    try await service.putKeyEnvelope(sealed, token: token)
                } catch SyncService.Failure.conflict {
                    stage = .enterRecoveryKey
                    return
                }
                dropAccountKey()
                saveAccountKey(accountKey, envelope: sealed)
                let shown = RecoveryKey.format(recovery)
                SyncKeychain.save(Data(shown.utf8), SyncKeychain.unconfirmedRecoveryAccount)
                stage = .saveRecoveryKey(shown)
            }
        } catch SyncService.Failure.signedOut {
            signedOut()
        } catch {
            show(Self.describe(error), error: true)
        }
    }

    private func pollForSubscription() {
        stopPolling()
        pollTask = Task { [weak self] in
            for _ in 0..<120 {   // 10 minutes
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self, self.stage == .subscribe else { return }
                await self.continueSetup()
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    private func saveAccountKey(_ key: Data, envelope: SyncKeyEnvelope) {
        SyncKeychain.save(key, SyncKeychain.accountKeyAccount)
        UserDefaults.standard.set(SyncCrypto.envelopeFingerprint(envelope), forKey: Self.keyFingerprintKey)
    }

    /// Forgets the account key and everything recorded under it. Dictations
    /// on this Mac are untouched.
    private func dropAccountKey() {
        SyncKeychain.delete(SyncKeychain.accountKeyAccount)
        SyncKeychain.delete(SyncKeychain.unconfirmedRecoveryAccount)
        UserDefaults.standard.removeObject(forKey: Self.keyFingerprintKey)
        ledger = SyncLedger()
        saveLedger()
        refreshIndicators()
    }

    private func turnOn() {
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        stage = .on
        paused = false
        startLoop()
    }

    /// Stops all uploads and downloads. Dictations on this Mac and on the
    /// server stay; the key stays in Keychain so turning on again is quick.
    func turnOff() {
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        loop?.cancel()
        loop = nil
        stopPolling()
        if let token { Task { await service.logout(token: token) } }
        SyncKeychain.delete(SyncKeychain.sessionAccount)
        stage = .off
        refreshIndicators()
        show("Sync is off. Nothing leaves this Mac.")
    }

    // MARK: The sync loop

    private var token: String? {
        SyncKeychain.read(SyncKeychain.sessionAccount).flatMap { String(data: $0, encoding: .utf8) }
    }

    private var accountKey: Data? { SyncKeychain.read(SyncKeychain.accountKeyAccount) }

    private func startLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.syncNow()
                try? await Task.sleep(for: .seconds(5 * 60))
            }
        }
    }

    func syncNow() async {
        guard stage == .on else { return }
        if running { rerun = true; return }
        running = true
        defer { running = false }
        repeat {
            rerun = false
            guard await keyStillCurrent() else { break }
            await scan()
            await pull()
            await drainQueue()
        } while rerun && stage == .on
        refreshIndicators()
    }

    /// Start over elsewhere replaces the envelope (and wipes the items); a Mac
    /// still holding the old key would upload dictations nobody else can open.
    /// Checked before every pass.
    private func keyStillCurrent() async -> Bool {
        guard let token else { return false }
        let envelope: SyncKeyEnvelope?
        do {
            envelope = try await service.keyEnvelope(token: token)
        } catch SyncService.Failure.signedOut {
            signedOut()
            return false
        } catch {
            return true   // offline or a hiccup: the uploads will just retry
        }
        let check = SyncKeyCheck.decide(
            envelopeFingerprint: envelope.map(SyncCrypto.envelopeFingerprint),
            localFingerprint: UserDefaults.standard.string(forKey: Self.keyFingerprintKey))
        if check == .current { return true }
        // Replaced or missing: the key here opens nothing new. Stop, and never
        // make an envelope from here without the person asking (a missing one
        // is usually another device's Start over halfway through).
        dropAccountKey()
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        UserDefaults.standard.set(true, forKey: Self.resetElsewhereKey)
        if check == .replaced {
            stage = .enterRecoveryKey
            show("Sync was reset on another device. Enter the new recovery key to keep syncing.", error: true)
        } else {
            stage = .resetElsewhere
            show("Sync was reset on another device. Enter the new recovery key once it's set up there, or set up again from this Mac.", error: true)
        }
        return false
    }

    /// The session is gone (expired, or signed out elsewhere): back to the
    /// email step. The account key stays in Keychain for a quick return.
    private func signedOut() {
        stopPolling()
        loop?.cancel()
        loop = nil
        stage = .off
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        SyncKeychain.delete(SyncKeychain.sessionAccount)
        show("Your sign-in expired. Type your email to sign in again.", error: true)
    }

    private func historyChanged() {
        guard stage == .on else { return }
        changeDebounce?.cancel()
        changeDebounce = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    /// Queued even while Sync is off (nothing is sent until it's on), so a
    /// dictation deleted then never lingers on the server.
    func dictationsDeleted(_ ids: [String]) {
        ledger.noteDeleted(ids)
        saveLedger()
        refreshIndicators()
        guard stage == .on else { return }
        Task { await syncNow() }
    }

    /// Queues every dictation whose content differs from what was sent (the
    /// backfill, and edits made later). Skipped entirely while the history's
    /// content signature is unchanged since the last scan.
    private func scan() async {
        let store = RecordingStore.shared
        guard let signature = try? await store.completedHistorySignature() else { return }
        if signature == ledger.historySignature { return }
        guard let rows = try? await store.fetchCompletedDictations() else { return }
        let present = await Task.detached { Self.contentHashes(rows) }.value
        ledger.applyScan(present: present)
        ledger.historySignature = signature
        saveLedger()
    }

    private func drainQueue() async {
        guard let token, let accountKey, ledger.nextJob(now: Date()) != nil else { return }
        guard let rows = try? await RecordingStore.shared.fetchCompletedDictations() else { return }
        let byID = Dictionary(rows.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        while stage == .on, !paused, let job = ledger.nextJob(now: Date()) {
            let itemID = ledger.entries[job.name]?.itemID
                ?? SyncCrypto.itemID(accountKey: accountKey, app: Self.app, fileName: job.name)
            do {
                switch job.operation {
                case .upload:
                    guard let row = byID[job.name], let payload = Self.payload(for: row) else {
                        ledger.drop(job.name)   // gone, or no longer syncable
                        continue
                    }
                    let prepared = try await Task.detached {
                        try Self.seal(payload, accountKey: accountKey, itemID: itemID)
                    }.value
                    ledger.beginUpload(job.name)
                    let result = try await service.putItem(prepared.blob, itemID: itemID, token: token)
                    ledger.completeUpload(job.name, itemID: itemID, hash: prepared.hash, version: result.version)
                case .delete:
                    do {
                        try await service.deleteItem(itemID: itemID, token: token)
                    } catch SyncService.Failure.notFound {
                        // Already gone from the server: done.
                    }
                    ledger.completeDelete(job.name)
                }
                lastSynced = Date()
            } catch SyncService.Failure.needsSubscription {
                ledger.uploading = nil
                paused = true
            } catch SyncService.Failure.signedOut {
                ledger.uploading = nil
                signedOut()
            } catch SyncError.tooLarge {
                ledger.drop(job.name)
            } catch {
                ledger.fail(job.name, operation: job.operation, now: Date())
            }
            saveLedger()
            refreshIndicators()
        }
    }

    /// Downloads dictations this Mac doesn't have (restore on a new Mac, and
    /// dictations from another Mac). Never deletes or overwrites a local row.
    /// The cursor only moves past items that were restored or deliberately
    /// skipped; a network or database failure stops the pass, and the next
    /// one starts again at that item.
    private func pull() async {
        guard let token, let accountKey else { return }
        var wroteRows = false
        defer {
            saveLedger()
            // Restored rows count toward this Mac's Retention setting. Retention
            // removals never post userDidDeleteRecordings, so they stay on the
            // server; the next scan files them under knownRemote.
            if wroteRows { Task { await RecordingStore.shared.enforceRetentionPolicy() } }
        }
        do {
            while stage == .on {
                let page = try await service.changes(since: ledger.cursor, token: token)
                paused = !page.writable
                for change in page.items {
                    if !change.deleted, !ledger.knownItemIDs.contains(change.id) {
                        do {
                            // nil: deleted since the list was made.
                            if let blob = try await service.getItem(itemID: change.id, token: token) {
                                if try await restore(blob, change: change, accountKey: accountKey) { wroteRows = true }
                            }
                        } catch is SyncError {
                            // Can never open (damaged, or not sealed with this
                            // key): skip it rather than block every later item.
                        } catch is DecodingError {
                        }
                    }
                    ledger.cursor = SyncCursor.advance(from: ledger.cursor, outcomes: [(change.seq, .handled)])
                }
                ledger.cursor = max(ledger.cursor, page.cursor)
                saveLedger()
                if !page.more { break }
            }
        } catch SyncService.Failure.needsSubscription {
            paused = true
        } catch {
            // Offline, a server hiccup or a database error: the next pass
            // picks up from the cursor, which stopped at this item.
        }
    }

    /// Returns whether a row was written.
    private func restore(_ blob: Data, change: SyncService.Change, accountKey: Data) async throws -> Bool {
        let payload = try await Task.detached {
            try RhinoDictationPayload.decode(
                SyncCrypto.open(blob, accountKey: accountKey, app: Self.app, itemID: change.id))
        }.value
        guard let uuid = payload.uuid else { return false }
        let exists = try await RecordingStore.shared.recordingExists(id: uuid)
        var wrote = false
        switch SyncRestore.decide(payload, existingIDs: exists ? [uuid.uuidString] : [],
                                  saveHistory: AppPreferences.shared.saveTranscriptionHistory) {
        case .unsafe, .historyOff:
            // historyOff: this Mac keeps no history, so nothing is written;
            // the cursor moves past it like any handled item.
            return false
        case .alreadyHere:
            break
        case .write:
            wrote = try await RecordingStore.shared.insertRestoredDictation(Recording(
                id: uuid,
                timestamp: payload.startedAt,
                // No audio comes down; nothing is ever written at this name.
                fileName: "\(Recording.syncRestoredPrefix)\(uuid.uuidString).wav",
                transcription: payload.text,
                duration: payload.durationSec,
                status: .completed,
                progress: 1.0,
                sourceFileURL: nil,
                sourceAppName: payload.app,
                modelUsed: payload.model))
        }
        // The hash is the remote one, so a local copy that differs uploads.
        ledger.recordRestored(name: uuid.uuidString, itemID: change.id,
                              hash: try payload.contentHash(), version: change.version)
        return wrote
    }

    private func refreshIndicators() {
        let queued = Set(ledger.queue.map(\.name))
        syncedCount = Set(ledger.entries.keys).subtracting(queued).count
        pendingCount = ledger.queue.filter { $0.operation == .upload }.count
    }

    // MARK: Payloads (off the main actor)

    nonisolated static func payload(for row: Recording) -> RhinoDictationPayload? {
        guard RhinoDictationPayload.shouldSync(status: row.status.rawValue, text: row.transcription) else { return nil }
        return RhinoDictationPayload(id: row.id.uuidString, text: row.transcription, startedAt: row.timestamp,
                                     durationSec: row.duration, app: row.sourceAppName, model: row.modelUsed)
    }

    nonisolated static func contentHashes(_ rows: [Recording]) -> [String: String] {
        var result: [String: String] = [:]
        for row in rows {
            if let payload = payload(for: row), let hash = try? payload.contentHash() {
                result[payload.id] = hash
            }
        }
        return result
    }

    struct Sealed: Sendable { let blob: Data; let hash: String }

    nonisolated static func seal(_ payload: RhinoDictationPayload, accountKey: Data, itemID: String) throws -> Sealed {
        let plain = try payload.encoded()
        let blob = try SyncCrypto.seal(plain, accountKey: accountKey, app: app, itemID: itemID)
        return Sealed(blob: blob, hash: SyncCrypto.sha256Hex(plain))
    }

    // MARK: Ledger on disk

    private static var ledgerURL: URL { Recording.storageDirectory.appendingPathComponent("sync-ledger.json") }

    private static func loadLedger() -> SyncLedger {
        guard let data = try? Data(contentsOf: ledgerURL),
              let ledger = try? JSONDecoder().decode(SyncLedger.self, from: data) else { return SyncLedger() }
        return ledger
    }

    private func saveLedger() {
        guard let data = try? JSONEncoder().encode(ledger) else { return }
        try? FileManager.default.createDirectory(at: Recording.storageDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.ledgerURL, options: .atomic)
    }

    // MARK: Messages

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        message = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                try await work()
            } catch SyncService.Failure.signedOut where self.token != nil {
                // A saved session the server no longer accepts. (No session yet
                // means a wrong or expired code, which describe() covers.)
                self.signedOut()
            } catch {
                show(Self.describe(error), error: true)
            }
        }
    }

    private func show(_ text: String, error: Bool = false) {
        message = text
        messageIsError = error
    }

    static func describe(_ error: Error) -> String {
        switch error {
        case SyncService.Failure.signedOut: return "That code didn't work or has expired. Send a new one."
        case SyncService.Failure.needsSubscription: return "Sync needs an active subscription."
        case SyncService.Failure.server(_, let message?): return message
        case SyncService.Failure.server(let status, nil): return "The Sync server answered \(status). Try again in a minute."
        case let error as URLError where error.code == .notConnectedToInternet: return "You're offline. Try again when you're connected."
        default: return "Something went wrong: \(error.localizedDescription)"
        }
    }
}
