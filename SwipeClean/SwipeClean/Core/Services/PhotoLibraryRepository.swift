import Foundation
@preconcurrency import Photos
import UIKit
#if DEBUG
import OSLog
#endif

@MainActor
protocol PhotoLibraryRepositoryProtocol: AnyObject {
    func authorizationStatus() -> PHAuthorizationStatus
    func requestAuthorization() async -> PHAuthorizationStatus
    func fetchAssets(filter: AssetFetchFilter) async -> [PHAsset]
    func availableMonths() async -> [AssetMonth]
    func deleteAssets(with identifiers: [String]) async throws -> AssetDeletionSummary
    func toggleFavorite(for identifiers: [String], isFavorite: Bool) async throws
    func asset(for identifier: String) -> PHAsset?
    func requestImage(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode) async -> UIImage?
    func preheat(assets: [PHAsset], targetSize: CGSize)
    func stopPreheating(assets: [PHAsset], targetSize: CGSize)
    func resourceSizes(for identifiers: [String]) async -> [String: Int64]
}

@MainActor
final class PhotoLibraryRepository: NSObject, PhotoLibraryRepositoryProtocol {
    private let cachingManager = PHCachingImageManager()
#if DEBUG
    private let logger = Logger(subsystem: "ai.xuming.swpi", category: "PhotoLibrary")
#endif

    private func ensureAuthorized() async -> Bool {
        let status = authorizationStatus()
        switch status {
        case .authorized, .limited:
#if DEBUG
            self.logger.debug("Authorization already granted (status=\(status.rawValue, privacy: .public))")
#endif
            return true
        case .notDetermined:
            let newStatus = await requestAuthorization()
            let granted = (newStatus == .authorized || newStatus == .limited)
#if DEBUG
            self.logger.log("Authorization requested. status=\(newStatus.rawValue, privacy: .public)")
#endif
            return granted
        case .denied, .restricted:
#if DEBUG
            self.logger.warning("Photo access unavailable: status=\(status.rawValue, privacy: .public)")
#endif
            return false
        @unknown default:
            return false
        }
    }

    func authorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAuthorization() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                continuation.resume(returning: status)
            }
        }
    }

    func fetchAssets(filter: AssetFetchFilter) async -> [PHAsset] {
        guard await ensureAuthorized() else { return [] }
        let options = makeFetchOptions(for: filter)
        let fetchResult = PHAsset.fetchAssets(with: options)
        var assets: [PHAsset] = []
        assets.reserveCapacity(fetchResult.count)
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
#if DEBUG
        self.logger.debug("Fetched \(assets.count, privacy: .public) assets for filter")
#endif
        return assets
    }

    func availableMonths() async -> [AssetMonth] {
        guard await ensureAuthorized() else { return [] }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetchResult = PHAsset.fetchAssets(with: options)
        var monthSet: Set<AssetMonth> = []
        fetchResult.enumerateObjects { asset, _, _ in
            guard let date = asset.creationDate else { return }
            let components = Calendar.current.dateComponents([.year, .month], from: date)
            if let year = components.year, let month = components.month {
                monthSet.insert(AssetMonth(year: year, month: month))
            }
        }
        let months = Array(monthSet).sorted { lhs, rhs in
            if lhs.year == rhs.year { return lhs.month > rhs.month }
            return lhs.year > rhs.year
        }
#if DEBUG
        self.logger.debug("Computed available months count=\(months.count, privacy: .public)")
#endif
        return months
    }

    func deleteAssets(with identifiers: [String]) async throws -> AssetDeletionSummary {
        guard !identifiers.isEmpty else { return AssetDeletionSummary(count: 0, totalBytes: 0) }
        guard await ensureAuthorized() else {
#if DEBUG
            self.logger.warning("Deletion skipped due to missing authorization")
#endif
            return AssetDeletionSummary(count: 0, totalBytes: 0)
        }
        let estimatedSizes = await resourceSizes(for: identifiers)
        return try await withCheckedThrowingContinuation { continuation in
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
#if DEBUG
            self.logger.debug("Performing deleteAssets for \(identifiers.count, privacy: .public) items")
#endif
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assets as NSFastEnumeration)
            }, completionHandler: { success, error in
                if let error {
#if DEBUG
                    self.logger.error("deleteAssets error: \(error.localizedDescription, privacy: .public)")
#endif
                    continuation.resume(throwing: error)
                } else {
                    let bytes = estimatedSizes.values.reduce(0, +)
#if DEBUG
                    self.logger.debug("deleteAssets succeeded bytes=\(bytes, privacy: .public)")
#endif
                    continuation.resume(returning: AssetDeletionSummary(count: identifiers.count, totalBytes: bytes))
                }
            })
        }
    }

    func toggleFavorite(for identifiers: [String], isFavorite: Bool) async throws {
        guard !identifiers.isEmpty else { return }
        guard await ensureAuthorized() else {
#if DEBUG
            self.logger.warning("toggleFavorite skipped due to missing authorization")
#endif
            return
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
#if DEBUG
            self.logger.debug("Setting favorite=\(isFavorite, privacy: .public) for \(identifiers.count, privacy: .public) assets")
#endif
            PHPhotoLibrary.shared().performChanges({
                assets.enumerateObjects { asset, _, _ in
                    let request = PHAssetChangeRequest(for: asset)
                    request.isFavorite = isFavorite
                }
            }, completionHandler: { _, error in
                if let error {
#if DEBUG
                    self.logger.error("toggleFavorite error: \(error.localizedDescription, privacy: .public)")
#endif
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            })
        }
    }

    func asset(for identifier: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject
    }

    func requestImage(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode) async -> UIImage? {
        guard await ensureAuthorized() else { return nil }
        return await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.resizeMode = .exact
            cachingManager.requestImage(for: asset, targetSize: targetSize, contentMode: contentMode, options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    func preheat(assets: [PHAsset], targetSize: CGSize) {
        guard !assets.isEmpty else { return }
        cachingManager.startCachingImages(for: assets, targetSize: targetSize, contentMode: .aspectFill, options: nil)
    }

    func stopPreheating(assets: [PHAsset], targetSize: CGSize) {
        guard !assets.isEmpty else { return }
        cachingManager.stopCachingImages(for: assets, targetSize: targetSize, contentMode: .aspectFill, options: nil)
    }

    func resourceSizes(for identifiers: [String]) async -> [String: Int64] {
        guard await ensureAuthorized() else { return [:] }
        var result: [String: Int64] = [:]
        for identifier in identifiers {
            guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
                continue
            }
            let resources = PHAssetResource.assetResources(for: asset)
            if resources.isEmpty {
                let estimated = Int64(max(asset.pixelWidth, 1) * max(asset.pixelHeight, 1) * 4)
                result[identifier] = estimated
                continue
            }
            var size: Int64 = 0
            for resource in resources {
                if let unsigned = resource.value(forKey: "fileSize") as? CLongLong {
                    size += Int64(unsigned)
                }
            }
            result[identifier] = size
        }
#if DEBUG
        self.logger.debug("Computed resource sizes for \(result.count, privacy: .public) identifiers")
#endif
        return result
    }

    private func makeFetchOptions(for filter: AssetFetchFilter) -> PHFetchOptions {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        var predicates: [NSPredicate] = []
        let mediaTypeValues = filter.mediaFilter.mediaTypes.map { $0.rawValue }
        predicates.append(NSPredicate(format: "mediaType IN %@", mediaTypeValues))

        if !filter.includeScreenshots {
            let screenshotValue = PHAssetMediaSubtype.photoScreenshot.rawValue
            predicates.append(NSPredicate(format: "NOT ((mediaSubtypes & %d) != 0)", screenshotValue))
        }

        if !filter.includeFavorites {
            predicates.append(NSPredicate(format: "isFavorite == NO"))
        }

        if let month = filter.month {
            predicates.append(NSPredicate(format: "creationDate >= %@ AND creationDate < %@", month.startDate as NSDate, month.endDate as NSDate))
        }

        options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        return options
    }
}
