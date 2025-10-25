import Foundation
import Photos
import UIKit
#if DEBUG
import OSLog
#endif

@propertyWrapper
struct TestConfig<Value> {
    let key: String
    private let storedValue: Value

    init(_ key: String, value: Value) {
        self.key = key
        self.storedValue = value
    }

    var wrappedValue: Value { storedValue }
}

@MainActor
final class MockPhotoLibraryRepository: PhotoLibraryRepositoryProtocol {
    var status: PHAuthorizationStatus = .authorized
    private(set) var storedAssets: [MockPhotoAsset] = []
    private var sizeByIdentifier: [String: Int64] = [:]
    private let nowProvider: NowProvider
#if DEBUG
    private let logger = Logger(subsystem: "ai.xuming.swpi", category: "MockPhotoLibrary")
#endif

    static func deterministic(nowProvider: NowProvider = SystemNow.shared) -> MockPhotoLibraryRepository {
        MockPhotoLibraryRepository(seed: 42, nowProvider: nowProvider)
    }

    @TestConfig("helpers.duplicates.clusters", value: 3)
    static var duplicatesClusterCount: Int

    @TestConfig("helpers.bigfiles.items", value: 12)
    static var bigFilesItemCount: Int

    init(seed: UInt64? = nil, nowProvider: NowProvider = SystemNow.shared) {
        self.nowProvider = nowProvider
        if let seed {
            let assets = Self.makeDeterministicAssets(seed: seed, nowProvider: nowProvider)
            storedAssets = assets
            sizeByIdentifier = Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, $0.resourceSize) })
        }
    }

    convenience init(nowProvider: NowProvider = SystemNow.shared) {
        self.init(seed: nil, nowProvider: nowProvider)
    }

    func authorizationStatus() -> PHAuthorizationStatus { status }

    func requestAuthorization() async -> PHAuthorizationStatus {
        if self.status == .notDetermined {
            self.status = .authorized
        }
#if DEBUG
        logger.debug("Mock authorization status=\(self.status.rawValue, privacy: .public)")
#endif
        return self.status
    }

    func fetchAssets(filter: AssetFetchFilter) async -> [PHAsset] {
        let filtered = storedAssets.filter { asset in
            switch filter.mediaFilter {
            case .photos:
                return asset.mediaType == .image
            case .videos:
                return asset.mediaType == .video
            case .all:
                return true
            }
        }
        #if DEBUG
        logger.debug("Mock fetchAssets returning \(filtered.count, privacy: .public) items")
        #endif
        return filtered
    }

    func availableMonths() async -> [AssetMonth] {
        let calendar = Calendar.current
        let months = storedAssets.compactMap { asset -> AssetMonth? in
            guard let date = asset.creationDate else { return nil }
            let components = calendar.dateComponents([.year, .month], from: date)
            guard let year = components.year, let month = components.month else { return nil }
            return AssetMonth(year: year, month: month)
        }
        let unique = Array(Set(months)).sorted { lhs, rhs in
            if lhs.year == rhs.year { return lhs.month > rhs.month }
            return lhs.year > rhs.year
        }
        #if DEBUG
        logger.debug("Mock availableMonths count=\(unique.count, privacy: .public)")
        #endif
        return unique
    }

    func deleteAssets(with identifiers: [String]) async throws -> AssetDeletionSummary {
        storedAssets.removeAll { asset in
            identifiers.contains(asset.localIdentifier)
        }
        identifiers.forEach { sizeByIdentifier.removeValue(forKey: $0) }
        #if DEBUG
        logger.debug("Mock deleteAssets removed=\(identifiers.count, privacy: .public)")
        #endif
        return AssetDeletionSummary(count: identifiers.count, totalBytes: 0)
    }

    func toggleFavorite(for identifiers: [String], isFavorite: Bool) async throws {
        for index in storedAssets.indices {
            if identifiers.contains(storedAssets[index].localIdentifier) {
                storedAssets[index].isFavoriteOverride = isFavorite
            }
        }
        #if DEBUG
        logger.debug("Mock toggleFavorite set=\(isFavorite, privacy: .public) count=\(identifiers.count, privacy: .public)")
        #endif
    }

    func asset(for identifier: String) -> PHAsset? {
        storedAssets.first { $0.localIdentifier == identifier }
    }

    func requestImage(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode) async -> UIImage? {
        guard let mock = asset as? MockPhotoAsset else { return nil }
        return await MainActor.run {
            mock.previewImage(targetSize: targetSize)
        }
    }

    func preheat(assets: [PHAsset], targetSize: CGSize) { }
    func stopPreheating(assets: [PHAsset], targetSize: CGSize) { }

    func resourceSizes(for identifiers: [String]) async -> [String: Int64] {
        var result: [String: Int64] = [:]
        for id in identifiers {
            if let size = sizeByIdentifier[id] {
                result[id] = size
            }
        }
        #if DEBUG
        logger.debug("Mock resourceSizes count=\(result.count, privacy: .public)")
        #endif
        return result
    }

    func replaceAssets(with assets: [MockPhotoAsset]) {
        storedAssets = assets
        sizeByIdentifier = Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, $0.resourceSize) })
        #if DEBUG
        logger.debug("Mock repository replaced assets count=\(assets.count, privacy: .public)")
        #endif
    }

    private static func makeDeterministicAssets(seed: UInt64, nowProvider: NowProvider) -> [MockPhotoAsset] {
        var generator = DeterministicGenerator(seed: seed)
        let referenceNow = nowProvider.now
        let baseDate = Calendar.current.date(byAdding: .day, value: -7, to: referenceNow) ?? referenceNow

        func date(offsetMinutes: Double) -> Date {
            let jitter = Double(generator.next() % 45)
            return baseDate.addingTimeInterval(offsetMinutes * 60 + jitter)
        }

        func makeAsset(identifier: String,
                       offsetMinutes: Double,
                       width: Int,
                       height: Int,
                       sizeInMB: Int,
                       mediaType: PHAssetMediaType,
                       favorite: Bool = false,
                       colorSeed: CGFloat) -> MockPhotoAsset {
            MockPhotoAsset(identifier: identifier,
                           creationDate: date(offsetMinutes: offsetMinutes),
                           mediaType: mediaType,
                           pixelWidth: width,
                           pixelHeight: height,
                           resourceSize: Int64(sizeInMB * 1_048_576),
                           isFavorite: favorite,
                           colorSeed: colorSeed)
        }

        var assets: [MockPhotoAsset] = []

        assets.append(contentsOf: [
            makeAsset(identifier: "clusterA-001", offsetMinutes: 0, width: 3024, height: 3024, sizeInMB: 6, mediaType: .image, favorite: true, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-002", offsetMinutes: 1, width: 3024, height: 3024, sizeInMB: 6, mediaType: .image, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-003", offsetMinutes: 2, width: 3024, height: 3024, sizeInMB: 6, mediaType: .image, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-004", offsetMinutes: 3, width: 3024, height: 3024, sizeInMB: 6, mediaType: .image, colorSeed: 0.42),
            makeAsset(identifier: "clusterA-005", offsetMinutes: 4, width: 3024, height: 3024, sizeInMB: 6, mediaType: .image, colorSeed: 0.42)
        ])

        assets.append(contentsOf: [
            makeAsset(identifier: "clusterB-001", offsetMinutes: 200, width: 3024, height: 3024, sizeInMB: 7, mediaType: .image, colorSeed: 0.76),
            makeAsset(identifier: "clusterB-002", offsetMinutes: 201, width: 3024, height: 3024, sizeInMB: 7, mediaType: .image, colorSeed: 0.76),
            makeAsset(identifier: "clusterB-003", offsetMinutes: 202, width: 3024, height: 3024, sizeInMB: 7, mediaType: .image, colorSeed: 0.76),
            makeAsset(identifier: "clusterB-004", offsetMinutes: 203, width: 3024, height: 3024, sizeInMB: 7, mediaType: .image, colorSeed: 0.76)
        ])

        assets.append(contentsOf: [
            makeAsset(identifier: "clusterC-001", offsetMinutes: 400, width: 2048, height: 2048, sizeInMB: 5, mediaType: .image, colorSeed: 0.12),
            makeAsset(identifier: "clusterC-002", offsetMinutes: 401, width: 2048, height: 2048, sizeInMB: 5, mediaType: .image, colorSeed: 0.12),
            makeAsset(identifier: "clusterC-003", offsetMinutes: 402, width: 2048, height: 2048, sizeInMB: 5, mediaType: .image, colorSeed: 0.12)
        ])

        for index in 1...bigFilesItemCount {
            let identifier = String(format: "bigfile-%03d", index)
            let size = 180 + index * 16
            let mediaType: PHAssetMediaType = index % 3 == 0 ? .video : .image
            let seed = 0.7 + CGFloat(index) * 0.02
            assets.append(makeAsset(identifier: identifier,
                                    offsetMinutes: 800 + Double(index),
                                    width: mediaType == .video ? 3840 : 4096,
                                    height: mediaType == .video ? 2160 : 2730,
                                    sizeInMB: size,
                                    mediaType: mediaType,
                                    colorSeed: seed))
        }

        for index in 1...6 {
            let identifier = String(format: "regular-%03d", index)
            assets.append(makeAsset(identifier: identifier,
                                    offsetMinutes: 1000 + Double(index),
                                    width: 2560,
                                    height: 1920,
                                    sizeInMB: 5 + index,
                                    mediaType: .image,
                                    colorSeed: 0.2 + CGFloat(index) * 0.05))
        }

        return assets
    }

    private struct DeterministicGenerator {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed
        }

        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1
            return state
        }
    }
}

final class MockPhotoAsset: PHAsset, @unchecked Sendable {
    fileprivate var isFavoriteOverride: Bool
    let resourceSize: Int64

    private let identifier: String
    private let created: Date
    private let type: PHAssetMediaType
    private let widthValue: Int
    private let heightValue: Int
    private let hueValue: CGFloat
    private let fixtureVariant: FixtureVariant
    nonisolated var hueSignature: Double { Double(hueValue) }
    nonisolated var prefersHashOnly: Bool { fixtureVariant.prefersHashOnly }

    override var localIdentifier: String { identifier }
    override var creationDate: Date? { created }
    override var mediaType: PHAssetMediaType { type }
    override var pixelWidth: Int { widthValue }
    override var pixelHeight: Int { heightValue }
    override var isFavorite: Bool { isFavoriteOverride }

    init(identifier: String,
         creationDate: Date,
         mediaType: PHAssetMediaType,
         pixelWidth: Int,
         pixelHeight: Int,
         resourceSize: Int64,
         isFavorite: Bool,
         colorSeed: CGFloat? = nil) {
        self.identifier = identifier
        self.created = creationDate
        self.type = mediaType
        self.widthValue = max(pixelWidth, 1)
        self.heightValue = max(pixelHeight, 1)
        self.resourceSize = max(resourceSize, 1)
        self.isFavoriteOverride = isFavorite
        self.fixtureVariant = FixtureVariant(identifier: identifier)
        if let colorSeed {
            self.hueValue = colorSeed.truncatingRemainder(dividingBy: 1)
        } else if let variantHue = fixtureVariant.preferredHue {
            self.hueValue = variantHue
        } else {
            self.hueValue = CGFloat(abs(identifier.hashValue % 256)) / 255.0
        }
        super.init()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @MainActor
    func imageData() -> Data? {
        let baseSize = CGSize(width: min(CGFloat(widthValue), 512),
                              height: min(CGFloat(heightValue), 512))
        let renderer = UIGraphicsImageRenderer(size: baseSize)
        let image = renderer.image { context in
            let rect = CGRect(origin: .zero, size: baseSize)
            let baseBrightness = fixtureVariant.baseBrightness
            let brightness = max(0.2, min(1, baseBrightness + fixtureVariant.brightnessDelta))
            let fillColor = UIColor(hue: hueValue,
                                    saturation: 0.55,
                                    brightness: brightness,
                                    alpha: 1)
            context.cgContext.setFillColor(fillColor.cgColor)
            context.cgContext.fill(rect)

            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [
                                            fillColor.withAlphaComponent(0.95).cgColor,
                                            fillColor.withAlphaComponent(0.55).cgColor
                                         ] as CFArray,
                                         locations: [0, 1]) {
                context.cgContext.saveGState()
                let insetRect = rect.insetBy(dx: rect.width * 0.15, dy: rect.height * 0.15)
                let path = UIBezierPath(roundedRect: insetRect, cornerRadius: 24).cgPath
                context.cgContext.addPath(path)
                context.cgContext.clip()
                context.cgContext.drawLinearGradient(gradient,
                                                     start: CGPoint(x: insetRect.minX, y: insetRect.minY),
                                                     end: CGPoint(x: insetRect.maxX, y: insetRect.maxY),
                                                     options: [])
                context.cgContext.restoreGState()
            }

            switch fixtureVariant {
            case .clusterA:
                let highlight = CGRect(x: rect.minX + rect.width * 0.12,
                                       y: rect.minY + rect.height * 0.12,
                                       width: rect.width * 0.3,
                                       height: rect.height * 0.2)
                context.cgContext.setFillColor(UIColor.white.withAlphaComponent(0.18).cgColor)
                context.cgContext.fill(highlight)
            case .clusterB:
                let inset = rect.insetBy(dx: rect.width * 0.08, dy: rect.height * 0.08)
                context.cgContext.saveGState()
                context.cgContext.addPath(UIBezierPath(roundedRect: inset, cornerRadius: 20).cgPath)
                context.cgContext.clip()
                let stripeColors = [
                    UIColor(hue: hueValue, saturation: 0.4, brightness: 0.98, alpha: 1).cgColor,
                    UIColor(hue: hueValue + 0.05, saturation: 0.6, brightness: 0.75, alpha: 1).cgColor
                ] as CFArray
                if let stripeGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                                   colors: stripeColors,
                                                   locations: [0, 1]) {
                    context.cgContext.drawLinearGradient(stripeGradient,
                                                         start: CGPoint(x: inset.minX, y: inset.minY),
                                                         end: CGPoint(x: inset.maxX, y: inset.maxY),
                                                         options: [])
                }
                context.cgContext.restoreGState()

                context.cgContext.saveGState()
                context.cgContext.translateBy(x: rect.midX, y: rect.midY)
                context.cgContext.rotate(by: fixtureVariant.rotationRadians)
                let scale = fixtureVariant.overlayScale
                let overlayRect = CGRect(x: -rect.width * scale / 2,
                                         y: -rect.height * (scale * 0.6) / 2,
                                         width: rect.width * scale,
                                         height: rect.height * (scale * 0.6))
                let overlayPath = UIBezierPath(roundedRect: overlayRect, cornerRadius: 22).cgPath
                context.cgContext.addPath(overlayPath)
                context.cgContext.clip()
                let overlayColors = [
                    UIColor(hue: hueValue + 0.08, saturation: 0.5, brightness: 0.92, alpha: 1).cgColor,
                    UIColor(hue: hueValue + 0.02, saturation: 0.3, brightness: 0.6, alpha: 1).cgColor
                ] as CFArray
                if let overlayGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                                    colors: overlayColors,
                                                    locations: [0, 1]) {
                    context.cgContext.drawLinearGradient(overlayGradient,
                                                         start: CGPoint(x: overlayRect.minX, y: overlayRect.minY),
                                                         end: CGPoint(x: overlayRect.maxX, y: overlayRect.maxY),
                                                         options: [])
                }
                context.cgContext.restoreGState()

                if fixtureVariant.drawsCropBand {
                    let bandRect = CGRect(x: rect.minX,
                                          y: rect.minY,
                                          width: rect.width,
                                          height: rect.height * 0.12)
                    context.cgContext.setFillColor(UIColor.black.withAlphaComponent(0.4).cgColor)
                    context.cgContext.fill(bandRect)
                }
                    context.cgContext.setStrokeColor(UIColor.white.withAlphaComponent(0.4).cgColor)
                    context.cgContext.setLineWidth(3)
                    context.cgContext.move(to: CGPoint(x: rect.minX + rect.width * 0.15, y: rect.maxY - rect.height * 0.18))
                    context.cgContext.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.1, y: rect.minY + rect.height * 0.12))
                    context.cgContext.strokePath()
            case .clusterC:
                if let caption = fixtureVariant.caption {
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.alignment = .center
                    let fontSize = min(rect.width, rect.height) * 0.12
                    let font = UIFont.systemFont(ofSize: fontSize, weight: .black)
                    let textColor = caption.inverted ? UIColor.black : UIColor.white
                    let strokeColor = caption.inverted ? UIColor.white : UIColor.black
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: font,
                        .foregroundColor: textColor,
                        .strokeColor: strokeColor,
                        .strokeWidth: -4,
                        .paragraphStyle: paragraph
                    ]
                    let topRect = CGRect(x: rect.minX + 12,
                                         y: rect.minY + 12,
                                         width: rect.width - 24,
                                         height: rect.height * 0.22)
                    let bottomRect = CGRect(x: rect.minX + 12,
                                            y: rect.maxY - rect.height * 0.28,
                                            width: rect.width - 24,
                                            height: rect.height * 0.24)
                    if caption.inverted {
                        let background = UIColor.white.withAlphaComponent(0.85).cgColor
                        context.cgContext.setFillColor(background)
                        context.cgContext.fill(topRect.insetBy(dx: -6, dy: -4))
                        context.cgContext.fill(bottomRect.insetBy(dx: -6, dy: -4))
                    }
                    caption.top.uppercased().draw(in: topRect, withAttributes: attributes)
                    caption.bottom.uppercased().draw(in: bottomRect, withAttributes: attributes)
                }
            case .none:
                break
            }

            context.cgContext.setStrokeColor(UIColor.white.withAlphaComponent(0.5).cgColor)
            context.cgContext.setLineWidth(4)
            context.cgContext.stroke(rect.insetBy(dx: 8, dy: 8))
        }
        return image.jpegData(compressionQuality: 0.8)
    }

    @MainActor
    func previewImage(targetSize: CGSize) -> UIImage? {
        guard let data = imageData() else { return nil }
        return UIImage(data: data)
    }
}

private extension MockPhotoAsset {
    enum FixtureVariant: Sendable {
        case clusterA(index: Int)
        case clusterB(index: Int)
        case clusterC(index: Int)
        case none

        init(identifier: String) {
            let parts = identifier.lowercased().split(separator: "-")
            guard parts.count >= 2, let index = Int(parts[1]) else {
                self = .none
                return
            }
            switch parts[0] {
            case "clustera": self = .clusterA(index: index)
            case "clusterb": self = .clusterB(index: index)
            case "clusterc": self = .clusterC(index: index)
            default: self = .none
            }
        }

        var preferredHue: CGFloat? {
            switch self {
            case .clusterA: return 0.42
            case .clusterB: return 0.76
            case .clusterC: return 0.12
            case .none: return nil
            }
        }

        var baseBrightness: CGFloat {
            switch self {
            case .clusterC: return 0.68
            case .clusterB: return 0.82
            default: return 0.88
            }
        }

        var brightnessDelta: CGFloat {
            switch self {
            case .clusterA(let index):
                switch index {
                case 2: return 0.03
                case 3: return 0.04
                case 4: return -0.03
                case 5: return -0.04
                default: return 0
                }
            default:
                return 0
            }
        }

        var rotationRadians: CGFloat {
            guard case .clusterB(let index) = self else { return 0 }
            switch index {
            case 2: return CGFloat(3) * CGFloat.pi / 180
            case 3: return CGFloat(-2) * CGFloat.pi / 180
            default: return 0
            }
        }

        var overlayScale: CGFloat {
            guard case .clusterB(let index) = self else { return 0.55 }
            switch index {
            case 4: return 0.72
            default: return 0.58
            }
        }

        var drawsCropBand: Bool {
            guard case .clusterB(let index) = self else { return false }
            return index == 3
        }

        var caption: (top: String, bottom: String, inverted: Bool)? {
            guard case .clusterC(let index) = self else { return nil }
            switch index {
            case 1: return ("When tests pass", "Ship it", false)
            case 2: return ("Trust the hash", "Tier two wins", false)
            case 3: return ("Different vibe", "Stay consistent", false)
            default: return nil
            }
        }

        var prefersHashOnly: Bool {
            if case .clusterC = self { return true }
            return false
        }
    }
}
