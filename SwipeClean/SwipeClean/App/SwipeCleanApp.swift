import SwiftUI
import Photos
#if DEBUG
import OSLog
private let appLogger = Logger(subsystem: "ai.xuming.swpi", category: "App")
#endif

@main
@MainActor
struct SwipeCleanApp: App {
    @StateObject private var environment: AppEnvironment

    init() {
        let processInfo = ProcessInfo.processInfo
        let arguments = processInfo.arguments
        let env = processInfo.environment

        let nowProvider: NowProvider
        if let fakeNow = env["SWC_FAKE_NOW"],
           let parsed = ISO8601DateFormatter().date(from: fakeNow) {
            nowProvider = FixedNow(now: parsed)
        } else {
#if DEBUG
            if let value = env["SWC_FAKE_NOW"] {
                appLogger.warning("Invalid SWC_FAKE_NOW value '\(value, privacy: .public)'; falling back to system clock.")
            }
#endif
            nowProvider = SystemNow.shared
        }

        let shouldFactoryReset = arguments.contains("--factory-reset")
#if DEBUG
        appLogger.log("SwipeCleanApp boot (factoryReset: \(shouldFactoryReset), args: \(arguments, privacy: .public))")
#endif

        if let mock = SwipeCleanApp.makeMockRepository(arguments: arguments, nowProvider: nowProvider) {
            _environment = StateObject(wrappedValue: AppEnvironment(photoLibrary: mock,
                                                                    nowProvider: nowProvider,
                                                                    factoryReset: shouldFactoryReset))
        } else {
            _environment = StateObject(wrappedValue: AppEnvironment(nowProvider: nowProvider,
                                                                    factoryReset: shouldFactoryReset))
        }
    }

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(environment)
        }
    }

    private static func makeMockRepository(arguments: [String], nowProvider: NowProvider) -> MockPhotoLibraryRepository? {
        if let index = arguments.firstIndex(of: "--use-mock"),
           arguments.indices.contains(arguments.index(after: index)) {
            let option = arguments[arguments.index(after: index)]
            switch option {
            case "deterministic":
                let repository = MockPhotoLibraryRepository(seed: 42, nowProvider: nowProvider)
                configurePermissionStatus(for: repository, arguments: arguments)
#if DEBUG
                appLogger.log("Using deterministic mock repository.")
#endif
                return repository
            default:
                break
            }
        }

        if arguments.contains("--swipeclean-ui-tests") {
            let repository = MockPhotoLibraryRepository(nowProvider: nowProvider)
            if let entries = try? SampleLibraryLoader.load() {
                let assets = entries.map { $0.makeMockAsset() }
                repository.replaceAssets(with: assets)
            }
            configurePermissionStatus(for: repository, arguments: arguments)
#if DEBUG
            appLogger.log("Using UITest mock repository.")
#endif
            return repository
        }

        return nil
    }

    private static func configurePermissionStatus(for repository: MockPhotoLibraryRepository,
                                                  arguments: [String]) {
        if let permIndex = arguments.firstIndex(of: "--mock-permission"),
           arguments.indices.contains(arguments.index(after: permIndex)) {
            let option = arguments[arguments.index(after: permIndex)]
            switch option {
            case "authorized":
                repository.status = .authorized
            case "limited":
                repository.status = .limited
            case "denied":
                repository.status = .denied
            case "notDetermined":
                repository.status = .notDetermined
            default:
                repository.status = .authorized
            }
        } else if arguments.contains("--swipeclean-authorized") {
            repository.status = .authorized
        } else {
            repository.status = .notDetermined
        }
#if DEBUG
        appLogger.log("Configured mock permission status: \(repository.status.rawValue, privacy: .public)")
#endif
    }
}
