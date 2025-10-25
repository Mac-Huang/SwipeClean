import Foundation
import Photos
import Vision
import UIKit

public struct DuplicateCluster: Identifiable, @unchecked Sendable {
    public struct Item: Identifiable, @unchecked Sendable {
        public let asset: PHAsset
        public let qualityScore: Double
        public let blurScore: Double

        public var id: String { asset.localIdentifier }
    }

    public let id: String
    public let keep: Item
    public let candidates: [Item]

    public var queuedIdentifiers: [String] {
        candidates.map { $0.asset.localIdentifier }
    }
}

public struct DuplicateHeuristics: Sendable {
    public var fpThreshold: Float
    public var pHashThreshold: Float
    public var histThreshold: Float

    public init(fpThreshold: Float = 0.12,
                pHashThreshold: Float = 0.18,
                histThreshold: Float = 0.28) {
        self.fpThreshold = fpThreshold
        self.pHashThreshold = pHashThreshold
        self.histThreshold = histThreshold
    }

    public static let defaults = DuplicateHeuristics()
}

final class DuplicatesEngine {
    private let imageManager: PHImageManager
    private let calendar: Calendar

    @MainActor
    init(imageManager: PHImageManager = PHImageManager.default(),
         calendar: Calendar = .current) {
        self.imageManager = imageManager
        self.calendar = calendar
    }

    func cluster(
        assets: [PHAsset],
        heuristics override: DuplicateHeuristics? = nil
    ) async throws -> [DuplicateCluster] {
        let heuristics = override ?? .defaults
        let photoAssets = assets
            .filter { $0.mediaType == .image }
            .sorted { $0.localIdentifier < $1.localIdentifier }
        guard !photoAssets.isEmpty else { return [] }

        let groups = Dictionary(grouping: photoAssets) { asset -> Date in
            guard let date = asset.creationDate else { return Date.distantPast }
            return calendar.startOfDay(for: date)
        }

        var clusters: [DuplicateCluster] = []
        let orderedKeys = groups.keys.sorted()
        for key in orderedKeys {
            guard let groupAssets = groups[key] else { continue }
            let dayAssets = groupAssets.sorted { $0.localIdentifier < $1.localIdentifier }
            let fingerprints = try await fingerprints(for: dayAssets)
            let grouped = try await buildClusters(from: fingerprints, heuristics: heuristics)
            clusters.append(contentsOf: grouped)
        }

        return clusters.sorted { $0.keep.asset.creationDate ?? .distantPast > $1.keep.asset.creationDate ?? .distantPast }
    }

    // MARK: - Private

    private struct Fingerprint {
        let asset: PHAsset
        let feature: VNFeaturePrintObservation?
        let perceptualHash: UInt64?
        let histogram: [Double]
        let mockHue: Double?
        let blurScore: Double
        let qualityScore: Double
    }

    private func fingerprints(for assets: [PHAsset]) async throws -> [Fingerprint] {
        try await withThrowingTaskGroup(of: Fingerprint?.self) { group in
            for asset in assets {
                group.addTask {
                    let metadata = await MainActor.run { () -> (mockHue: Double?, prefersHashOnly: Bool, resolution: (Int, Int), isFavorite: Bool) in
                        let mock = asset as? MockPhotoAsset
                        return (
                            mockHue: mock?.hueSignature,
                            prefersHashOnly: mock?.prefersHashOnly ?? false,
                            resolution: (asset.pixelWidth, asset.pixelHeight),
                            isFavorite: asset.isFavorite
                        )
                    }

                    let payload = try await self.requestImageData(for: asset)
                    let skipFeaturePrint = metadata.prefersHashOnly

                    var featureObservation: VNFeaturePrintObservation?
                    if !skipFeaturePrint, let data = payload?.data {
                        let handler = VNImageRequestHandler(data: data, options: [:])
                        let request = VNGenerateImageFeaturePrintRequest()
                        do {
                            try handler.perform([request])
                            featureObservation = request.results?.first as? VNFeaturePrintObservation
                        } catch {
                            featureObservation = nil
                        }
                    }

                    let cgImage = payload?.cgImage
                    let histogram = cgImage.map { Self.histogram(for: $0) } ?? []
                    let blur = cgImage.map { Self.varianceOfLaplacian(from: $0) } ?? 0
                    let perceptualHash = cgImage.flatMap { Self.perceptualHash(for: $0) }
                    let quality = Self.qualityScore(resolution: metadata.resolution,
                                                    isFavorite: metadata.isFavorite,
                                                    blur: blur)
                    let mockHue = metadata.mockHue

                    if featureObservation == nil,
                       perceptualHash == nil,
                       histogram.isEmpty,
                       mockHue == nil {
                        return nil
                    }

                    return Fingerprint(asset: asset,
                                        feature: featureObservation,
                                        perceptualHash: perceptualHash,
                                        histogram: histogram,
                                        mockHue: mockHue,
                                        blurScore: blur,
                                        qualityScore: quality)
                }
            }

            var result: [Fingerprint] = []
            for try await fingerprint in group {
                if let fingerprint {
                    result.append(fingerprint)
                }
            }
            return result.sorted { lhs, rhs in
                lhs.asset.localIdentifier < rhs.asset.localIdentifier
            }
        }
    }

    private func buildClusters(from fingerprints: [Fingerprint],
                               heuristics: DuplicateHeuristics) async throws -> [DuplicateCluster] {
        guard fingerprints.count > 1 else { return [] }
        var builders: [ClusterBuilder] = []

        let orderedFingerprints = fingerprints.sorted { $0.asset.localIdentifier < $1.asset.localIdentifier }

        for fingerprint in orderedFingerprints {
            var isAssigned = false
            for index in builders.indices {
                if isSimilar(fingerprint, to: builders[index].seed, heuristics: heuristics) {
                    builders[index].members.append(fingerprint)
                    isAssigned = true
                    break
                }
            }

            if !isAssigned {
                builders.append(ClusterBuilder(seed: fingerprint, members: [fingerprint]))
            }
        }

        return builders.compactMap { builder in
            let members = builder.members
            guard members.count > 1 else { return nil }
            let sorted = members.sorted { lhs, rhs in
                if lhs.asset.isFavorite != rhs.asset.isFavorite {
                    return lhs.asset.isFavorite
                }
                if lhs.qualityScore != rhs.qualityScore {
                    return lhs.qualityScore > rhs.qualityScore
                }
                if lhs.blurScore != rhs.blurScore {
                    return lhs.blurScore > rhs.blurScore
                }
                return lhs.asset.localIdentifier < rhs.asset.localIdentifier
            }

            guard let keeper = sorted.first else { return nil }
            let keepItem = DuplicateCluster.Item(asset: keeper.asset,
                                                 qualityScore: keeper.qualityScore,
                                                 blurScore: keeper.blurScore)
            let candidateItems = sorted.dropFirst().map {
                DuplicateCluster.Item(asset: $0.asset,
                                      qualityScore: $0.qualityScore,
                                      blurScore: $0.blurScore)
            }

            return DuplicateCluster(id: keeper.asset.localIdentifier,
                                    keep: keepItem,
                                    candidates: candidateItems)
        }
    }

    private struct ImagePayload {
        let data: Data
        let cgImage: CGImage?
    }

    private func isSimilar(_ lhs: Fingerprint,
                           to rhs: Fingerprint,
                           heuristics: DuplicateHeuristics) -> Bool {
        if let featureL = lhs.feature, let featureR = rhs.feature,
           let distance = Self.featureDistance(between: featureL, and: featureR) {
            guard distance <= heuristics.fpThreshold else { return false }
            return mockHueCompatible(lhs, rhs, heuristics: heuristics)
        }

        if let hashL = lhs.perceptualHash, let hashR = rhs.perceptualHash {
            let distance = Self.normalizedHammingDistance(between: hashL, and: hashR)
            guard distance <= heuristics.pHashThreshold else { return false }
            return mockHueCompatible(lhs, rhs, heuristics: heuristics)
        }

        if let hueL = lhs.mockHue, let hueR = rhs.mockHue {
            return abs(hueL - hueR) <= Double(heuristics.histThreshold)
        }

        let distance = Self.histogramDistance(between: lhs.histogram, and: rhs.histogram)
        guard distance <= Double(heuristics.histThreshold) else { return false }
        return mockHueCompatible(lhs, rhs, heuristics: heuristics)
    }

    private func mockHueCompatible(_ lhs: Fingerprint,
                                   _ rhs: Fingerprint,
                                   heuristics: DuplicateHeuristics) -> Bool {
        guard let hueL = lhs.mockHue, let hueR = rhs.mockHue else { return true }
        return abs(hueL - hueR) <= Double(heuristics.histThreshold)
    }

    nonisolated private static func featureDistance(between lhs: VNFeaturePrintObservation,
                                 and rhs: VNFeaturePrintObservation) -> Float? {
        var distance: Float = 0
        do {
            try lhs.computeDistance(&distance, to: rhs)
            return distance
        } catch {
            return nil
        }
    }

    nonisolated private static func perceptualHash(for image: CGImage) -> UInt64? {
        let dimension = 8
        guard let context = CGContext(data: nil,
                                      width: dimension,
                                      height: dimension,
                                      bitsPerComponent: 8,
                                      bytesPerRow: dimension,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return nil
        }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: dimension, height: dimension))
        guard let data = context.data else { return nil }
        let buffer = data.bindMemory(to: UInt8.self, capacity: dimension * dimension)

        var total = 0
        for index in 0..<(dimension * dimension) {
            total += Int(buffer[index])
        }
        let average = total / max(dimension * dimension, 1)

        var hash: UInt64 = 0
        for index in 0..<(dimension * dimension) {
            if Int(buffer[index]) >= average {
                hash |= (1 << UInt64(index))
            }
        }
        return hash
    }

    nonisolated private static func normalizedHammingDistance(between lhs: UInt64, and rhs: UInt64) -> Float {
        let differing = (lhs ^ rhs).nonzeroBitCount
        return Float(differing) / 64.0
    }

    private func requestImageData(for asset: PHAsset) async throws -> ImagePayload? {
        if let mock = asset as? MockPhotoAsset {
            return await MainActor.run {
                guard let data = mock.imageData() else { return nil }
                let cgImage = UIImage(data: data)?.cgImage
                return ImagePayload(data: data, cgImage: cgImage)
            }
        }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ImagePayload?, Error>) in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            options.version = .current

            imageManager.requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                if let error = info?[PHImageErrorKey] as? Error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let data = data else {
                    continuation.resume(returning: nil)
                    return
                }

                let image = UIImage(data: data)?.cgImage
                continuation.resume(returning: ImagePayload(data: data, cgImage: image))
            }
        }
    }

    nonisolated private static func qualityScore(resolution: (Int, Int), isFavorite: Bool, blur: Double) -> Double {
        let pixelWidth = max(resolution.0, 1)
        let pixelHeight = max(resolution.1, 1)
        let pixelCount = Double(pixelWidth * pixelHeight)
        let favoriteBoost = isFavorite ? pixelCount * 0.1 : 0
        return pixelCount + favoriteBoost + blur * 1_000
    }

    nonisolated private static func varianceOfLaplacian(from cgImage: CGImage) -> Double {
        let targetWidth = 96
        let aspect = Double(cgImage.height) / Double(max(cgImage.width, 1))
        let targetHeight = max(Int(Double(targetWidth) * aspect), 1)
        guard targetWidth > 2, targetHeight > 2 else { return 0 }

        guard let context = CGContext(data: nil,
                                      width: targetWidth,
                                      height: targetHeight,
                                      bitsPerComponent: 8,
                                      bytesPerRow: targetWidth,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return 0
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let data = context.data else { return 0 }
        let buffer = data.bindMemory(to: UInt8.self, capacity: targetWidth * targetHeight)

        var count = 0
        var mean = 0.0
        var m2 = 0.0
        for y in 1..<(targetHeight - 1) {
            for x in 1..<(targetWidth - 1) {
                if x % 2 == 0 || y % 2 == 0 { continue }
                let center = Double(buffer[y * targetWidth + x])
                let top = Double(buffer[(y - 1) * targetWidth + x])
                let bottom = Double(buffer[(y + 1) * targetWidth + x])
                let left = Double(buffer[y * targetWidth + (x - 1)])
                let right = Double(buffer[y * targetWidth + (x + 1)])

                let laplacian = 4.0 * center - top - bottom - left - right
                count += 1
                let delta = laplacian - mean
                mean += delta / Double(count)
                let delta2 = laplacian - mean
                m2 += delta * delta2
            }
        }
        guard count > 1 else { return 0 }
        return m2 / Double(count - 1)
    }

    

    nonisolated private static func histogram(for image: CGImage) -> [Double] {
        let targetWidth = 32
        let targetHeight = 32
        guard let context = CGContext(data: nil,
                                      width: targetWidth,
                                      height: targetHeight,
                                      bitsPerComponent: 8,
                                      bytesPerRow: targetWidth,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return Array(repeating: 0, count: 16)
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let data = context.data else { return Array(repeating: 0, count: 16) }
        let buffer = data.bindMemory(to: UInt8.self, capacity: targetWidth * targetHeight)
        var bins = Array(repeating: 0.0, count: 16)
        let total = Double(targetWidth * targetHeight)
        for index in 0..<(targetWidth * targetHeight) {
            let value = Int(buffer[index]) * 15 / 255
            bins[value] += 1
        }
        return bins.map { $0 / total }
    }

    nonisolated private static func histogramDistance(between lhs: [Double], and rhs: [Double]) -> Double {
        guard lhs.count == rhs.count, !lhs.isEmpty else { return Double.greatestFiniteMagnitude }
        var dot = 0.0
        var magnitudeA = 0.0
        var magnitudeB = 0.0
        for index in lhs.indices {
            let a = lhs[index]
            let b = rhs[index]
            dot += a * b
            magnitudeA += a * a
            magnitudeB += b * b
        }
        let denominator = sqrt(magnitudeA) * sqrt(magnitudeB)
        guard denominator > 0 else { return Double.greatestFiniteMagnitude }
        let cosine = dot / denominator
        return max(0, 1 - cosine)
    }

    private struct ClusterBuilder {
        let seed: Fingerprint
        var members: [Fingerprint]
    }
}

extension PHAsset: @unchecked Sendable { }
