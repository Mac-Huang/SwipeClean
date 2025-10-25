import SwiftUI
import Photos
import Combine

struct DuplicatesRootView: View {
    @ObservedObject private var environment: AppEnvironment
    @StateObject private var viewModel: DuplicatesViewModel

    init(environment: AppEnvironment) {
        _environment = ObservedObject(wrappedValue: environment)
        _viewModel = StateObject(wrappedValue: DuplicatesViewModel(environment: environment))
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
            } else if viewModel.clusters.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text(String(localized: "duplicates_empty_title"))
                            .font(.headline)
                        Text(String(localized: "duplicates_empty_body"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 24)
                }
            } else {
                ForEach(Array(viewModel.clusters.enumerated()), id: \.element.id) { index, entry in
                    Section {
                        DuplicateClusterSectionView(clusterState: entry,
                                                    clusterIndex: index,
                                                    selection: $viewModel.selection,
                                                    repository: environment.photoLibrary,
                                                    toggleSelection: { viewModel.toggleSelection(for: $0) })
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(String(localized: "duplicates_title"))
        .safeAreaInset(edge: .bottom) {
            QueueActionBar(title: String.localizedStringWithFormat(String(localized: "duplicates_queue_cta"), viewModel.selection.count),
                            isDisabled: viewModel.selection.isEmpty || viewModel.isQueueing) {
                Task { await viewModel.queueSelected(environment: environment) }
            }
        }
        .task {
            await viewModel.load()
        }
        .alert(String(localized: "error_generic_title"), isPresented: Binding(get: {
            viewModel.errorMessage != nil
        }, set: { newValue in
            if !newValue { viewModel.errorMessage = nil }
        })) {
            Button(String(localized: "action_ok"), role: .cancel) {
                viewModel.errorMessage = nil
            }
        } message: {
            if let error = viewModel.errorMessage {
                Text(error)
            }
        }
    }
}

private struct DuplicateAssetRow: View {
    let asset: PHAsset
    let repository: PhotoLibraryRepositoryProtocol
    let isSelected: Bool
    let isKeep: Bool
    let blurScore: Double
    let resolution: String
    var onToggle: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            PhotoAssetImageView(asset: asset, repository: repository, targetSize: CGSize(width: 160, height: 160))
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(borderColor, lineWidth: 3)
                )

            VStack(alignment: .leading, spacing: 6) {
                if let date = asset.creationDate {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(.headline)
                } else {
                    Text(String(localized: "duplicates_unknown_date"))
                        .font(.headline)
                }
                Text(String(format: String(localized: "duplicates_resolution_template"), resolution))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(String(format: String(localized: "duplicates_blur_template"), blurScoreFormatted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !isKeep {
                Button(action: { onToggle?() }) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .imageScale(.large)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelected ? String(localized: "duplicates_selected_accessibility") : String(localized: "duplicates_unselected_accessibility"))
            } else if asset.isFavorite {
                Image(systemName: "star.fill")
                    .foregroundStyle(.yellow)
                    .accessibilityLabel(String(localized: "duplicates_favorite_accessibility"))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onToggle?() }
    }

    private var borderColor: Color {
        if isKeep { return .accentColor }
        return isSelected ? .accentColor : .clear
    }

    private var blurScoreFormatted: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: blurScore)) ?? "--"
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

private struct DuplicateClusterSectionView: View {
    let clusterState: DuplicatesViewModel.ClusterState
    let clusterIndex: Int
    @Binding var selection: Set<String>
    let repository: PhotoLibraryRepositoryProtocol
    let toggleSelection: (PHAsset) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "duplicates_keep_label"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            DuplicateAssetRow(asset: clusterState.cluster.keep.asset,
                              repository: repository,
                              isSelected: false,
                              isKeep: true,
                              blurScore: clusterState.cluster.keep.blurScore,
                              resolution: clusterState.cluster.keep.asset.resolutionText)

            if !clusterState.cluster.candidates.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(localized: "duplicates_delete_suggestion"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(clusterState.cluster.candidates) { candidate in
                        let isSelected = selection.contains(candidate.asset.localIdentifier)
                        DuplicateAssetRow(asset: candidate.asset,
                                          repository: repository,
                                          isSelected: isSelected,
                                          isKeep: false,
                                          blurScore: candidate.blurScore,
                                          resolution: candidate.asset.resolutionText) {
                            toggleSelection(candidate.asset)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("duplicates.cluster.\(clusterIndex)")
    }
}

@MainActor
final class DuplicatesViewModel: ObservableObject {
    @Published var clusters: [ClusterState] = []
    @Published var selection: Set<String> = []
    @Published var isLoading = false
    @Published var isQueueing = false
    @Published var errorMessage: String?

    private let environment: AppEnvironment
    private let engine: DuplicatesEngine

    struct ClusterState: Identifiable {
        let cluster: DuplicateCluster
        var id: String { cluster.id }
    }

    init(environment: AppEnvironment, engine: DuplicatesEngine? = nil) {
        self.environment = environment
        self.engine = engine ?? DuplicatesEngine()
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            var filter = AssetFetchFilter()
            filter.mediaFilter = .photos
            filter.includeScreenshots = false
            filter.includeFavorites = true
            let assets = await environment.photoLibrary.fetchAssets(filter: filter)
            let recentAssets = assets.filter { asset in
                guard let date = asset.creationDate else { return false }
                let start = Calendar.current.date(byAdding: .day, value: -30, to: environment.currentDate) ?? Date.distantPast
                return date >= start
            }
            let preference = Float(environment.preferences.duplicateSimilarityThreshold)
            var heuristics = DuplicateHeuristics.defaults
            let defaults = DuplicateHeuristics.defaults
            let adjustment = preference - defaults.fpThreshold
            heuristics.fpThreshold = max(0, min(1, preference))
            heuristics.pHashThreshold = max(0, min(1, defaults.pHashThreshold + adjustment))
            heuristics.histThreshold = max(0, min(1, defaults.histThreshold + adjustment))
            let clusters = try await engine.cluster(assets: recentAssets, heuristics: heuristics)
            let states = clusters.map(ClusterState.init(cluster:))
            self.clusters = states
            selection = Set(clusters.flatMap { $0.queuedIdentifiers })
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleSelection(for asset: PHAsset) {
        let id = asset.localIdentifier
        if selection.contains(id) {
            selection.remove(id)
        } else {
            selection.insert(id)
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
    var resolutionText: String {
        "\(pixelWidth)×\(pixelHeight)"
    }
}
