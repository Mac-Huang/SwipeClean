import Foundation
import Photos

/// Identifies a month grouping for asset filtering.
struct AssetMonth: Identifiable, Hashable, Codable, Sendable {
    let year: Int
    let month: Int

    var id: String { "\(year)-\(month)" }

    var startDate: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
    }

    var endDate: Date {
        var components = DateComponents()
        components.month = 1
        let calendar = Calendar.current
        return calendar.date(byAdding: components, to: startDate) ?? startDate
    }

    var displayTitle: String {
        let calendar = Calendar.current
        guard let date = calendar.date(from: DateComponents(year: year, month: month)) else {
            return "\(month)/\(year)"
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale.current
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: date)
    }
}

/// Controls which asset types should appear in the deck.
enum AssetMediaFilter: String, CaseIterable, Identifiable, Codable, Sendable {
    case photos
    case videos
    case all

    var id: String { rawValue }

    var localizedTitleKey: String {
        switch self {
        case .photos: return "media_filter_photos"
        case .videos: return "media_filter_videos"
        case .all: return "media_filter_all"
        }
    }

    var mediaTypes: [PHAssetMediaType] {
        switch self {
        case .photos: return [.image]
        case .videos: return [.video]
        case .all: return [.image, .video]
        }
    }
}

struct AssetFetchFilter: Equatable, Codable, Sendable {
    var month: AssetMonth?
    var mediaFilter: AssetMediaFilter
    var includeScreenshots: Bool
    var includeFavorites: Bool

    init(month: AssetMonth? = nil,
         mediaFilter: AssetMediaFilter = .photos,
         includeScreenshots: Bool = true,
         includeFavorites: Bool = true) {
        self.month = month
        self.mediaFilter = mediaFilter
        self.includeScreenshots = includeScreenshots
        self.includeFavorites = includeFavorites
    }
}

struct AssetIdentifier: Hashable, Codable, Sendable {
    let localIdentifier: String
}

struct AssetDeletionSummary: Equatable, Sendable {
    let count: Int
    let totalBytes: Int64
}
