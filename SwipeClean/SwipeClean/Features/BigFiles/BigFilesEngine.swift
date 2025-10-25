import Foundation
import Photos

struct BigFileItem: Identifiable {
    let asset: PHAsset
    let size: Int64

    var id: String { asset.localIdentifier }
}

final class BigFilesEngine {
    private let repository: PhotoLibraryRepositoryProtocol
    private let processingLimit: Int

    init(repository: PhotoLibraryRepositoryProtocol, processingLimit: Int = 400) {
        self.repository = repository
        self.processingLimit = processingLimit
    }

    func largestAssets(filter: AssetFetchFilter, limit: Int) async -> [BigFileItem] {
        let assets = await repository.fetchAssets(filter: filter)
        let truncated = Array(assets.suffix(processingLimit))
        let identifiers = truncated.map { $0.localIdentifier }
        let sizes = await repository.resourceSizes(for: identifiers)
        let items: [BigFileItem] = truncated.compactMap { asset in
            guard let size = sizes[asset.localIdentifier] else { return nil }
            return BigFileItem(asset: asset, size: size)
        }
        return items.sorted { $0.size > $1.size }.prefix(limit).map { $0 }
    }
}
