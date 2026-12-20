import Foundation
import SwiftData
import CoreData
import CloudKit
import Observation

/// iCloud sync state. SwiftData mirrors the store to the user's private CloudKit database when the
/// build carries an iCloud container; this watches CloudKit's own setup, import and export events so
/// Settings can show what's really happening (signed out, last sync, or the error CloudKit gave).
@MainActor @Observable
final class SyncCenter {
    static let shared = SyncCenter()

    enum Mode: Equatable {
        case off                  // this build has no iCloud container
        case on
        case failed(String)       // the synced store couldn't open; running on the device-only store
    }

    enum Account: Equatable { case unknown, available, noAccount, restricted, temporarilyUnavailable }

    var mode: Mode = .off
    var account: Account = .unknown
    var lastSync: Date?
    var lastError: String?
    var busy = false
    /// True once the first import from iCloud has finished (or there's nothing to wait for).
    var firstImportDone = false

    /// The container ID from Info.plist, or nil when this build syncs nothing.
    nonisolated static var containerID: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "BudgetSyncContainer") as? String,
              value.hasPrefix("iCloud.") else { return nil }
        return value
    }

    private var observers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return }
        if mode != .on { firstImportDone = true; return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                            object: nil, queue: .main) { note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else { return }
            let type = event.type, ended = event.endDate, ok = event.succeeded
            let message = event.error.map(SyncCenter.describe)
            MainActor.assumeIsolated { self.handle(type: type, ended: ended, succeeded: ok, error: message) }
        })
        observers.append(center.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { _ in
            Task { @MainActor in await self.refreshAccount() }
        })
        Task { await refreshAccount() }
        // Don't hold a new device's welcome screen forever if iCloud is slow or offline.
        Task {
            try? await Task.sleep(for: .seconds(20))
            self.firstImportDone = true
        }
    }

    private func handle(type: NSPersistentCloudKitContainer.EventType, ended: Date?, succeeded: Bool, error: String?) {
        guard let ended else { busy = true; return }
        busy = false
        if succeeded {
            lastSync = ended
            lastError = nil
            if type == .import { firstImportDone = true }
        } else if let error {
            lastError = error
            if type != .export { firstImportDone = true }
        }
    }

    func refreshAccount() async {
        guard mode == .on, let id = Self.containerID else { return }
        let status = try? await CKContainer(identifier: id).accountStatus()
        switch status {
        case .available: account = .available
        case .noAccount: account = .noAccount; firstImportDone = true
        case .restricted: account = .restricted; firstImportDone = true
        case .temporarilyUnavailable: account = .temporarilyUnavailable
        default: account = .unknown
        }
    }

    nonisolated static func describe(_ error: Error) -> String {
        let ns = error as NSError
        if let ck = error as? CKError {
            switch ck.code {
            case .notAuthenticated: return "Not signed in to iCloud"
            case .quotaExceeded: return "Your iCloud storage is full"
            case .networkUnavailable, .networkFailure: return "No internet connection"
            case .partialFailure:
                if let first = (ck.partialErrorsByItemID?.values.first) { return describe(first) }
            default: break
            }
            return "iCloud: \(ck.localizedDescription) (CKError \(ck.code.rawValue))"
        }
        return "\(ns.localizedDescription) (\(ns.domain) \(ns.code))"
    }

    /// One plain line for Settings.
    var summary: String {
        switch mode {
        case .off:
            return "iCloud sync isn't switched on in this build yet, so your budget stays on this device."
        case .failed(let why):
            return "iCloud sync couldn't start, so your budget is only on this device for now. \(why)"
        case .on:
            switch account {
            case .noAccount: return "Sign in to iCloud in Settings on this device to sync your budget."
            case .restricted: return "iCloud is restricted on this device, so your budget can't sync."
            case .temporarilyUnavailable: return "iCloud is temporarily unavailable. Budget will sync when it's back."
            default: break
            }
            if let lastError { return lastError }
            if busy { return "Syncing…" }
            if let lastSync { return "Synced \(lastSync.formatted(.relative(presentation: .named)))" }
            return "Waiting for iCloud…"
        }
    }

    var isHealthy: Bool { mode == .on && account != .noAccount && lastError == nil }
}

enum BudgetStore {
    static let schema = Schema([
        Profile.self, BudgetCategory.self, Expense.self,
        SavingsGoal.self, Deposit.self, NoSpendDay.self, IncomeSource.self, Income.self,
    ])

    /// Opens the store: synced through iCloud when this build has a container, else on the device.
    /// If the synced store can't open, the same file opens without sync so nothing is lost.
    @MainActor static func open(inMemory: Bool) -> ModelContainer {
        let sync = SyncCenter.shared
        if inMemory {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            sync.mode = .off
            return try! ModelContainer(for: schema, configurations: [config])
        }
        if let id = SyncCenter.containerID {
            do {
                let config = ModelConfiguration(schema: schema, cloudKitDatabase: .private(id))
                let container = try ModelContainer(for: schema, configurations: [config])
                sync.mode = .on
                return container
            } catch {
                sync.mode = .failed(SyncCenter.describe(error))
            }
        } else {
            sync.mode = .off
        }
        do {
            let config = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Couldn't open the Budget store: \(error)")
        }
    }
}
