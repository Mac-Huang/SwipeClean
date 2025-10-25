import Foundation
import Photos

struct SampleLibraryEntry: Decodable {
    let localIdentifier: String
    let creationDate: Date?
    let mediaType: PHAssetMediaType
    let note: String?

    enum CodingKeys: String, CodingKey {
        case localIdentifier
        case creationDate
        case mediaType
        case note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        localIdentifier = try container.decode(String.self, forKey: .localIdentifier)
        if let dateString = try container.decodeIfPresent(String.self, forKey: .creationDate) {
            creationDate = ISO8601DateFormatter().date(from: dateString)
        } else {
            creationDate = nil
        }
        let mediaRaw = (try container.decodeIfPresent(String.self, forKey: .mediaType) ?? "photo").lowercased()
        switch mediaRaw {
        case "photo": mediaType = .image
        case "video": mediaType = .video
        default: mediaType = .unknown
        }
        note = try container.decodeIfPresent(String.self, forKey: .note)
    }

    init(localIdentifier: String,
         creationDate: Date?,
         mediaType: PHAssetMediaType,
         note: String?) {
        self.localIdentifier = localIdentifier
        self.creationDate = creationDate
        self.mediaType = mediaType
        self.note = note
    }

    func makeMockAsset() -> MockPhotoAsset {
        let random = Double(abs(localIdentifier.hashValue % 1000)) / 1000.0
        let baseSize: Int64 = mediaType == .video ? 120 * 1024 * 1024 : 8 * 1024 * 1024
        let size = baseSize + Int64(random * Double(baseSize))
        let resolution: (Int, Int)
        if mediaType == .video {
            resolution = (1920, 1080)
        } else {
            resolution = (4032, 3024)
        }
        let favorite = (localIdentifier.hashValue & 1) == 0
        let normalizedIdentifier = localIdentifier.lowercased()
        let colorSeed: CGFloat?
        if normalizedIdentifier.hasPrefix("clustera-") {
            colorSeed = 0.42
        } else if normalizedIdentifier.hasPrefix("clusterb-") {
            colorSeed = 0.58
        } else if normalizedIdentifier.hasPrefix("clusterc-") {
            colorSeed = 0.12
        } else {
            let seed = Double(abs(localIdentifier.hashValue % 512)) / 512.0
            colorSeed = CGFloat(seed)
        }
        return MockPhotoAsset(identifier: localIdentifier,
                               creationDate: creationDate ?? Date(),
                               mediaType: mediaType,
                               pixelWidth: resolution.0,
                               pixelHeight: resolution.1,
                               resourceSize: size,
                               isFavorite: favorite,
                               colorSeed: colorSeed)
    }
}

enum SampleLibraryLoader {
    enum LoaderError: Error {
        case missingResource
    }

    static func load() throws -> [SampleLibraryEntry] {
        guard let url = Bundle.main.url(forResource: "SampleLibrary", withExtension: "json") else {
            throw LoaderError.missingResource
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        
        var entries = try decoder.decode([SampleLibraryEntry].self, from: data)
        if let first = entries.first {
            let duplicate = SampleLibraryEntry(localIdentifier: first.localIdentifier + "-dup",
                                               creationDate: first.creationDate?.addingTimeInterval(15),
                                               mediaType: first.mediaType,
                                               note: "Auto-generated duplicate")
            entries.append(duplicate)
        }
        return entries
    }
}


extension SampleLibraryLoader.LoaderError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .missingResource: return "SampleLibrary.json not found in bundle."
        }
    }
}
