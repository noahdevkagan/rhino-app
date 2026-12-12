import Foundation
import GRDB

enum RecordingStatus: String, Codable {
    case pending
    case converting
    case transcribing
    case completed
    case failed
}

struct Recording: Identifiable, Codable, FetchableRecord, PersistableRecord, Equatable {
    let id: UUID
    let timestamp: Date
    let fileName: String
    var transcription: String
    let duration: TimeInterval
    var status: RecordingStatus
    var progress: Float
    var sourceFileURL: String?
    // Where the dictation happened (captured at record-start). All optional with
    // nil defaults so existing Recording(...) call sites (file imports, etc.) and
    // older recordings keep working.
    var sourceAppName: String? = nil
    var sourceWindowTitle: String? = nil
    var sourceURL: String? = nil
    /// Display name of the model used for this transcription (e.g. "whisper-large-v3").
    var modelUsed: String? = nil
    /// True when this transcription came from the remote engine's local fallback (the
    /// server was unreachable). The history row tints the model label to flag it.
    var wasFallback: Bool = false
    /// Verbatim technical detail for a failed transcription (the raw error, the engine
    /// loader's message, the model that was attempted). The `transcription` field of a
    /// failed row carries the short human-actionable reason; this carries what a debug
    /// pass needs — without it, failures in the field are undiagnosable once the
    /// console output is gone. nil for successful rows.
    var failureDetail: String? = nil

    var isRegeneration: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, timestamp, fileName, transcription, duration, status, progress, sourceFileURL
        case sourceAppName, sourceWindowTitle, sourceURL, modelUsed, wasFallback, failureDetail
    }

    static func == (lhs: Recording, rhs: Recording) -> Bool {
        return lhs.id == rhs.id &&
               lhs.status == rhs.status &&
               lhs.progress == rhs.progress &&
               lhs.transcription == rhs.transcription &&
               lhs.isRegeneration == rhs.isRegeneration
    }

    /// Holds recordings.sqlite and the recordings/ audio folder.
    ///
    /// Under XCTest it's a directory private to the test process. xcodebuild runs the test bundle
    /// in parallel workers, each hosting its own Rhino.app with our bundle id, and they all used to
    /// open and migrate the developer's real database at the same instant — one would get "database
    /// is locked" and die in RecordingStore.init's fatalError (and any test that wrote recordings
    /// wrote them into the real history). Same reasoning as DefaultsStore.
    static let storageDirectory: URL = {
        if DefaultsStore.isRunningTests {
            return FileManager.default.temporaryDirectory.appendingPathComponent(
                "rhino-tests-\(ProcessInfo.processInfo.processIdentifier)")
        }
        let applicationSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!
        return applicationSupport.appendingPathComponent(Bundle.main.bundleIdentifier!)
    }()

    static var recordingsDirectory: URL {
        storageDirectory.appendingPathComponent("recordings")
    }

    var url: URL {
        Self.recordingsDirectory.appendingPathComponent(fileName)
    }
    
    /// Restored by Sync from another Mac: text only, no audio file was ever
    /// written at `url` (decisions.md 2026-12-11). Play and regenerate are hidden.
    var isSyncRestored: Bool {
        fileName.hasPrefix(Self.syncRestoredPrefix)
    }

    static let syncRestoredPrefix = "synced-"

    var isPending: Bool {
        status == .pending || status == .converting || status == .transcribing
    }
    
    /// Dictation reruns use the retained audio as their source. Imports keep the
    /// original path, even when processing a retained copy after that file moved.
    var isImportedFile: Bool {
        guard let sourceFileURL, !sourceFileURL.isEmpty else { return false }
        return URL(fileURLWithPath: sourceFileURL).standardizedFileURL != url.standardizedFileURL
    }

    var sourceFileName: String? {
        guard let sourceFileURL = sourceFileURL else { return nil }
        return URL(fileURLWithPath: sourceFileURL).lastPathComponent
    }

    static let databaseTableName = "recordings"

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let timestamp = Column(CodingKeys.timestamp)
        static let fileName = Column(CodingKeys.fileName)
        static let transcription = Column(CodingKeys.transcription)
        static let duration = Column(CodingKeys.duration)
        static let status = Column(CodingKeys.status)
        static let progress = Column(CodingKeys.progress)
        static let sourceFileURL = Column(CodingKeys.sourceFileURL)
        static let sourceAppName = Column(CodingKeys.sourceAppName)
        static let sourceWindowTitle = Column(CodingKeys.sourceWindowTitle)
        static let sourceURL = Column(CodingKeys.sourceURL)
        static let modelUsed = Column(CodingKeys.modelUsed)
        static let wasFallback = Column(CodingKeys.wasFallback)
        static let failureDetail = Column(CodingKeys.failureDetail)
    }
}

@MainActor
class RecordingStore: ObservableObject {
    static let shared = RecordingStore()

    @Published private(set) var recordings: [Recording] = []
    private let dbQueue: DatabaseQueue
    private var retentionTimer: Timer?

    private init() {
        let appDirectory = Recording.storageDirectory
        let dbPath = appDirectory.appendingPathComponent("recordings.sqlite")

        // Another process can hold the write lock (the installed Rhino alongside a dev build, or
        // a CLI run of this binary). Wait for it rather than failing the migration and crashing.
        var config = Configuration()
        config.busyMode = .timeout(5)
        // The stats cache's content hash (historySignature) runs inside SQLite.
        config.prepareDatabase { db in db.add(function: RecordingStore.rowHashFunction) }

        do {
            try FileManager.default.createDirectory(
                at: appDirectory, withIntermediateDirectories: true)
            dbQueue = try DatabaseQueue(path: dbPath.path, configuration: config)
            try setupDatabase()
        } catch {
            fatalError("Failed to setup database: \(error)")
        }
        // Best effort: the queue only selects pending rows, so a row left interrupted
        // can't auto-retry even if relabelling fails (e.g. another process holds the lock).
        do {
            try Self.recoverInterruptedRecordings(in: dbQueue)
        } catch {
            Diag.log.error("Could not mark interrupted recordings failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Run once when opening the store, before any queue work. Never automatically
    /// retry a file that may have terminated the previous process. Keep its source
    /// and any existing transcript so History can offer an explicit retry.
    nonisolated static func recoverInterruptedRecordings(in database: DatabaseQueue) throws {
        let interrupted = Recording.filter([RecordingStatus.converting.rawValue, RecordingStatus.transcribing.rawValue]
            .contains(Recording.Columns.status))
        // Read first: an UPDATE takes the write lock even when it matches nothing.
        guard try database.read({ try interrupted.fetchCount($0) }) > 0 else { return }
        try database.write { db in
            try interrupted.updateAll(db, [
                Recording.Columns.status.set(to: RecordingStatus.failed.rawValue),
                Recording.Columns.progress.set(to: 0),
                Recording.Columns.failureDetail.set(to:
                    "Transcription was interrupted when Rhino closed. Retry this recording from History.")
            ])
        }
    }

    private nonisolated func setupDatabase() throws {
        var migrator = DatabaseMigrator()
        
        migrator.registerMigration("v1") { db in
            try db.create(table: Recording.databaseTableName, ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("timestamp", .datetime).notNull().indexed()
                t.column("fileName", .text).notNull()
                t.column("transcription", .text).notNull().indexed().collate(.nocase)
                t.column("duration", .double).notNull()
            }
        }
        
        migrator.registerMigration("v2_add_status") { db in
            let columns = try db.columns(in: Recording.databaseTableName)
            let columnNames = columns.map { $0.name }
            
            if !columnNames.contains("status") {
                try db.alter(table: Recording.databaseTableName) { t in
                    t.add(column: "status", .text).notNull().defaults(to: "completed")
                }
            }
            if !columnNames.contains("progress") {
                try db.alter(table: Recording.databaseTableName) { t in
                    t.add(column: "progress", .double).notNull().defaults(to: 1.0)
                }
            }
            if !columnNames.contains("sourceFileURL") {
                try db.alter(table: Recording.databaseTableName) { t in
                    t.add(column: "sourceFileURL", .text)
                }
            }
        }

        // Appended AFTER my-monkeys' latest migration (v2_add_status). Both columns are
        // nullable text, so old rows simply get NULL. Guarded by a column-existence check
        // so re-running is a no-op.
        migrator.registerMigration("v3_add_source_context") { db in
            let columnNames = try db.columns(in: Recording.databaseTableName).map { $0.name }
            for column in ["sourceAppName", "sourceWindowTitle", "sourceURL"]
            where !columnNames.contains(column) {
                try db.alter(table: Recording.databaseTableName) { t in
                    t.add(column: column, .text)
                }
            }
        }

        migrator.registerMigration("v4_add_model_used") { db in
            let columnNames = try db.columns(in: Recording.databaseTableName).map { $0.name }
            if !columnNames.contains("modelUsed") {
                try db.alter(table: Recording.databaseTableName) { t in
                    t.add(column: "modelUsed", .text)
                }
            }
        }

        migrator.registerMigration("v5_add_was_fallback") { db in
            let columnNames = try db.columns(in: Recording.databaseTableName).map { $0.name }
            if !columnNames.contains("wasFallback") {
                try db.alter(table: Recording.databaseTableName) { t in
                    t.add(column: "wasFallback", .boolean).notNull().defaults(to: false)
                }
            }
        }

        migrator.registerMigration("v6_add_failure_detail") { db in
            let columnNames = try db.columns(in: Recording.databaseTableName).map { $0.name }
            if !columnNames.contains("failureDetail") {
                try db.alter(table: Recording.databaseTableName) { t in
                    t.add(column: "failureDetail", .text)
                }
            }
        }

        try migrator.migrate(dbQueue)
    }
    
    private nonisolated func fetchAllRecordings() async throws -> [Recording] {
        try await dbQueue.read { db in
            try Recording
                .order(Recording.Columns.timestamp.desc)
                .fetchAll(db)
        }
    }
    
    nonisolated func fetchRecordings(limit: Int, offset: Int) async throws -> [Recording] {
        try await dbQueue.read { db in
            try Recording
                .order(Recording.Columns.timestamp.desc)
                .limit(limit, offset: offset)
                .fetchAll(db)
        }
    }

    /// Fingerprint of the completed history: count, newest timestamp and a content hash of
    /// every row's id, text, time, app, duration and model
    /// (model is in Sync's payload, so a regenerate that keeps the text still re-uploads). The stats cache recomputes only when
    /// it changes (progress updates post recordingsDidUpdate many times per dictation),
    /// and the hash catches edits that keep the text the same length.
    nonisolated func completedHistorySignature() async throws -> String {
        try await dbQueue.read { try Self.historySignature($0) }
    }

    /// See completedHistorySignature. Needs `rowHashFunction` added to the connection.
    nonisolated static func historySignature(_ db: Database) throws -> String {
        let row = try Row.fetchOne(db, sql: """
            SELECT COUNT(*), MAX(timestamp),
                   SUM(\(rowHashFunctionName)(id, transcription, timestamp, sourceAppName, duration, modelUsed))
            FROM recordings WHERE status = ?
            """, arguments: [RecordingStatus.completed.rawValue])
        // Raw values: no decoding, so the stored date format doesn't matter.
        let values: [DatabaseValue] = (0..<3).map { row?[$0] ?? .null }
        return values.map(\.description).joined(separator: "|")
    }

    nonisolated static let rowHashFunctionName = "rhino_row_hash"

    /// 32-bit FNV-1a of a row's fields. 32 bits so SUM over the table can't overflow
    /// SQLite's 64-bit integers; the sum makes the result independent of row order.
    nonisolated static var rowHashFunction: DatabaseFunction {
        DatabaseFunction(rowHashFunctionName, argumentCount: 6, pure: true) { values in
            Int64(rowHash(values.map(\.description)))
        }
    }

    nonisolated static func rowHash(_ fields: [String]) -> UInt32 {
        var hash: UInt32 = 2_166_136_261
        for (index, field) in fields.enumerated() {
            if index > 0 { hash = (hash ^ 0x1F) &* 16_777_619 }  // field separator
            for byte in field.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        }
        return hash
    }

    // MARK: - Sync (decisions.md 2026-12-11)

    /// Every completed dictation, for Sync's scan. Rows Sync skips (empty text) are
    /// filtered by RhinoDictationPayload.shouldSync, not here.
    nonisolated func fetchCompletedDictations() async throws -> [Recording] {
        try await dbQueue.read { db in
            try Recording
                .filter(Recording.Columns.status == RecordingStatus.completed.rawValue)
                .fetchAll(db)
        }
    }

    nonisolated func recordingExists(id: UUID) async throws -> Bool {
        try await dbQueue.read { db in try Recording.fetchOne(db, key: id) != nil }
    }

    /// Writes a dictation restored from Sync: text and metadata only, no audio file.
    /// Never replaces a row that is already here. Returns whether it was written.
    @discardableResult
    func insertRestoredDictation(_ recording: Recording) async throws -> Bool {
        let inserted = try await dbQueue.write { db -> Bool in
            if try Recording.fetchOne(db, key: recording.id) != nil { return false }
            try recording.insert(db)
            return true
        }
        if inserted {
            NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
        }
        return inserted
    }

    /// Only the columns Rhino Wrapped reads, for every completed dictation.
    nonisolated func fetchWrappedDictations() async throws -> [RhinoWrapped.Dictation] {
        try await dbQueue.read { db in
            let rows = try Row.fetchCursor(db, sql: """
                SELECT transcription, timestamp, sourceAppName, duration FROM recordings
                WHERE status = ? ORDER BY timestamp
                """, arguments: [RecordingStatus.completed.rawValue])
            var result: [RhinoWrapped.Dictation] = []
            while let row = try rows.next() {
                guard let timestamp: Date = row["timestamp"] else { continue }
                result.append(RhinoWrapped.Dictation(
                    text: row["transcription"] ?? "",
                    timestamp: timestamp,
                    sourceAppName: row["sourceAppName"],
                    duration: max(row["duration"] ?? 0, 0)))
            }
            return result
        }
    }

    /// One page of the History tab: newest first, optionally narrowed to a search
    /// query and/or one source app (the filter chips).
    nonisolated func fetchHistoryPage(query: String, app: String?, limit: Int, offset: Int) async throws -> [Recording] {
        try await dbQueue.read { db in
            var request = Recording.all()
            if !query.isEmpty {
                request = request.filter(Recording.Columns.transcription.like("%\(query)%").collating(.nocase))
            }
            if let app {
                request = request.filter(Recording.Columns.sourceAppName == app)
            }
            return try request
                .order(Recording.Columns.timestamp.desc)
                .limit(limit, offset: offset)
                .fetchAll(db)
        }
    }

    /// History's count line and filter chips: every row in history, and the source
    /// apps with the most dictations (most first).
    nonisolated func historyOverview(topApps: Int = 5) async throws -> (count: Int, apps: [String]) {
        try await dbQueue.read { db in
            let count = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM recordings") ?? 0
            let apps = try String.fetchAll(db, sql: """
                SELECT sourceAppName FROM recordings
                WHERE sourceAppName IS NOT NULL AND TRIM(sourceAppName) != ''
                GROUP BY sourceAppName ORDER BY COUNT(*) DESC, sourceAppName LIMIT ?
                """, arguments: [topApps])
            return (count, apps)
        }
    }

    /// Home's "Recent": the newest completed dictations with any text.
    nonisolated func fetchRecentDictations(limit: Int) async throws -> [Recording] {
        try await dbQueue.read { db in
            try Recording
                .filter(Recording.Columns.status == RecordingStatus.completed.rawValue)
                .filter(Recording.Columns.transcription != "")
                .order(Recording.Columns.timestamp.desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    func getPendingRecordings() -> [Recording] {
        do {
            return try dbQueue.read { db in
                try Recording
                    .filter([RecordingStatus.pending.rawValue, RecordingStatus.converting.rawValue, RecordingStatus.transcribing.rawValue].contains(Recording.Columns.status))
                    .order(Recording.Columns.timestamp.asc)
                    .fetchAll(db)
            }
        } catch {
            print("Failed to get pending recordings: \(error)")
            return []
        }
    }

    func getNextPendingRecording() -> Recording? {
        do {
            return try dbQueue.read { db in
                try Recording
                    .filter(Recording.Columns.status == RecordingStatus.pending.rawValue)
                    .order(Recording.Columns.timestamp.asc)
                    .limit(1)
                    .fetchOne(db)
            }
        } catch {
            print("Failed to get next pending recording: \(error)")
            return nil
        }
    }

    static let recordingsDidUpdateNotification = Notification.Name("RecordingStore.recordingsDidUpdate")

    func addRecording(_ recording: Recording) {
        Task {
            do {
                try await insertRecording(recording)
                await MainActor.run {
                    NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
                }
                // Keep the store within the retention limit right after a new
                // recording lands, so the count behaves like a fixed-size buffer
                // instead of overshooting until the next periodic check.
                await enforceRetentionPolicy()
            } catch {
                print("Failed to add recording: \(error)")
            }
        }
    }
    
    func addRecordingSync(_ recording: Recording) async throws {
        try await insertRecording(recording)
        await MainActor.run {
            NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
        }
    }
    
    private nonisolated func insertRecording(_ recording: Recording) async throws {
        try await dbQueue.write { db in
            try recording.insert(db)
        }
    }
    
    func updateRecording(_ recording: Recording) {
        Task {
            do {
                try await updateRecordingInDB(recording)
                await MainActor.run {
                    NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
                }
            } catch {
                print("Failed to update recording: \(error)")
            }
        }
    }
    
    func updateRecordingSync(_ recording: Recording) async throws {
        try await updateRecordingInDB(recording)
        await MainActor.run {
            NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
        }
    }
    
    func updateRecordingProgressOnly(_ id: UUID, transcription: String, progress: Float, status: RecordingStatus) {
        Task {
            await updateRecordingProgressOnlySync(id, transcription: transcription, progress: progress, status: status)
        }
    }
    
    static let recordingProgressDidUpdateNotification = Notification.Name("RecordingStore.recordingProgressDidUpdate")
    
    func updateRecordingProgressOnlySync(_ id: UUID, transcription: String, progress: Float, status: RecordingStatus, isRegeneration: Bool? = nil, modelUsed: String? = nil, wasFallback: Bool? = nil, failureDetail: String? = nil) async {
        // A completed run always clears failureDetail (a successful rerun must not keep the
        // stale detail of the failure it just fixed); otherwise the column is only touched
        // when a failure path passes a detail.
        let setFailureDetail = failureDetail != nil || status == .completed
        do {
            _ = try await dbQueue.write { db -> Int in
                var assignments = [
                    Recording.Columns.transcription.set(to: transcription),
                    Recording.Columns.progress.set(to: progress),
                    Recording.Columns.status.set(to: status.rawValue)
                ]
                if let modelUsed {
                    assignments.append(Recording.Columns.modelUsed.set(to: modelUsed))
                }
                if let wasFallback {
                    assignments.append(Recording.Columns.wasFallback.set(to: wasFallback))
                }
                if setFailureDetail {
                    assignments.append(Recording.Columns.failureDetail.set(to: failureDetail))
                }
                return try Recording
                    .filter(Recording.Columns.id == id)
                    .updateAll(db, assignments)
            }
            if let index = recordings.firstIndex(where: { $0.id == id }) {
                var updated = recordings[index]
                updated.transcription = transcription
                updated.progress = progress
                updated.status = status
                if let isRegeneration = isRegeneration {
                    updated.isRegeneration = isRegeneration
                }
                if let modelUsed {
                    updated.modelUsed = modelUsed
                }
                if let wasFallback {
                    updated.wasFallback = wasFallback
                }
                if setFailureDetail {
                    updated.failureDetail = failureDetail
                }
                recordings[index] = updated
            }

            var userInfo: [String: Any] = [
                "id": id,
                "transcription": transcription,
                "progress": progress,
                "status": status
            ]
            if let isRegeneration = isRegeneration {
                userInfo["isRegeneration"] = isRegeneration
            }
            if let modelUsed {
                userInfo["modelUsed"] = modelUsed
            }
            if let wasFallback {
                userInfo["wasFallback"] = wasFallback
            }
            if setFailureDetail {
                // NSNull marks "clear" for the notification consumer; a plain nil would
                // read as "not included" and leave the stale detail on the row.
                userInfo["failureDetail"] = failureDetail ?? NSNull()
            }

            await MainActor.run {
                NotificationCenter.default.post(name: Self.recordingProgressDidUpdateNotification, object: nil, userInfo: userInfo)
            }
        } catch {
            print("Failed to update recording progress: \(error)")
        }
    }

    nonisolated func updateSourceFileURL(_ id: UUID, sourceURL: String) async throws {
        try await dbQueue.write { db in
            try Recording
                .filter(Recording.Columns.id == id)
                .updateAll(db, [
                    Recording.Columns.sourceFileURL.set(to: sourceURL)
                ])
        }
    }

    func updateRecordingStatusOnly(_ id: UUID, progress: Float, status: RecordingStatus, isRegeneration: Bool? = nil) async {
        do {
            _ = try await dbQueue.write { db -> Int in
                try Recording
                    .filter(Recording.Columns.id == id)
                    .updateAll(db, [
                        Recording.Columns.progress.set(to: progress),
                        Recording.Columns.status.set(to: status.rawValue)
                    ])
            }
            if let index = recordings.firstIndex(where: { $0.id == id }) {
                var updated = recordings[index]
                updated.progress = progress
                updated.status = status
                if let isRegeneration = isRegeneration {
                    updated.isRegeneration = isRegeneration
                }
                recordings[index] = updated
            }
            
            var userInfo: [String: Any] = [
                "id": id,
                "progress": progress,
                "status": status
            ]
            if let isRegeneration = isRegeneration {
                userInfo["isRegeneration"] = isRegeneration
            }
            
            await MainActor.run {
                NotificationCenter.default.post(name: Self.recordingProgressDidUpdateNotification, object: nil, userInfo: userInfo)
            }
        } catch {
            print("Failed to update recording status: \(error)")
        }
    }

    private nonisolated func updateRecordingInDB(_ recording: Recording) async throws {
        try await dbQueue.write { db in
            try recording.update(db)
        }
    }

    /// Posted when the user deletes dictations (one row via deleteRecording(_:userInitiated: true),
    /// or Clear all), with the ids as uuidStrings in userInfo["ids"]. Sync queues these for deletion from the server even
    /// while it is off. Retention cleanup deliberately does not post it (decisions.md
    /// 2026-12-11: a per-Mac retention limit must not delete the account's history).
    static let userDidDeleteRecordingsNotification = Notification.Name("RecordingStore.userDidDeleteRecordings")

    /// `userInitiated`: the person deleted this row, so Sync deletes it from the
    /// server too. Automatic cleanup (a queued job whose audio vanished) passes
    /// false and only removes it here.
    func deleteRecording(_ recording: Recording, userInitiated: Bool = false) {
        if userInitiated {
            NotificationCenter.default.post(name: Self.userDidDeleteRecordingsNotification, object: nil,
                                            userInfo: ["ids": [recording.id.uuidString]])
        }
        if recording.isPending {
            TranscriptionQueue.shared.cancelRecording(recording.id)
        }
        
        Task {
            do {
                try await deleteRecordingFromDB(recording)
                try? FileManager.default.removeItem(at: recording.url)
                await MainActor.run {
                    NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
                }
            } catch {
                print("Failed to delete recording: \(error)")
            }
        }
    }
    
    private nonisolated func deleteRecordingFromDB(_ recording: Recording) async throws {
        try await dbQueue.write { db in
            _ = try recording.delete(db)
        }
    }

    func deleteAllRecordings() {
        Task {
            do {
                let allRecordings = try await fetchAllRecordings()
                await MainActor.run {
                    NotificationCenter.default.post(name: Self.userDidDeleteRecordingsNotification, object: nil,
                                                    userInfo: ["ids": allRecordings.map(\.id.uuidString)])
                }
                for recording in allRecordings {
                    try? FileManager.default.removeItem(at: recording.url)
                }
                try await deleteAllRecordingsFromDB()
                await MainActor.run {
                    NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
                }
            } catch {
                print("Failed to delete all recordings: \(error)")
            }
        }
    }
    
    private nonisolated func deleteAllRecordingsFromDB() async throws {
        try await dbQueue.write { db in
            _ = try Recording.deleteAll(db)
        }
    }

    // MARK: - Retention policy

    /// Applies the user's retention policy, deleting recordings that exceed the
    /// configured maximum count and/or that are older than the configured age.
    /// In-progress recordings (pending / converting / transcribing) are never
    /// removed. Returns the number of recordings that were deleted.
    @discardableResult
    func enforceRetentionPolicy() async -> Int {
        let policy = RetentionPolicy()
        guard policy.isActive else { return 0 }

        let deleted: [Recording]
        do {
            deleted = try await deleteExpiredRecordings(policy: policy)
        } catch {
            print("Failed to enforce retention policy: \(error)")
            return 0
        }

        guard !deleted.isEmpty else { return 0 }

        // Remove the stored audio files off the main actor.
        await Task.detached(priority: .utility) {
            for recording in deleted {
                try? FileManager.default.removeItem(at: recording.url)
            }
        }.value

        let deletedIds = Set(deleted.map { $0.id })
        recordings.removeAll { deletedIds.contains($0.id) }

        NotificationCenter.default.post(name: Self.recordingsDidUpdateNotification, object: nil)
        return deleted.count
    }

    /// Interval between periodic age-based retention checks.
    private static let retentionCheckInterval: TimeInterval = 60

    /// Starts a periodic timer that re-applies the retention policy.
    ///
    /// This is needed for the age-based limit: recordings expire as real time
    /// passes, even when no new recordings are added. The count-based limit does
    /// not need this — it is enforced whenever recordings are added (when the
    /// transcription queue drains). The periodic check therefore only does work
    /// while the age policy is enabled.
    func startRetentionScheduler() {
        // Run once immediately so expired recordings are cleaned up on launch.
        Task { await enforceRetentionPolicy() }

        retentionTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: Self.retentionCheckInterval, repeats: true) { _ in
            Task { @MainActor in
                guard AppPreferences.shared.retentionMaxAgeEnabled else { return }
                await RecordingStore.shared.enforceRetentionPolicy()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        retentionTimer = timer
    }

    private nonisolated func deleteExpiredRecordings(policy: RetentionPolicy) async throws -> [Recording] {
        try await dbQueue.write { db in
            let activeStatuses = [
                RecordingStatus.pending.rawValue,
                RecordingStatus.converting.rawValue,
                RecordingStatus.transcribing.rawValue
            ]

            var toDelete: [UUID: Recording] = [:]

            // Age-based expiration: anything older than the cutoff date.
            if let cutoff = policy.ageCutoffDate() {
                let expired = try Recording
                    .filter(!activeStatuses.contains(Recording.Columns.status))
                    .filter(Recording.Columns.timestamp < cutoff)
                    .fetchAll(db)
                for recording in expired {
                    toDelete[recording.id] = recording
                }
            }

            // Count-based expiration: keep the newest `maxCount`, drop the rest.
            if policy.maxCountEnabled, policy.maxCount > 0 {
                let finished = try Recording
                    .filter(!activeStatuses.contains(Recording.Columns.status))
                    .order(Recording.Columns.timestamp.desc)
                    .fetchAll(db)
                if finished.count > policy.maxCount {
                    for recording in finished[policy.maxCount...] {
                        toDelete[recording.id] = recording
                    }
                }
            }

            for recording in toDelete.values {
                _ = try recording.delete(db)
            }

            return Array(toDelete.values)
        }
    }

    func searchRecordings(query: String) -> [Recording] {
        do {
            return try dbQueue.read { db in
                try Recording
                    .filter(Recording.Columns.transcription.like("%\(query)%").collating(.nocase))
                    .order(Recording.Columns.timestamp.desc)
                    .limit(100)
                    .fetchAll(db)
            }
        } catch {
            print("Failed to search recordings: \(error)")
            return []
        }
    }
    
    nonisolated func searchRecordingsAsync(query: String, limit: Int = 100, offset: Int = 0) async -> [Recording] {
        do {
            return try await dbQueue.read { db in
                try Recording
                    .filter(Recording.Columns.transcription.like("%\(query)%").collating(.nocase))
                    .order(Recording.Columns.timestamp.desc)
                    .limit(limit, offset: offset)
                    .fetchAll(db)
            }
        } catch {
            print("Failed to search recordings: \(error)")
            return []
        }
    }
}
