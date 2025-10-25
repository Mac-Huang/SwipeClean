import Foundation
import Photos
import Combine
#if DEBUG
import OSLog
#endif

struct DebugOptions: Equatable {
    var simulateLimitedAccess: Bool = false
    var simulateICloudPlaceholders: Bool = false
    var simulateLargeLibrary: Bool = false
}

@MainActor
final class AppEnvironment: ObservableObject {
    @Published private(set) var authorizationStatus: PHAuthorizationStatus
    @Published private(set) var preferences: UserPreferences
    @Published private(set) var stats: UserStats
    @Published private(set) var deleteQueue: [DeleteQueueItem] = []
    @Published var showLimitedLibraryPrompt: Bool = false
    @Published var availableMonths: [AssetMonth] = []
    @Published var debugOptions = DebugOptions()

    let photoLibrary: PhotoLibraryRepositoryProtocol
    let nowProvider: NowProvider
#if DEBUG
    private let logger = Logger(subsystem: "ai.xuming.swpi", category: "Environment")
#endif

    private let deleteQueueStore: DeleteQueueStore
    private let preferencesStore: UserPreferencesStore
    private let statsStore: UserStatsStore
    private var baselineAuthorizationStatus: PHAuthorizationStatus

    init(photoLibrary: PhotoLibraryRepositoryProtocol? = nil,
         deleteQueueStore: DeleteQueueStore? = nil,
         preferencesStore: UserPreferencesStore? = nil,
         statsStore: UserStatsStore? = nil,
         nowProvider: NowProvider? = nil,
         factoryReset: Bool = false) {
        self.photoLibrary = photoLibrary ?? PhotoLibraryRepository()
        self.deleteQueueStore = deleteQueueStore ?? DeleteQueueStore()
        self.preferencesStore = preferencesStore ?? UserPreferencesStore()
        self.statsStore = statsStore ?? UserStatsStore()
        self.nowProvider = nowProvider ?? SystemNow.shared
        let initialStatus = self.photoLibrary.authorizationStatus()
        self.authorizationStatus = initialStatus
        self.preferences = UserPreferences()
        self.stats = UserStats()
        self.baselineAuthorizationStatus = initialStatus

#if DEBUG
        self.logger.log("Environment initialized. status=\(initialStatus.rawValue, privacy: .public) factoryReset=\(factoryReset)")
#endif
        Task { [weak self] in
            guard let self else { return }
            if factoryReset {
#if DEBUG
                self.logger.log("Factory reset requested; clearing persistent stores")
#endif
                await self.resetPersistentStores()
            }
            await self.bootstrap()
        }
    }

    var currentDate: Date { nowProvider.now }

    func requestAuthorization() async {
        let status = await photoLibrary.requestAuthorization()
        authorizationStatus = status
        showLimitedLibraryPrompt = status == .limited
        baselineAuthorizationStatus = status
        await refreshMonths()
#if DEBUG
        self.logger.log("Authorization request completed with status \(status.rawValue, privacy: .public)")
#endif
    }

    func refreshMonths() async {
        self.availableMonths = await photoLibrary.availableMonths()
#if DEBUG
        self.logger.log("Available months refreshed count=\(self.availableMonths.count)")
#endif
    }

    func updatePreferences(_ update: (inout UserPreferences) -> Void) async {
        var current = self.preferences
        update(&current)
        self.preferences = current
        await preferencesStore.save(current)
#if DEBUG
        self.logger.log("Preferences updated")
#endif
    }

    func toggleDuplicatesMode(enabled: Bool) async {
        await updatePreferences { prefs in
            prefs.duplicatesModeEnabled = enabled
        }
    }

    func refreshQueue() async {
        self.deleteQueue = await deleteQueueStore.snapshot()
#if DEBUG
        self.logger.log("Delete queue refreshed count=\(self.deleteQueue.count)")
#endif
    }

    @discardableResult
    func toggleQueued(identifier: String) async -> Bool {
        let isQueued = await deleteQueueStore.toggle(id: identifier)
        self.deleteQueue = await deleteQueueStore.snapshot()
#if DEBUG
        self.logger.log("Toggled queue identifier=\(identifier, privacy: .public) queued=\(isQueued)")
#endif
        return isQueued
    }

    func removeFromQueue(identifier: String) async {
        await deleteQueueStore.remove(id: identifier)
        self.deleteQueue = await deleteQueueStore.snapshot()
    }

    func removeFromQueue(identifiers: [String]) async {
        await deleteQueueStore.remove(ids: identifiers)
        self.deleteQueue = await deleteQueueStore.snapshot()
    }

    func clearQueue() async {
        await deleteQueueStore.clear()
        self.deleteQueue = []
    }

    func containsInQueue(_ identifier: String) async -> Bool {
        await deleteQueueStore.contains(id: identifier)
    }

    func recordDeletion(summary: AssetDeletionSummary) async {
        self.stats = await statsStore.recordDeletion(count: summary.count, bytes: summary.totalBytes)
        self.deleteQueue = await deleteQueueStore.snapshot()
#if DEBUG
        self.logger.log("Recorded deletion count=\(summary.count) bytes=\(summary.totalBytes)")
#endif
    }

    private func bootstrap() async {
        self.preferences = await preferencesStore.load()
        self.stats = await statsStore.load()
        self.deleteQueue = await deleteQueueStore.snapshot()
        await refreshMonths()
        self.baselineAuthorizationStatus = authorizationStatus
    }

    func simulateLimitedAccess(_ enabled: Bool) {
        debugOptions.simulateLimitedAccess = enabled
        if enabled {
            authorizationStatus = .limited
            showLimitedLibraryPrompt = true
        } else {
            authorizationStatus = baselineAuthorizationStatus
            showLimitedLibraryPrompt = authorizationStatus == .limited
        }
    }

    func simulateICloudPlaceholders(_ enabled: Bool) {
        debugOptions.simulateICloudPlaceholders = enabled
    }

    func simulateLargeLibrary(_ enabled: Bool) {
        debugOptions.simulateLargeLibrary = enabled
    }

    private func resetPersistentStores() async {
        await deleteQueueStore.reset()
        await preferencesStore.reset()
        await statsStore.reset()
        self.preferences = UserPreferences()
        self.stats = UserStats()
        self.deleteQueue = []
#if DEBUG
        self.logger.log("Persistent stores cleared")
#endif
    }
}
