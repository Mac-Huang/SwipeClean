import SwiftUI
import Photos
import PhotosUI
import UIKit

struct SwipeDeckRootView: View {
    @ObservedObject private var environment: AppEnvironment
    @StateObject private var viewModel: SwipeDeckViewModel
    @State private var selectedMonth: AssetMonth?
    @State private var hasLoaded = false
    @State private var showDuplicates = false
    @State private var showBigFiles = false
    @State private var isZooming = false
    @State private var undoMessage: String?
    @State private var undoVisible = false
    @State private var undoTask: Task<Void, Never>?

    init(environment: AppEnvironment) {
        _environment = ObservedObject(wrappedValue: environment)
        _viewModel = StateObject(wrappedValue: SwipeDeckViewModel(environment: environment))
        _selectedMonth = State(initialValue: environment.availableMonths.first)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                NavigationLink(
                    destination: DuplicatesRootView(environment: environment),
                    isActive: $showDuplicates
                ) {
                    EmptyView()
                }
                .hidden()

                NavigationLink(
                    destination: BigFilesRootView(environment: environment),
                    isActive: $showBigFiles
                ) {
                    EmptyView()
                }
                .hidden()

                filterBar
                deckContent
                controlBar
                queueSummary
            }
            .padding()
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(String(localized: "clean_title"))
            .toolbar { primaryToolbar }
            .toolbar { limitedToolbar }
        }
        .task {
            guard !hasLoaded else { return }
            hasLoaded = true
            await viewModel.loadDeck()
        }
        .onChange(of: environment.preferences) { newValue in
            Task { await viewModel.updateFromPreferences(newValue) }
        }
    }

    private var filterBar: some View {
        HStack {
            Menu {
                Button(String(localized: "filter_all_months")) {
                    selectedMonth = nil
                    Task { await viewModel.select(month: nil) }
                }
                ForEach(environment.availableMonths) { month in
                    Button(month.displayTitle) {
                        selectedMonth = month
                        Task { await viewModel.select(month: month) }
                    }
                }
            } label: {
                Label {
                    Text(selectedMonth?.displayTitle ?? String(localized: "filter_all_months"))
                } icon: {
                    Image(systemName: "calendar")
                }
                .labelStyle(.titleAndIcon)
            }

            Spacer()

            Picker(String(localized: "filter_media_type"), selection: Binding(get: {
                environment.preferences.mediaFilter
            }, set: { newValue in
                Task { await environment.updatePreferences { $0.mediaFilter = newValue } }
            })) {
                ForEach(AssetMediaFilter.allCases) { filter in
                    Text(LocalizedStringKey(filter.localizedTitleKey)).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)
        }
    }

    private var deckContent: some View {
        GeometryReader { proxy in
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.secondary.opacity(0.12))

                if viewModel.isLoading {
                    ProgressView()
                } else if let asset = viewModel.currentAsset {
                    SwipeCardView(
                        asset: asset,
                        isDragEnabled: !isZooming && !viewModel.isFullscreen,
                        onNavigateNext: { Task { await viewModel.navigateNext() } },
                        onNavigatePrev: { Task { await viewModel.navigatePrev() } },
                        onQueueDelete: { Task { await handleQueueAction() } },
                        onFavorite: { Task { await handleFavoriteAction() } }
                    ) {
                        ZoomableAssetView(
                            asset: asset,
                            repository: environment.photoLibrary,
                            isFullscreen: viewModel.isFullscreen,
                            onZoomStateChange: { zooming in
                                isZooming = zooming
                            }
                        )
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipShape(RoundedRectangle(cornerRadius: viewModel.isFullscreen ? 0 : 24, style: .continuous))
                    .shadow(radius: viewModel.isFullscreen ? 0 : 20, y: viewModel.isFullscreen ? 0 : 12)
                    .simultaneousGesture(TapGesture(count: 2).onEnded {
                        Task { await toggleKeep(for: asset) }
                    })
                    .simultaneousGesture(TapGesture().onEnded {
                        withAnimation(.spring()) { viewModel.isFullscreen.toggle() }
                    })
                    .accessibilityLabel(accessibilityLabel(for: asset))
                    .onChange(of: asset.localIdentifier) { _ in
                        isZooming = false
                    }
                    .accessibilityIdentifier("swipe.card")
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.stack")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text(String(localized: "empty_library_title"))
                            .font(.headline)
                        Text(String(localized: "empty_library_body"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                }
            }
        }
        .frame(height: 420)
    }

    private var controlBar: some View {
        HStack(spacing: 24) {
            Button {
                Task { await viewModel.navigatePrev() }
            } label: {
                Label(String(localized: "control_previous"), systemImage: "arrow.left")
            }
            .controlSize(.small)
            .buttonStyle(.bordered)
            .accessibilityIdentifier("nav.prev")

            if let asset = viewModel.currentAsset {
                Button {
                    Task { await handleQueueAction() }
                } label: {
                    Label(String(localized: "control_queue"), systemImage: "tray.and.arrow.down")
                        .labelStyle(.titleAndIcon)
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("queue.delete")
                .accessibilityHint(String(localized: "control_queue_hint"))

                Button {
                    Task { await handleFavoriteAction() }
                } label: {
                    Label(String(localized: "control_favorite"), systemImage: "star")
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("fav.up")
            }

            Button {
                Task { await viewModel.navigateNext() }
            } label: {
                Label(String(localized: "control_next"), systemImage: "arrow.right")
            }
            .controlSize(.small)
            .buttonStyle(.bordered)
            .accessibilityIdentifier("nav.next")
        }
    }

    private var queueSummary: some View {
        HStack {
            let count = environment.deleteQueue.count
            Text(String(format: String(localized: "queue_count_format"), count))
                .font(.subheadline)
                .accessibilityIdentifier("queue.summary")
            Spacer()
            if undoVisible, let message = undoMessage {
                Text(message)
                    .font(.subheadline)
                    .padding(.trailing, 8)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .accessibilityIdentifier("undo.toast")

                Button(String(localized: "action_undo")) {
                    Task { await undoLastAction() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
                .accessibilityIdentifier("undo.button")
            }
        }
        .animation(.spring(), value: undoVisible)
    }

    private var shouldShowDuplicatesButton: Bool {
        environment.preferences.duplicatesModeEnabled && environment.preferences.mediaFilter != .videos
    }

    private var primaryToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            if shouldShowDuplicatesButton {
                Button {
                    showDuplicates = true
                } label: {
                    Image(systemName: "square.stack.3d.up.fill")
                }
                .accessibilityLabel(String(localized: "duplicates_toolbar_button"))
                .accessibilityIdentifier("duplicates.toolbar.button")
            }

            if environment.preferences.bigFilesHelperEnabled {
                Button {
                    showBigFiles = true
                } label: {
                    Image(systemName: "internaldrive")
                }
                .accessibilityLabel(String(localized: "bigfiles_toolbar_button"))
                .accessibilityIdentifier("bigfiles.toolbar.button")
            }

            Button(String(localized: "control_clear_queue")) {
                Task { await environment.clearQueue() }
            }
            .disabled(environment.deleteQueue.isEmpty)
        }
    }

    private var limitedToolbar: some ToolbarContent {
        ToolbarItem(placement: .bottomBar) {
            if environment.showLimitedLibraryPrompt {
                Button(String(localized: "permission_button_manage_access")) {
                    presentLimitedLibraryPicker()
                }
                .font(.footnote)
                .accessibilityIdentifier("perm.manageAccess")
            }
        }
    }

    private func handleQueueAction() async {
        if let action = await viewModel.queueDeleteCurrent() {
            await MainActor.run {
                showUndo(for: action)
            }
        }
    }

    private func handleFavoriteAction() async {
        if let action = await viewModel.favoriteCurrent() {
            await MainActor.run {
                showUndo(for: action)
            }
        }
    }

    private func toggleKeep(for asset: PHAsset) async {
        let wasQueued = await environment.containsInQueue(asset.localIdentifier)
        if wasQueued {
            await environment.removeFromQueue(identifier: asset.localIdentifier)
        } else {
            await environment.toggleQueued(identifier: asset.localIdentifier)
        }
        Haptics.playSelection(enabled: environment.preferences.hapticsEnabled)
    }

    private func undoLastAction() async {
        await viewModel.undoLastAction()
        await MainActor.run {
            undoTask?.cancel()
            undoTask = nil
            withAnimation(.spring()) { undoVisible = false }
            undoMessage = nil
        }
    }

    @MainActor
    private func showUndo(for action: SwipeDeckViewModel.DeckAction) {
        undoTask?.cancel()
        undoMessage = action.undoDescription
        withAnimation(.spring()) { undoVisible = true }
        undoTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            withAnimation(.spring()) { undoVisible = false }
            undoMessage = nil
        }
    }

    private func presentLimitedLibraryPicker() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let controller = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: controller)
    }

    private func accessibilityLabel(for asset: PHAsset) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let dateString = asset.creationDate.map { formatter.string(from: $0) } ?? ""
        let isQueued = environment.deleteQueue.contains { $0.id == asset.localIdentifier }
        let state = isQueued ? String(localized: "accessibility_marked_for_delete") : String(localized: "accessibility_marked_keep")
        let typeDescription: String
        switch asset.mediaType {
        case .image: typeDescription = String(localized: "accessibility_media_photo")
        case .video: typeDescription = String(localized: "accessibility_media_video")
        default: typeDescription = String(localized: "accessibility_media_unknown")
        }
        let template = String(localized: "accessibility_photo_description")
        return String(format: template, dateString, typeDescription, state)
    }
}
