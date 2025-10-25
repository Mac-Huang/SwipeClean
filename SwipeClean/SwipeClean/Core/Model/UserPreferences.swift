import Foundation

enum AutoAdvanceSpeed: String, CaseIterable, Identifiable, Codable {
    case off
    case slow
    case medium
    case fast

    var id: String { rawValue }

    var interval: Double {
        switch self {
        case .off: return 0
        case .slow: return 0.65
        case .medium: return 0.35
        case .fast: return 0.2
        }
    }

    var localizedTitleKey: String {
        switch self {
        case .off: return "auto_advance_off"
        case .slow: return "auto_advance_slow"
        case .medium: return "auto_advance_medium"
        case .fast: return "auto_advance_fast"
        }
    }
}

struct UserPreferences: Codable, Equatable {
    var mediaFilter: AssetMediaFilter
    var includeScreenshots: Bool
    var includeFavoritesInDeck: Bool
    var hapticsEnabled: Bool
    var soundEnabled: Bool
    var duplicatesModeEnabled: Bool
    var bigFilesHelperEnabled: Bool
    var duplicateSimilarityThreshold: Double
    var autoAdvanceSpeed: AutoAdvanceSpeed
    var defaultAlbumIdentifier: String?

    init(mediaFilter: AssetMediaFilter = .photos,
         includeScreenshots: Bool = true,
         includeFavoritesInDeck: Bool = true,
         hapticsEnabled: Bool = true,
         soundEnabled: Bool = false,
         duplicatesModeEnabled: Bool = true,
         bigFilesHelperEnabled: Bool = true,
         duplicateSimilarityThreshold: Double = 0.12,
         autoAdvanceSpeed: AutoAdvanceSpeed = .off,
         defaultAlbumIdentifier: String? = nil) {
        self.mediaFilter = mediaFilter
        self.includeScreenshots = includeScreenshots
        self.includeFavoritesInDeck = includeFavoritesInDeck
        self.hapticsEnabled = hapticsEnabled
        self.soundEnabled = soundEnabled
        self.duplicatesModeEnabled = duplicatesModeEnabled
        self.bigFilesHelperEnabled = bigFilesHelperEnabled
        self.duplicateSimilarityThreshold = duplicateSimilarityThreshold
        self.autoAdvanceSpeed = autoAdvanceSpeed
        self.defaultAlbumIdentifier = defaultAlbumIdentifier
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mediaFilter = try container.decodeIfPresent(AssetMediaFilter.self, forKey: .mediaFilter) ?? .photos
        includeScreenshots = try container.decodeIfPresent(Bool.self, forKey: .includeScreenshots) ?? true
        includeFavoritesInDeck = try container.decodeIfPresent(Bool.self, forKey: .includeFavoritesInDeck) ?? true
        hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? false
        duplicatesModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .duplicatesModeEnabled) ?? true
        bigFilesHelperEnabled = try container.decodeIfPresent(Bool.self, forKey: .bigFilesHelperEnabled) ?? true
        duplicateSimilarityThreshold = try container.decodeIfPresent(Double.self, forKey: .duplicateSimilarityThreshold) ?? 0.12
        autoAdvanceSpeed = try container.decodeIfPresent(AutoAdvanceSpeed.self, forKey: .autoAdvanceSpeed) ?? .off
        defaultAlbumIdentifier = try container.decodeIfPresent(String.self, forKey: .defaultAlbumIdentifier)
    }
}

struct UserStats: Codable, Equatable {
    var lifetimeDeletedCount: Int = 0
    var lifetimeReclaimedBytes: Int64 = 0
}
