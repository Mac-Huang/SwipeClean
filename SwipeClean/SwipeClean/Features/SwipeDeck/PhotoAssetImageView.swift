import SwiftUI
import Photos
import UIKit

struct PhotoAssetImageView: View {
    let asset: PHAsset
    let repository: PhotoLibraryRepositoryProtocol
    var contentMode: PHImageContentMode = .aspectFill
    var targetSize: CGSize = CGSize(width: 1200, height: 1200)

    @EnvironmentObject private var environment: AppEnvironment
    @State private var image: UIImage?
    @State private var isLoading = false
    @State private var loadTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            if environment.debugOptions.simulateICloudPlaceholders {
                ProgressView()
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipped()
            } else if isLoading {
                ProgressView()
            } else {
                Color.secondary.opacity(0.1)
                Image(systemName: "photo")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: taskIdentifier, loadContent)
        .onDisappear(perform: cancelLoad)
    }

    @Sendable
    private func loadContent() async {
        await MainActor.run {
            cancelLoad()
        }
        guard !environment.debugOptions.simulateICloudPlaceholders else {
            await MainActor.run {
                image = nil
                isLoading = false
            }
            return
        }

        await MainActor.run {
            image = nil
            isLoading = true
        }

        let task = Task {
            defer {
                Task { @MainActor in
                    isLoading = false
                }
            }
            let fetched = await repository.requestImage(for: asset,
                                                        targetSize: targetSize,
                                                        contentMode: contentMode)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                image = fetched
            }
        }
        await MainActor.run { loadTask = task }
        await task.value
    }

    private var taskIdentifier: String {
        asset.localIdentifier + (environment.debugOptions.simulateICloudPlaceholders ? "-cloud" : "-local")
    }

    @MainActor
    private func cancelLoad() {
        loadTask?.cancel()
        loadTask = nil
        isLoading = false
    }
}
