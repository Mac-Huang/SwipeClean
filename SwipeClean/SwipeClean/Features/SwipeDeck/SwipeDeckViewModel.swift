import Foundation
import Photos
import SwiftUI
import Combine
#if DEBUG
import OSLog
#endif

@MainActor
final class SwipeDeckViewModel: ObservableObject {
    @Published private(set) var assets: [PHAsset] = []
    @Published private(set) var currentIndex: Int = 0
    @Published private(set) var isLoading = false
    @Published var isFullscreen = false
    @Published var isDuplicateModeEnabled = false
    @Published var errorMessage: String?
    @Published var filter: AssetFetchFilter
    @Published private(set) var lastAction: DeckAction?

    private let environment: AppEnvironment
    private var preheatedRange: Range<Int>?
    private var loadTask: Task<Void, Never>?
    private var loadToken = UUID()
    private var lastActionIndex: Int?
#if DEBUG
    private let logger = Logger(subsystem: "ai.xuming.swpi", category: "SwipeDeck")
#endif

    enum DeckAction {
        case queued(id: String)
        case favorite(id: String, previousValue: Bool)

        var undoDescription: String {
            switch self {
            case .queued:
                return String(localized: "undo_queued_message")
            case .favorite:
                return String(localized: "undo_favorited_message")
            }
        }
    }

    init(environment: AppEnvironment) {
        self.environment = environment
        self.filter = AssetFetchFilter(month: nil,
                                       mediaFilter: environment.preferences.mediaFilter,
                                       includeScreenshots: environment.preferences.includeScreenshots,
                                       includeFavorites: environment.preferences.includeFavoritesInDeck)
    }

    var currentAsset: PHAsset? {
        guard assets.indices.contains(currentIndex) else { return nil }
        return assets[currentIndex]
    }

    func loadDeck(resetIndex: Bool = true) async {
#if DEBUG
        logger.debug("loadDeck(resetIndex: \(resetIndex, privacy: .public))")
#endif
        loadTask?.cancel()
        let token = UUID()
        loadToken = token
        let task = Task<Void, Never> { [weak self] in
            guard let self else { return }
            await self.performLoad(resetIndex: resetIndex, token: token)
        }
        loadTask = task
        await task.value
        if loadToken == token {
            loadTask = nil
        }
#if DEBUG
        logger.debug("loadDeck finished")
#endif
    }

    func move(to index: Int) async {
        guard assets.indices.contains(index) else { return }
        let previous = currentIndex
        currentIndex = index
        await updatePrefetch(from: previous, to: index)
        isFullscreen = false
    }

    func navigateNext() async {
        guard !assets.isEmpty else { return }
        let nextIndex = min(currentIndex + 1, assets.count - 1)
        await move(to: nextIndex)
        playSelectionHaptic()
    }

    func navigatePrev() async {
        guard !assets.isEmpty else { return }
        let previousIndex = max(currentIndex - 1, 0)
        await move(to: previousIndex)
        playSelectionHaptic()
    }

    func select(month: AssetMonth?) async {
        filter.month = month
        await loadDeck()
    }

    @discardableResult
    func queueDeleteCurrent() async -> DeckAction? {
        guard let asset = currentAsset else { return nil }
#if DEBUG
        logger.debug("queueDeleteCurrent attempt id=\(asset.localIdentifier, privacy: .public)")
#endif
        lastAction = nil
        lastActionIndex = nil
        let identifier = asset.localIdentifier
        let alreadyQueued = await environment.containsInQueue(identifier)
        guard !alreadyQueued else {
#if DEBUG
        logger.debug("queueDeleteCurrent skipped id=\(identifier, privacy: .public) already queued")
#endif
            await navigateNext()
            return nil
        }
        let queued = await environment.toggleQueued(identifier: identifier)
        guard queued else { return nil }
#if DEBUG
        logger.debug("queueDeleteCurrent queued id=\(identifier, privacy: .public)")
#endif
        playSuccessHaptic()
        lastActionIndex = currentIndex
        let action: DeckAction = .queued(id: identifier)
        lastAction = action
        await navigateNext()
        return action
    }

    @discardableResult
    func favoriteCurrent() async -> DeckAction? {
        guard let asset = currentAsset else { return nil }
        lastAction = nil
        lastActionIndex = nil
        if !environment.preferences.includeFavoritesInDeck {
            await navigateNext()
            return nil
        }
        let identifier = asset.localIdentifier
        let previousValue = asset.isFavorite
        do {
            try await environment.photoLibrary.toggleFavorite(for: [identifier], isFavorite: true)
            playSuccessHaptic()
            lastActionIndex = currentIndex
            let action: DeckAction = .favorite(id: identifier, previousValue: previousValue)
            lastAction = action
            await navigateNext()
            return action
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func undoLastAction() async {
        guard let action = lastAction else { return }
        switch action {
        case .queued(let id):
            await environment.removeFromQueue(identifier: id)
        case .favorite(let id, let previous):
            do {
                try await environment.photoLibrary.toggleFavorite(for: [id], isFavorite: previous)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        if let index = lastActionIndex {
            let clamped = min(max(index, 0), max(assets.count - 1, 0))
            await move(to: clamped)
        }
        lastActionIndex = nil
        lastAction = nil
        playSelectionHaptic()
    }

    func updateFromPreferences(_ preferences: UserPreferences) async {
#if DEBUG
        logger.debug("updateFromPreferences()")
#endif
        filter.mediaFilter = preferences.mediaFilter
        filter.includeScreenshots = preferences.includeScreenshots
        filter.includeFavorites = preferences.includeFavoritesInDeck
        isDuplicateModeEnabled = preferences.duplicatesModeEnabled
        await loadDeck(resetIndex: false)
    }

    private func playSelectionHaptic() {
        if environment.preferences.hapticsEnabled {
            Haptics.playSelection(enabled: true)
        }
    }

    private func playSuccessHaptic() {
        if environment.preferences.hapticsEnabled {
            Haptics.playSuccess(enabled: true)
        }
    }

    private func preheatAroundCurrent() async {
        guard !assets.isEmpty, let asset = currentAsset else { return }
        let range = preheatRange(for: currentIndex)
        let assetsToPreheat = Array(assets[range])
        let targetSize = CGSize(width: 800, height: 800)
        environment.photoLibrary.preheat(assets: assetsToPreheat, targetSize: targetSize)
        preheatedRange = range
        environment.photoLibrary.preheat(assets: [asset], targetSize: targetSize)
    }

    private func updatePrefetch(from previousIndex: Int, to newIndex: Int) async {
        guard !assets.isEmpty else { return }
        let oldRange = preheatedRange ?? preheatRange(for: previousIndex)
        let newRange = preheatRange(for: newIndex)
        guard oldRange != newRange else { return }
        let targetSize = CGSize(width: 800, height: 800)
        let oldAssets = Array(assets[oldRange])
        environment.photoLibrary.stopPreheating(assets: oldAssets, targetSize: targetSize)
        let newAssets = Array(assets[newRange])
        environment.photoLibrary.preheat(assets: newAssets, targetSize: targetSize)
        preheatedRange = newRange
    }

    private func preheatRange(for index: Int) -> Range<Int> {
        guard !assets.isEmpty else { return 0..<0 }
        let window = 20
        let lowerBound = max(index - window, 0)
        let upperBound = min(index + window, assets.count - 1)
        return lowerBound..<(upperBound + 1)
    }

    private func performLoad(resetIndex: Bool, token: UUID) async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        defer {
            Task { [weak self] in
                guard let self else { return }
                await MainActor.run {
                    if self.loadToken == token {
                        self.isLoading = false
                    }
                }
            }
        }

        let requestedFilter = self.filter
        let fetchedAssets = await environment.photoLibrary.fetchAssets(filter: requestedFilter)
        guard !Task.isCancelled else { return }
        await environment.refreshQueue()
        guard !Task.isCancelled, loadToken == token else { return }

        await MainActor.run {
            self.assets = fetchedAssets
            if resetIndex {
                self.currentIndex = 0
            } else {
                self.currentIndex = min(self.currentIndex, max(fetchedAssets.count - 1, 0))
            }
            self.isDuplicateModeEnabled = self.environment.preferences.duplicatesModeEnabled
        }

        guard !Task.isCancelled else { return }
#if DEBUG
        logger.debug("performLoad completed with assets=\(self.assets.count, privacy: .public)")
#endif
        await preheatAroundCurrent()
    }

    deinit {
        loadTask?.cancel()
    }
}
