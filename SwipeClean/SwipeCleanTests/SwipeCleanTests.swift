import Testing
import Photos
@testable import SwipeClean

struct DeterministicRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

@Suite struct SwipeCleanTests {
    @Test func placeholder() async throws { }
}

@Suite struct DuplicatesEngineSuite {
    @Test func clustersSimilarAssets() async throws {
        var rng = DeterministicRNG(seed: 42)
        let baseDate = Date(timeIntervalSince1970: 1_719_600_000) // deterministic reference

        func makeDate(offsetMinutes: Double) -> Date {
            let jitter = Double(rng.next() % 45)
            return baseDate.addingTimeInterval((offsetMinutes * 60) + jitter)
        }

        func makeAsset(identifier: String,
                       dateOffset: Double,
                       favorite: Bool = false,
                       colorSeed: CGFloat) -> MockPhotoAsset {
            MockPhotoAsset(identifier: identifier,
                           creationDate: makeDate(offsetMinutes: dateOffset),
                           mediaType: .image,
                           pixelWidth: 3024,
                           pixelHeight: 3024,
                           resourceSize: 6 * 1024 * 1024,
                           isFavorite: favorite,
                           colorSeed: colorSeed)
        }

        let clusterA = [
            makeAsset(identifier: "clusterA-001", dateOffset: 0, favorite: true, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-002", dateOffset: 1, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-003", dateOffset: 2, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-004", dateOffset: 3, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-005", dateOffset: 4, colorSeed: 0.42)
        ]

        let clusterB = [
            makeAsset(identifier: "clusterB-001", dateOffset: 200, colorSeed: 0.76),
            makeAsset(identifier: "clusterB-002", dateOffset: 201, colorSeed: 0.76),
            makeAsset(identifier: "clusterB-003", dateOffset: 202, colorSeed: 0.76),
            makeAsset(identifier: "clusterB-004", dateOffset: 203, colorSeed: 0.76)
        ]

        let clusterC = [
            makeAsset(identifier: "clusterC-001", dateOffset: 400, colorSeed: 0.12),
            makeAsset(identifier: "clusterC-002", dateOffset: 401, colorSeed: 0.12),
            makeAsset(identifier: "clusterC-003", dateOffset: 402, colorSeed: 0.12)
        ]

        let unique = makeAsset(identifier: "unique-item",
                               dateOffset: 600,
                               colorSeed: 0.83)

        let engine = await MainActor.run { DuplicatesEngine() }
        let heuristics = DuplicateHeuristics.defaults
        let clusters = try await engine.cluster(assets: clusterA + clusterB + clusterC + [unique],
                                                heuristics: heuristics)

        #expect(clusters.count == 3)

        let memberships: [[String]] = clusters
            .map { cluster -> [String] in
                var identifiers = [cluster.keep.asset.localIdentifier]
                identifiers.append(contentsOf: cluster.candidates.map { $0.asset.localIdentifier })
                return identifiers.sorted()
            }
            .sorted {
                $0.lexicographicallyPrecedes($1)
            }

        #expect(memberships == [
            ["clusterA-001", "clusterA-002", "clusterA-003", "clusterA-004", "clusterA-005"],
            ["clusterB-001", "clusterB-002", "clusterB-003", "clusterB-004"],
            ["clusterC-001", "clusterC-002", "clusterC-003"]
        ])
    }

    @Test func clustersUsePerceptualHashFallback() async throws {
        let baseDate = Date(timeIntervalSince1970: 1_719_700_000)
        let memeAssets = [
            MockPhotoAsset(identifier: "clusterC-001",
                           creationDate: baseDate,
                           mediaType: .image,
                           pixelWidth: 1080,
                           pixelHeight: 1080,
                           resourceSize: 3 * 1024 * 1024,
                           isFavorite: false,
                           colorSeed: 0.12),
            MockPhotoAsset(identifier: "clusterC-002",
                           creationDate: baseDate.addingTimeInterval(4),
                           mediaType: .image,
                           pixelWidth: 1080,
                           pixelHeight: 1080,
                           resourceSize: 3 * 1024 * 1024,
                           isFavorite: false,
                           colorSeed: 0.12),
            MockPhotoAsset(identifier: "clusterC-003",
                           creationDate: baseDate.addingTimeInterval(8),
                           mediaType: .image,
                           pixelWidth: 1080,
                           pixelHeight: 1080,
                           resourceSize: 3 * 1024 * 1024,
                           isFavorite: false,
                           colorSeed: 0.12)
        ]
        let distractor = MockPhotoAsset(identifier: "landscape-unique",
                                        creationDate: baseDate,
                                        mediaType: .image,
                                        pixelWidth: 4000,
                                        pixelHeight: 3000,
                                        resourceSize: 7 * 1024 * 1024,
                                        isFavorite: false,
                                        colorSeed: 0.4)

        let engine = await MainActor.run { DuplicatesEngine() }
        let clusters = try await engine.cluster(assets: memeAssets + [distractor],
                                                heuristics: .defaults)

        guard let memeCluster = clusters.first(where: { cluster in
            cluster.keep.asset.localIdentifier.hasPrefix("clusterC")
        }) else {
            Issue.record("Expected meme cluster to be formed using pHash fallback")
            return
        }

        let members = ([memeCluster.keep.asset.localIdentifier] + memeCluster.candidates.map { $0.asset.localIdentifier }).sorted()
        #expect(members == ["clusterC-001", "clusterC-002", "clusterC-003"])
    }
}

@Suite struct BigFilesEngineSuite {
    @Test func sortsByDescendingSize() async throws {
        let repository = await MainActor.run { MockPhotoLibraryRepository() }
        let baseDate = Date()
        let mockAssets = [
            MockPhotoAsset(identifier: "small",
                            creationDate: baseDate,
                            mediaType: .image,
                            pixelWidth: 1024,
                            pixelHeight: 768,
                            resourceSize: 2 * 1024 * 1024,
                            isFavorite: false,
                            colorSeed: 0.1),
            MockPhotoAsset(identifier: "large",
                            creationDate: baseDate,
                            mediaType: .video,
                            pixelWidth: 1920,
                            pixelHeight: 1080,
                            resourceSize: 200 * 1024 * 1024,
                            isFavorite: false,
                            colorSeed: 0.2),
            MockPhotoAsset(identifier: "medium",
                            creationDate: baseDate,
                            mediaType: .image,
                            pixelWidth: 3000,
                            pixelHeight: 2000,
                            resourceSize: 12 * 1024 * 1024,
                            isFavorite: false,
                            colorSeed: 0.3)
        ]
        await MainActor.run {
            repository.replaceAssets(with: mockAssets)
        }

        var filter = AssetFetchFilter()
        filter.mediaFilter = .all
        let engine = BigFilesEngine(repository: repository)
        let items = await engine.largestAssets(filter: filter, limit: 3)
        #expect(items.map { $0.asset.localIdentifier } == ["large", "medium", "small"])
    }
}
