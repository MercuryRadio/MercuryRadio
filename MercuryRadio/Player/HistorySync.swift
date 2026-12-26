import CloudKit
import CryptoKit
import Foundation

/// Metadata only: never contains credentials, songs, stream URLs, or a queue.
nonisolated struct SyncedStationSelection: Codable, Equatable, Sendable {
    let stationToken: String
    let selectedAt: Date
    let shouldAutoplay: Bool
    var changeID = UUID()
    static func newest(_ first: Self?, _ second: Self?) -> Self? {
        guard let first else { return second }
        guard let second else { return first }
        if first.selectedAt != second.selectedAt { return first.selectedAt > second.selectedAt ? first : second }
        return first.changeID.uuidString > second.changeID.uuidString ? first : second
    }
}

@MainActor
protocol HistorySyncing: AnyObject {
    func synchronize(account: String, entries: [RadioSession.PlaybackEntry]) async throws -> [RadioSession.PlaybackEntry]
    func synchronizeStation(account: String, selection: SyncedStationSelection?) async throws -> SyncedStationSelection?
}
extension HistorySyncing {
    func synchronizeStation(account: String, selection: SyncedStationSelection?) async throws -> SyncedStationSelection? { selection }
}

/// Created lazily, only after this device's user opts in. No public database,
/// credentials, stream URLs, or playback checkpoints are uploaded. Last-station
/// selection/playing intent is exchanged separately as metadata only.
@MainActor
final class CloudHistorySync: HistorySyncing {
    static let containerIdentifier = "iCloud.app.mercuryradio.MercuryRadio"
    private lazy var container = CKContainer(identifier: Self.containerIdentifier)

    func synchronize(account: String, entries: [RadioSession.PlaybackEntry]) async throws -> [RadioSession.PlaybackEntry] {
        guard try await container.accountStatus() == .available else { throw SyncError.noAccount }
        try Task.checkCancellation()
        let appleAccount = try await container.userRecordID()
        let database = container.privateCloudDatabase
        let accountKey = SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
        let zoneID = CKRecordZone.ID(zoneName: "History-\(accountKey)")
        do { _ = try await database.recordZone(for: zoneID) }
        catch let error as CKError where error.code == .zoneNotFound {
            try Task.checkCancellation()
            _ = try await database.save(CKRecordZone(zoneID: zoneID))
        }

        // A full zone read avoids query indexes and stale cursors after an Apple
        // account change. Each zone is pruned to the same 500-entry history limit.
        var records: [CKRecord.ID: CKRecord] = [:]
        var token: CKServerChangeToken?
        var more = true
        while more {
            try Task.checkCancellation()
            let page = try await database.recordZoneChanges(inZoneWith: zoneID, since: token)
            for (id, result) in page.modificationResultsByID { records[id] = try result.get().record }
            for deletion in page.deletions { records.removeValue(forKey: deletion.recordID) }
            token = page.changeToken; more = page.moreComing
        }
        let decoder = JSONDecoder()
        let remote = try records.values.map { record -> RadioSession.PlaybackEntry in
            guard record.recordType == "HistoryEntry", let data = record["payload"] as? Data else { throw SyncError.invalidData }
            let entry = try decoder.decode(RadioSession.PlaybackEntry.self, from: data)
            guard record.recordID.recordName == entry.id.uuidString else { throw SyncError.invalidData }
            return entry
        }
        let merged = RadioSession.mergedHistory(entries, remote)
        let retained = Set(merged.map { $0.id.uuidString })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var saves: [CKRecord] = []
        for entry in merged {
            let id = CKRecord.ID(recordName: entry.id.uuidString, zoneID: zoneID)
            let data = try encoder.encode(entry)
            if let existing = records[id], existing["payload"] as? Data == data { continue }
            let record = records[id] ?? CKRecord(recordType: "HistoryEntry", recordID: id)
            record["payload"] = data as CKRecordValue
            saves.append(record)
        }
        let deletions = records.keys.filter { !retained.contains($0.recordName) }
        // Keep below CloudKit's operation size limit. Optimistic writes reject
        // concurrent edits; the next attempt fetches and merges them again.
        for offset in stride(from: 0, to: max(saves.count, deletions.count), by: 200) {
            try Task.checkCancellation()
            guard try await container.userRecordID() == appleAccount else { throw SyncError.accountChanged }
            try Task.checkCancellation()
            let result = try await database.modifyRecords(
                saving: Array(saves.dropFirst(offset).prefix(200)),
                deleting: Array(deletions.dropFirst(offset).prefix(200)),
                savePolicy: .ifServerRecordUnchanged, atomically: true)
            for value in result.saveResults.values { _ = try value.get() }
            for value in result.deleteResults.values { try value.get() }
        }
        try Task.checkCancellation()
        guard try await container.userRecordID() == appleAccount else { throw SyncError.accountChanged }
        return merged
    }

    func synchronizeStation(account: String, selection: SyncedStationSelection?) async throws -> SyncedStationSelection? {
        guard try await container.accountStatus() == .available else { throw SyncError.noAccount }
        let appleAccount = try await container.userRecordID()
        let database = container.privateCloudDatabase
        let key = SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
        // Separate zone keeps older apps' history pruning from deleting this state.
        let zoneID = CKRecordZone.ID(zoneName: "LastStation-\(key)")
        do { _ = try await database.recordZone(for: zoneID) }
        catch let error as CKError where error.code == .zoneNotFound {
            try Task.checkCancellation()
            _ = try await database.save(CKRecordZone(zoneID: zoneID))
        }
        let id = CKRecord.ID(recordName: "selection", zoneID: zoneID)
        for _ in 0..<3 {
            try Task.checkCancellation()
            let existing: CKRecord?
            do { existing = try await database.record(for: id) }
            catch let error as CKError where error.code == .unknownItem { existing = nil }
            let remote: SyncedStationSelection?
            if let existing {
                guard let data = existing["payload"] as? Data else { throw SyncError.invalidData }
                remote = try JSONDecoder().decode(SyncedStationSelection.self, from: data)
                guard let remote, !remote.stationToken.isEmpty, remote.selectedAt.timeIntervalSince1970.isFinite else { throw SyncError.invalidData }
            } else { remote = nil }
            let winner = SyncedStationSelection.newest(selection, remote)
            try Task.checkCancellation()
            guard try await container.userRecordID() == appleAccount else { throw SyncError.accountChanged }
            guard let winner, winner != remote else { return winner }
            // Reuse the deployed record type/payload field in this distinct zone;
            // no new production CloudKit schema is needed by existing installs.
            let record = existing ?? CKRecord(recordType: "HistoryEntry", recordID: id)
            record["payload"] = try JSONEncoder().encode(winner) as CKRecordValue
            do {
                let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
                for value in result.saveResults.values { _ = try value.get() }
                try Task.checkCancellation()
                guard try await container.userRecordID() == appleAccount else { throw SyncError.accountChanged }
                return winner
            } catch let error as CKError where error.code == .serverRecordChanged || error.code == .batchRequestFailed {
                // Read again and compare timestamps; never overwrite a newer device.
                continue
            }
        }
        throw SyncError.concurrentChange
    }

    static func recoveryMessage(for error: Error) -> String {
        if let error = error as? SyncError { return error.localizedDescription }
        guard let error = error as? CKError else { return "Check your connection and try again." }
        switch error.code {
        case .notAuthenticated, .accountTemporarilyUnavailable:
            return "Check your iCloud sign-in in system settings."
        case .quotaExceeded:
            return "Free some iCloud storage, then try again."
        case .badContainer, .missingEntitlement, .permissionFailure:
            return "iCloud syncing isn’t available in this build."
        default:
            return "Try again later or use Sync Now."
        }
    }

    private enum SyncError: LocalizedError {
        case noAccount, invalidData, accountChanged, concurrentChange
        var errorDescription: String? {
            switch self {
            case .concurrentChange: "Listening activity changed on another device. Try syncing again."
            case .accountChanged: "Your iCloud account changed. Try syncing again."
            case .noAccount: "Sign in to iCloud in system settings to sync listening activity."
            case .invalidData: "The iCloud song history couldn’t be read. Your local history is safe."
            }
        }
    }
}
