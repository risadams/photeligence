import CloudKit
import Foundation

/// Carries parcels between the owner's devices through the private part of their own iCloud account.
public actor Courier: CKSyncEngineDelegate {
    public enum Status: Sendable, Equatable {
        case off
        case working
        case upToDate(Date)
        case noAccount
        case full
        /// Something that should pass, like being offline. iCloud tries again by itself.
        case waiting
        /// Sharing stopped, because the account changed or its data was deleted in iCloud's settings.
        case stopped
    }

    public enum News: Sendable {
        case arrived
        case status(Status)
    }

    static let recordType = "Parcel"
    static let zone = CKRecordZone.ID(zoneName: "Photeligence")

    /// What's happening, in order, for one listener.
    ///
    /// A stream and not a callback, because of a rule in CloudKit: it stops the app if anything asks for changes while
    /// the engine is still reporting some. A callback runs inside that report, and so does any `Task` it starts.
    public nonisolated let news: AsyncStream<News>

    private let newsroom: AsyncStream<News>.Continuation
    private let mailbox: Mailbox
    private let container: CKContainer
    private var engine: CKSyncEngine?
    /// A send that failed. A later check that works mustn't cover it up.
    private var trouble: Status?

    /// - Parameter container: Must be listed in the app's entitlements. CloudKit stops the app if it isn't.
    public init(container: String, mailbox: Mailbox) {
        self.container = CKContainer(identifier: container)
        self.mailbox = mailbox
        (news, newsroom) = AsyncStream.makeStream()
    }

    private func tell(_ news: News) { newsroom.yield(news) }

    /// Safe to call each time the app comes forward.
    public func start() async {
        guard engine == nil else { return await check() }
        switch try? await container.accountStatus() {
        case .available: break
        case .noAccount, .restricted: return tell(.status(.noAccount))
        default: return tell(.status(.waiting))
        }
        guard engine == nil else { return }
        let saved = await mailbox.syncState().flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        guard engine == nil else { return }
        let engine = CKSyncEngine(.init(database: container.privateCloudDatabase, stateSerialization: saved, delegate: self))
        self.engine = engine
        if saved == nil { engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zone))]) }
        await sendWaiting()
        await check()
    }

    public func stop() {
        engine = nil
        tell(.status(.off))
    }

    /// Queues whatever is in the outbox. The outbox is the truth, so a send lost in a crash is picked up again.
    public func sendWaiting() async {
        guard let engine else { return }
        let waiting = await mailbox.waitingToSend().map { CKSyncEngine.PendingRecordZoneChange.saveRecord(.init(recordName: $0, zoneID: Self.zone)) }
        let queued = Set(engine.state.pendingRecordZoneChanges)
        engine.state.add(pendingRecordZoneChanges: waiting.filter { !queued.contains($0) })
    }

    /// Looks for new parcels now.
    public func check() async {
        guard let engine else { return }
        do {
            try await engine.fetchChanges()
        } catch {
            tell(.status(.waiting))
        }
    }

    // MARK: CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // A late event from an engine that was stopped mustn't bring anything back.
        guard syncEngine === engine else { return }
        switch event {
        case .stateUpdate(let update):
            if let data = try? JSONEncoder().encode(update.stateSerialization) { try? await mailbox.saveSyncState(data) }

        case .accountChange(let change):
            switch change.changeType {
            case .signIn: break
            case .signOut, .switchAccounts: await halt()
            @unknown default: await halt()
            }

        case .fetchedDatabaseChanges(let changes):
            // The owner deleted the app's data in iCloud's settings. Uploading it all again would undo that.
            if changes.deletions.contains(where: { $0.zoneID == Self.zone }) { await halt() }

        case .fetchedRecordZoneChanges(let changes):
            var arrived = false
            for record in changes.modifications.map(\.record) where record.recordType == Self.recordType {
                guard let file = (record["contents"] as? CKAsset)?.fileURL else { continue }
                do {
                    try await mailbox.receive(file, id: record.recordID.recordName)
                    arrived = true
                } catch {
                    tell(.status(.waiting))
                }
            }
            if arrived { tell(.arrived) }

        case .sentRecordZoneChanges(let sent):
            if !sent.savedRecords.isEmpty { trouble = nil }
            for record in sent.savedRecords { await mailbox.sent(record.recordID.recordName) }
            for failure in sent.failedRecordSaves { await handle(failure.error, for: failure.record.recordID, syncEngine) }

        case .sentDatabaseChanges(let sent):
            if let failure = sent.failedZoneSaves.first { report(failure.error) }

        case .willFetchChanges, .willSendChanges:
            tell(.status(.working))

        case .didFetchChanges, .didSendChanges:
            tell(.status(trouble ?? .upToDate(.now)))

        case .willFetchRecordZoneChanges, .didFetchRecordZoneChanges: break
        @unknown default: break
        }
    }

    public func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard syncEngine === engine else { return nil }
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { [mailbox] id in
            guard let file = await mailbox.fileToSend(id.recordName) else {
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(id)])
                return nil
            }
            let record = CKRecord(recordType: Self.recordType, recordID: id)
            // iCloud encrypts files like this one by default.
            record["contents"] = CKAsset(fileURL: file)
            return record
        }
    }

    private func handle(_ error: CKError, for id: CKRecord.ID, _ engine: CKSyncEngine) async {
        switch error.code {
        case .serverRecordChanged:
            // Already there, from a send whose answer got lost. Parcels never change, so that's fine.
            await mailbox.sent(id.recordName)
        case .zoneNotFound:
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zone))])
            engine.state.add(pendingRecordZoneChanges: [.saveRecord(id)])
        case .userDeletedZone:
            await halt()
        default:
            // The engine tries again by itself for network trouble. Anything else is sent again next launch.
            report(error)
        }
    }

    private func report(_ error: CKError) {
        trouble = error.code == .quotaExceeded ? .full : .waiting
        tell(.status(trouble!))
    }

    private func halt() async {
        engine = nil
        await mailbox.forget()
        tell(.status(.stopped))
    }
}
