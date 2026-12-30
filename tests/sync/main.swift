import CryptoKit
import Foundation

private var failed = false

private func check(_ condition: Bool, _ label: String, _ detail: String = "") {
    print("sync \(label): \(condition ? "PASS" : "FAIL\(detail.isEmpty ? "" : " — \(detail)")")")
    if !condition { failed = true }
}

@main
struct SyncTests {
    static func main() throws {
        // Vectors copied from MeetMouse's tests/sync (and web-share/test/sync.test.mjs):
        // account key is bytes 0..31, recovery key 100..119, salt 0x10..0x1f,
        // nonce 0xa0..0xab. If one of these fails, Rhino and MeetMouse no longer
        // share a format: fix the code, never the vector.
        let accountKey = Data((0..<32).map { UInt8($0) })
        let recovery = Data((0..<20).map { UInt8(100 + $0) })
        let salt = Data((0..<16).map { UInt8(0x10 + $0) })
        let nonce = try AES.GCM.Nonce(data: Data((0..<12).map { UInt8(0xa0 + $0) }))

        check(SyncCrypto.base64URL(SyncCrypto.itemsKey(accountKey: accountKey))
                == "7aH-bMMP_JwPySR1KUpMoMtE2rNNGxQpdZUtXd8h4zE", "items key matches MeetMouse/WebCrypto")
        let id = SyncCrypto.itemID(accountKey: accountKey, app: "meetmouse",
                                   fileName: "2026-01-02T10-00_demo.md")
        check(id == "5Xvq7xibLB8LR49xYwt24A", "item id matches MeetMouse/WebCrypto", id)
        let secret = Data((0x40...0x5f).map { UInt8($0) })
        let wrapped = try SyncCrypto.sealPairing(accountKey: accountKey, secret: secret,
                                                 nonce: AES.GCM.Nonce(data: Data((0xa0...0xab).map { UInt8($0) })))
        check(wrapped == "oKGio6SlpqeoqaqrtI9N3DNo2gUqMVLu_3-QptCQGG0z6s2GXIqzV0uYTyN2Hz3fSeQwweNpzWQTtrOn",
              "pairing vector matches MeetMouse", wrapped)

        let dictationID = "0B8E2A4C-6D1F-4E3A-9C5B-7A2D8E1F3C4B"
        let rhinoID = SyncCrypto.itemID(accountKey: accountKey, app: "rhino", fileName: dictationID)
        check(rhinoID.count == 22, "rhino item id is 22 characters (the Worker's route shape)")
        check(SyncCrypto.itemID(accountKey: accountKey, app: "meetmouse", fileName: dictationID) != rhinoID,
              "the same name in MeetMouse is another item")
        check(SyncCrypto.itemID(accountKey: accountKey, app: "rhino", fileName: dictationID) == rhinoID,
              "the same dictation always gets the same item id")

        let blob = try SyncCrypto.seal(Data(#"{"hello":"sync"}"#.utf8), accountKey: accountKey,
                                       app: "meetmouse", itemID: id, nonce: nonce)
        check(SyncCrypto.base64URL(blob) == "AaChoqOkpaanqKmqqw4WOW6HbKpOHjUv7qF8xUlZdnZu6NktcvHWkZyubQvc",
              "sealed blob matches MeetMouse/WebCrypto", SyncCrypto.base64URL(blob))
        check(try SyncCrypto.open(blob, accountKey: accountKey, app: "meetmouse", itemID: id)
                == Data(#"{"hello":"sync"}"#.utf8), "blob opens")
        check((try? SyncCrypto.open(blob, accountKey: accountKey, app: "rhino", itemID: id)) == nil,
              "a MeetMouse blob doesn't open as a Rhino item (app is in the AAD)")
        check((try? SyncCrypto.open(blob, accountKey: Data(repeating: 9, count: 32), app: "meetmouse", itemID: id)) == nil,
              "another account's key doesn't open it")
        var tampered = blob
        tampered[tampered.count - 1] ^= 1
        check((try? SyncCrypto.open(tampered, accountKey: accountKey, app: "meetmouse", itemID: id)) == nil,
              "a flipped bit is rejected")
        let fresh1 = try SyncCrypto.seal(Data("same".utf8), accountKey: accountKey, app: "rhino", itemID: rhinoID)
        let fresh2 = try SyncCrypto.seal(Data("same".utf8), accountKey: accountKey, app: "rhino", itemID: rhinoID)
        check(fresh1 != fresh2 && fresh1.first == 1, "every seal gets a fresh nonce")
        check((try? SyncCrypto.seal(Data(count: SyncCrypto.maxBlobBytes), accountKey: accountKey,
                                    app: "rhino", itemID: rhinoID)) == nil, "blobs over 8 MB are refused")

        let envelope = try SyncCrypto.makeEnvelope(accountKey: accountKey, recoveryKey: recovery,
                                                   salt: salt, nonce: nonce)
        check(envelope == SyncKeyEnvelope(v: 1, salt: "EBESExQVFhcYGRobHB0eHw", nonce: "oKGio6Slpqeoqaqr",
                                          ciphertext: "vSQzcLh_zB7RYP9gDZGp6sIu1VSvGQ_oCw_BlxtFMUsDT8GuYMhN2EJv8rTq1mw6"),
              "envelope matches MeetMouse/WebCrypto", envelope.ciphertext)
        check(try SyncCrypto.openEnvelope(envelope, recoveryKey: recovery) == accountKey,
              "recovery key opens the envelope")
        var wrongKey = recovery
        wrongKey[0] ^= 1
        do {
            _ = try SyncCrypto.openEnvelope(envelope, recoveryKey: wrongKey)
            check(false, "a wrong recovery key is refused")
        } catch {
            check(error as? SyncError == .wrongRecoveryKey, "a wrong recovery key is refused", "\(error)")
        }
        let json = try JSONEncoder().encode(envelope)
        let keys = (try JSONSerialization.jsonObject(with: json) as? [String: Any])?.keys.sorted() ?? []
        check(keys == ["ciphertext", "nonce", "salt", "v"], "envelope JSON is exactly what the Worker accepts")
        let fingerprint = SyncCrypto.envelopeFingerprint(envelope)
        var other = envelope
        other = SyncKeyEnvelope(v: 1, salt: envelope.salt, nonce: envelope.nonce, ciphertext: "x" + envelope.ciphertext.dropFirst())
        check(fingerprint.count == 64 && SyncCrypto.envelopeFingerprint(other) != fingerprint,
              "a new envelope (Start over) has another fingerprint")

        // Recovery key text.
        let shown = RecoveryKey.format(recovery)
        check(shown == "CHJP-CSV8-D5N6-PV3D-DSQQ-0WBJ-EDT7-AXKQ", "recovery key text matches MeetMouse's vector", shown)
        check(RecoveryKey.parse(shown) == recovery, "recovery key round trips")
        check(RecoveryKey.parse(shown.lowercased().replacingOccurrences(of: "-", with: " ")) == recovery,
              "lowercase with spaces still parses")
        let withLookalikes = shown.replacingOccurrences(of: "0", with: "O").replacingOccurrences(of: "1", with: "l")
        check(RecoveryKey.parse(withLookalikes) == recovery, "O for 0 and l for 1 are forgiven")
        check(RecoveryKey.parse(String(shown.dropLast())) == nil, "a short key is refused")
        check(RecoveryKey.parse(shown + "U") == nil, "a stray character is refused")
        for _ in 0..<50 {
            let key = RecoveryKey.generate()
            if RecoveryKey.parse(RecoveryKey.format(key)) != key { check(false, "random keys round trip"); break }
        }

        // Payload: text and metadata only.
        let payload = RhinoDictationPayload(id: dictationID, text: "Send the deck to Sam by Friday.",
                                            startedAt: Date(timeIntervalSince1970: 1_767_348_000),
                                            durationSec: 4.2, app: "Slack", model: "Parakeet v2")
        check(payload.wordCount == 7, "word count", "\(payload.wordCount)")
        let decoded = try RhinoDictationPayload.decode(payload.encoded())
        check(decoded == payload, "payload round trips")
        let payloadKeys = (try JSONSerialization.jsonObject(with: payload.encoded()) as? [String: Any])?.keys.sorted() ?? []
        check(payloadKeys == ["app", "durationSec", "id", "kind", "model", "schemaVersion", "startedAt", "text", "wordCount"],
              "payload has no audio, window title or URL", "\(payloadKeys)")
        check(try payload.contentHash() == payload.contentHash(), "the hash is stable")
        let edited = RhinoDictationPayload(id: dictationID, text: "Send the deck to Sam by Monday.",
                                           startedAt: payload.startedAt, durationSec: 4.2, app: "Slack", model: "Parakeet v2")
        check(try edited.contentHash() != payload.contentHash(), "an edit changes the content hash")
        check(RhinoDictationPayload.shouldSync(status: "completed", text: "hi"), "completed dictations sync")
        for (status, text) in [("failed", "Model not loaded"), ("transcribing", "hal"), ("completed", "  \n")] {
            check(!RhinoDictationPayload.shouldSync(status: status, text: text), "\(status) \(text.debugDescription) stays local")
        }
        check(RhinoDictationPayload(id: dictationID, text: "x", startedAt: payload.startedAt, durationSec: .nan,
                                    app: nil, model: nil).durationSec == 0, "a NaN duration encodes as 0")

        // Ledger and retry queue.
        var ledger = SyncLedger()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        check(ledger.noteContent(name: "A", hash: "h1"), "a new dictation is queued")
        check(!ledger.isSynced("A"), "a queued dictation isn't synced yet")
        ledger.noteContent(name: "A", hash: "h1")
        check(ledger.queue.count == 1, "queueing twice keeps one job")
        ledger.fail("A", now: now)
        check(ledger.nextJob(now: now) == nil, "a failed job waits")
        check(ledger.nextJob(now: now.addingTimeInterval(31))?.name == "A", "then retries after 30 s")
        ledger.fail("A", now: now)
        check(ledger.queue[0].attempts == 2 && ledger.queue[0].notBefore == now.addingTimeInterval(60),
              "the second failure waits a minute")
        ledger.noteContent(name: "A", hash: "h1")
        check(ledger.queue[0].attempts == 2, "a rescan keeps the backoff")
        check(SyncLedger.backoff(attempts: 30) == 6 * 60 * 60, "backoff caps at 6 hours")
        ledger.completeUpload("A", itemID: "ID-A", hash: "h1", version: 1)
        check(ledger.isSynced("A") && ledger.queue.isEmpty, "an upload marks it synced")
        check(!ledger.noteContent(name: "A", hash: "h1"), "unchanged content isn't sent again")
        check(ledger.noteContent(name: "A", hash: "h2"), "changed content is sent again")
        ledger.noteDeleted(["A"])
        check(ledger.queue.count == 1 && ledger.queue[0].operation == .delete, "a delete replaces a pending upload")
        ledger.completeDelete("A")
        check(ledger.entries["A"] == nil && ledger.queue.isEmpty, "a delete forgets the dictation")
        ledger.noteContent(name: "N", hash: "h")
        ledger.noteDeleted(["N"])
        check(ledger.queue.isEmpty, "deleting a never-uploaded dictation just cancels its upload")

        // A delete while the first upload is on the wire: the upload may land,
        // so the delete stays queued and runs after it (review fix).
        var flight = SyncLedger()
        flight.noteContent(name: "F", hash: "hf")
        flight.beginUpload("F")
        flight.noteDeleted(["F"])
        check(flight.queue.map(\.operation) == [.delete], "a delete during an in-flight upload is kept")
        flight.completeUpload("F", itemID: "ID-F", hash: "hf", version: 1)
        check(flight.nextJob(now: now)?.operation == .delete && flight.entries["F"]?.itemID == "ID-F",
              "after the upload lands, the delete runs against its item")
        flight.applyScan(present: [:])
        check(flight.queue.map(\.name) == ["F"] && !flight.knownRemote.contains("ID-F"),
              "the scan keeps that delete instead of forgetting the item")
        flight.completeDelete("F")
        check(flight.entries.isEmpty && flight.queue.isEmpty, "then it is deleted from the server")
        var failedFlight = SyncLedger()
        failedFlight.noteContent(name: "G", hash: "hg")
        failedFlight.beginUpload("G")
        failedFlight.noteDeleted(["G"])
        failedFlight.fail("G", operation: .upload, now: now)
        check(failedFlight.uploading == nil && failedFlight.nextJob(now: now)?.operation == .delete,
              "a failed upload leaves the delete ready (it may have reached the server)")
        var idle = SyncLedger()
        idle.noteContent(name: "H", hash: "hh")
        idle.beginUpload("H")
        idle.completeUpload("H", itemID: "ID-H", hash: "hh", version: 1)
        idle.noteContent(name: "I", hash: "hi")
        idle.noteDeleted(["I"])
        check(idle.uploading == nil && idle.queue.isEmpty, "with nothing in flight, a never-uploaded delete still just cancels")
        let flightJSON = try JSONEncoder().encode(flight)
        check(!(String(data: flightJSON, encoding: .utf8) ?? "").contains("uploading"), "the in-flight marker isn't saved")

        // Deletes made while Sync is off survive a scan and reach the server later.
        var offLedger = SyncLedger()
        offLedger.completeUpload("D", itemID: "ID-D", hash: "h", version: 1)
        offLedger.completeUpload("R", itemID: "ID-R", hash: "h", version: 1)
        offLedger.completeUpload("K", itemID: "ID-K", hash: "h", version: 1)
        offLedger.noteDeleted(["D"])                 // user deleted D while off
        offLedger.applyScan(present: ["K": "h"])    // R was removed by retention
        check(offLedger.queue.map(\.name) == ["D"] && offLedger.entries["D"] != nil,
              "an explicit delete made while off is still queued after a scan")
        check(offLedger.entries["R"] == nil && !offLedger.queue.contains { $0.name == "R" },
              "a retention removal is forgotten, never deleted from the server")
        check(offLedger.knownRemote.contains("ID-R"), "and restore won't bring it back")
        check(offLedger.knownItemIDs == ["ID-D", "ID-K", "ID-R"], "known ids cover entries and skipped remotes")
        offLedger.applyScan(present: ["K": "h2", "NEW": "n"])
        check(Set(offLedger.queue.map(\.name)) == ["D", "K", "NEW"], "a scan queues edits and new dictations")
        offLedger.applyScan(present: ["K": "h2"])
        check(!offLedger.queue.contains { $0.name == "NEW" }, "an upload for a dictation that vanished is dropped")

        // Ledger file round trip, and an older/partial file still loads.
        offLedger.cursor = 41
        offLedger.historySignature = "3|2026|99"
        let reloaded = try JSONDecoder().decode(SyncLedger.self, from: JSONEncoder().encode(offLedger))
        check(reloaded == offLedger, "ledger round trips")
        let partial = try JSONDecoder().decode(SyncLedger.self, from: Data(#"{"cursor":7}"#.utf8))
        check(partial.cursor == 7 && partial.entries.isEmpty && partial.historySignature == nil,
              "a ledger missing fields still loads")
        var restoredLedger = reloaded
        restoredLedger.recordRestored(name: "X", itemID: "ID-X", hash: "hx", version: 3)
        check(restoredLedger.isSynced("X", hash: "hx") && restoredLedger.historySignature == nil,
              "a restored dictation counts as synced and forces a rescan")

        // Restore decisions.
        check(SyncRestore.decide(payload, existingIDs: []) == .write, "a new dictation is written")
        check(SyncRestore.decide(payload, existingIDs: [dictationID]) == .alreadyHere, "one already here is not")
        let badID = RhinoDictationPayload(id: "../etc", text: "x", startedAt: now, durationSec: 1, app: nil, model: nil)
        check(SyncRestore.decide(badID, existingIDs: []) == .unsafe, "a non-UUID id is refused")
        check(SyncRestore.decide(payload, existingIDs: [], saveHistory: false) == .historyOff,
              "with Save transcription history off nothing is written")
        check(SyncRestore.decide(payload, existingIDs: [dictationID], saveHistory: false) == .alreadyHere,
              "history off: one already here is still just here")

        // Key check before every pass.
        check(SyncKeyCheck.decide(envelopeFingerprint: "a", localFingerprint: "a") == .current, "same envelope: keep syncing")
        check(SyncKeyCheck.decide(envelopeFingerprint: "b", localFingerprint: "a") == .replaced, "new envelope: ask for the new key")
        check(SyncKeyCheck.decide(envelopeFingerprint: nil, localFingerprint: "a") == .missing,
              "no envelope (Start over in progress elsewhere): wait, don't create one")
        var meeting = payload
        meeting.kind = "meeting"
        check(SyncRestore.decide(meeting, existingIDs: []) == .unsafe, "a non-dictation item is refused")

        // Cursor: only advances past handled items.
        check(SyncCursor.advance(from: 5, outcomes: [(6, .handled), (7, .handled)]) == 7, "cursor advances past handled items")
        check(SyncCursor.advance(from: 5, outcomes: [(6, .handled), (7, .retryLater), (8, .handled)]) == 6,
              "cursor stops before an item that failed to fetch")
        check(SyncCursor.advance(from: 5, outcomes: []) == 5, "an empty page leaves the cursor")

        if failed {
            print("sync: FAILED")
            exit(1)
        }
        print("sync: all checks passed")
    }
}
