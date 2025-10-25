import SwiftUI
import Photos
#if DEBUG
import OSLog
#endif

struct TrashReviewRootView: View {
    @ObservedObject private var environment: AppEnvironment
    @State private var assets: [PHAsset] = []
    @State private var selection: Set<String> = []
    @State private var isLoading = false
    @State private var isDeleting = false
    @State private var showSummary = false
    @State private var deletionSummary: AssetDeletionSummary?
    @State private var showConfirmationDialog = false
    @State private var errorMessage: String?
#if DEBUG
    private let logger = Logger(subsystem: "ai.xuming.swpi", category: "TrashReview")
#endif

    init(environment: AppEnvironment) {
        _environment = ObservedObject(wrappedValue: environment)
    }

    var body: some View {
        NavigationView {
            Group {
                if isLoading {
                    ProgressView()
                } else if assets.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                            ForEach(assets, id: \.localIdentifier) { asset in
                                TrashReviewItemView(asset: asset,
                                                    repository: environment.photoLibrary,
                                                    isSelected: selection.contains(asset.localIdentifier)) {
                                    toggleSelection(for: asset)
                                }
                            }
                        }
                        .accessibilityIdentifier("trashReview.grid")
                        .padding()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(String(localized: "trash_review_title"))
            .toolbar { toolbarContent }
            .safeAreaInset(edge: .bottom) {
                DeleteActionBar(title: String(format: String(localized: "trash_delete_cta"), selection.count),
                                isDeleting: isDeleting,
                                isDisabled: selection.isEmpty || isDeleting) {
                    showConfirmationDialog = true
#if DEBUG
                    logger.debug("Delete CTA tapped selectionCount=\(selection.count)")
#endif
                }
            }
            .task { await reload() }
            .alert(String(localized: "error_generic_title"), isPresented: Binding(get: {
                errorMessage != nil
            }, set: { newValue in
                if !newValue { errorMessage = nil }
            })) {
                Button(String(localized: "action_ok"), role: .cancel) { errorMessage = nil }
            } message: {
                if let errorMessage {
                    Text(errorMessage)
                }
            }
            .confirmationDialog(String(localized: "trash_confirm_title"), isPresented: $showConfirmationDialog, titleVisibility: .visible) {
                Button(String(localized: "trash_confirm_delete"), role: .destructive) {
                    Task { await performDeletion() }
                }
                .accessibilityIdentifier("trash.confirmDelete")
                Button(String(localized: "action_cancel"), role: .cancel) { }
            } message: {
                Text(String(localized: "trash_confirm_body"))
            }
            .sheet(isPresented: $showSummary) {
                if let summary = deletionSummary {
                    DeletionSummaryView(summary: summary)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(String(localized: "trash_empty_title"))
                .font(.headline)
            Text(String(localized: "trash_empty_body"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }

    private func toggleSelection(for asset: PHAsset) {
        if selection.contains(asset.localIdentifier) {
            selection.remove(asset.localIdentifier)
        } else {
            selection.insert(asset.localIdentifier)
        }
    }

    @MainActor
    private func reload() async {
        isLoading = true
#if DEBUG
        logger.debug("Reloading trash review assets")
#endif
        let identifiers = environment.deleteQueue.map { $0.id }
        var loaded: [PHAsset] = []
        for identifier in identifiers {
            if let asset = environment.photoLibrary.asset(for: identifier) {
                loaded.append(asset)
            }
        }
        assets = loaded
        selection = Set(identifiers)
        isLoading = false
#if DEBUG
        logger.debug("Reloaded trash assets count=\(assets.count)")
#endif
    }

    @MainActor
    private func performDeletion() async {
        guard !selection.isEmpty else { return }
        isDeleting = true
#if DEBUG
        logger.debug("performDeletion starting count=\(selection.count)")
#endif
        do {
            let identifiers = Array(selection)
            let summary = try await environment.photoLibrary.deleteAssets(with: identifiers)
            await environment.removeFromQueue(identifiers: identifiers)
            await environment.recordDeletion(summary: summary)
            deletionSummary = summary
            showSummary = true
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
        isDeleting = false
#if DEBUG
        logger.debug("performDeletion completed")
#endif
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            if !assets.isEmpty {
                Button(String(localized: "control_select_none")) {
                    selection.removeAll()
                }
                .disabled(selection.isEmpty)
            }
        }
    }

}

private struct DeleteActionBar: View {
    let title: String
    let isDeleting: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Divider()
            Button(action: action) {
                if isDeleting {
                    ProgressView()
                } else {
                    Text(title)
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isDisabled)
            .accessibilityIdentifier("trash.deleteSelected")
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(.ultraThinMaterial)
    }
}

private struct TrashReviewItemView: View {
    let asset: PHAsset
    let repository: PhotoLibraryRepositoryProtocol
    let isSelected: Bool
    let toggleSelection: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            PhotoAssetImageView(asset: asset, repository: repository, targetSize: CGSize(width: 300, height: 300))
                .aspectRatio(1, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 4)
                )
                .onTapGesture { toggleSelection() }

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
                    .padding(8)
            }
        }
    }
}
