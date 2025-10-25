import SwiftUI
import Photos
import Combine

struct BigFilesRootView: View {
    @ObservedObject private var environment: AppEnvironment
    @StateObject private var viewModel: BigFilesViewModel

    init(environment: AppEnvironment) {
        _environment = ObservedObject(wrappedValue: environment)
        _viewModel = StateObject(wrappedValue: BigFilesViewModel(environment: environment))
    }

    var body: some View {
        List {
            if viewModel.isLoading {
                Section {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                }
            } else if viewModel.items.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "internaldrive")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text(String(localized: "bigfiles_empty_title"))
                            .font(.headline)
                        Text(String(localized: "bigfiles_empty_body"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 24)
                }
            } else {
                ForEach(viewModel.items) { item in
                    BigFileRow(item: item,
                               repository: environment.photoLibrary,
                               isSelected: viewModel.selection.contains(item.id)) {
                        viewModel.toggleSelection(for: item.id)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(String(localized: "bigfiles_title"))
        .safeAreaInset(edge: .bottom) {
            QueueActionBar(title: String.localizedStringWithFormat(String(localized: "bigfiles_queue_cta"), viewModel.selection.count),
                            isDisabled: viewModel.selection.isEmpty || viewModel.isQueueing) {
                Task { await viewModel.queueSelected(environment: environment) }
            }
        }
        .task {
            await viewModel.load()
        }
    }
}

private struct QueueActionBar: View {
    let title: String
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Divider()
            Button(action: action) {
                Text(title)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isDisabled)
            .accessibilityIdentifier("action.queueSelected")
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(.ultraThinMaterial)
    }
}

private struct BigFileRow: View {
    let item: BigFileItem
    let repository: PhotoLibraryRepositoryProtocol
    let isSelected: Bool
    var onToggle: () -> Void

    private let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter
    }()

    var body: some View {
        HStack(spacing: 12) {
            PhotoAssetImageView(asset: item.asset, repository: repository, targetSize: CGSize(width: 160, height: 160))
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                if let date = item.asset.creationDate {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(.headline)
                } else {
                    Text(String(localized: "bigfiles_unknown_date"))
                        .font(.headline)
                }
                Text(byteFormatter.string(fromByteCount: item.size))
                    .font(.subheadline.weight(.semibold))
                Text(item.asset.mediaTypeDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .imageScale(.large)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? String(localized: "bigfiles_selected_accessibility") : String(localized: "bigfiles_unselected_accessibility"))
        }
        .contentShape(Rectangle())
        .onTapGesture { onToggle() }
    }
}

@MainActor
final class BigFilesViewModel: ObservableObject {
    @Published var items: [BigFileItem] = []
    @Published var selection: Set<String> = []
    @Published var isLoading = false
    @Published var isQueueing = false

    private let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        var filter = AssetFetchFilter()
        filter.includeScreenshots = true
        filter.includeFavorites = true
        let engine = BigFilesEngine(repository: environment.photoLibrary)
        let items = await engine.largestAssets(filter: filter, limit: 200)
        self.items = items
        selection = Set(items.map { $0.id })
    }

    func toggleSelection(for identifier: String) {
        if selection.contains(identifier) {
            selection.remove(identifier)
        } else {
            selection.insert(identifier)
        }
    }

    func queueSelected(environment: AppEnvironment) async {
        guard !selection.isEmpty else { return }
        isQueueing = true
        defer { isQueueing = false }
        for identifier in selection {
            await environment.toggleQueued(identifier: identifier)
        }
        await environment.refreshQueue()
        Haptics.playSuccess(enabled: environment.preferences.hapticsEnabled)
    }
}

private extension PHAsset {
    var mediaTypeDescription: String {
        switch mediaType {
        case .image: return String(localized: "bigfiles_media_photo")
        case .video: return String(localized: "bigfiles_media_video")
        default: return String(localized: "bigfiles_media_other")
        }
    }
}
