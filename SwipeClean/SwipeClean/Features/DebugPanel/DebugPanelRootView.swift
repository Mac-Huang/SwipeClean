import SwiftUI
import Photos

struct DebugPanelRootView: View {
    @ObservedObject private var environment: AppEnvironment
    @State private var simulateLimitedAccess: Bool = false
    @State private var simulateICloudOnly: Bool = false
    @State private var simulateLargeLibrary: Bool = false
    @State private var sampleAssets: [SampleLibraryEntry] = []
    @State private var loadError: String?

    init(environment: AppEnvironment) {
        _environment = ObservedObject(wrappedValue: environment)
    }

    var body: some View {
        Form {
            Section(String(localized: "debug_panel_section_simulation")) {
                Toggle(String(localized: "debug_panel_toggle_limited"), isOn: $simulateLimitedAccess)
                Toggle(String(localized: "debug_panel_toggle_cloud"), isOn: $simulateICloudOnly)
                Toggle(String(localized: "debug_panel_toggle_large"), isOn: $simulateLargeLibrary)
            }

            Section(String(localized: "debug_panel_section_samples")) {
                if let error = loadError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                Button(String(localized: "debug_panel_load_samples")) {
                    applySampleLibrary()
                }

                if !sampleAssets.isEmpty {
                    Text(String.localizedStringWithFormat(String(localized: "debug_panel_sample_count"), sampleAssets.count))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    ForEach(sampleAssets, id: \.localIdentifier) { asset in
                        VStack(alignment: .leading) {
                            Text(asset.localIdentifier)
                                .font(.subheadline.weight(.semibold))
                            Text(asset.note ?? "—")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle(String(localized: "debug_panel_title"))
        .onAppear {
            simulateLimitedAccess = environment.debugOptions.simulateLimitedAccess
            simulateICloudOnly = environment.debugOptions.simulateICloudPlaceholders
            simulateLargeLibrary = environment.debugOptions.simulateLargeLibrary
            loadSampleLibrary()
        }
        .onChange(of: simulateLimitedAccess) { newValue in
            environment.simulateLimitedAccess(newValue)
        }
        .onChange(of: simulateICloudOnly) { newValue in
            environment.simulateICloudPlaceholders(newValue)
        }
        .onChange(of: simulateLargeLibrary) { newValue in
            environment.simulateLargeLibrary(newValue)
        }
    }

    private func loadSampleLibrary() {
        do {
            sampleAssets = try SampleLibraryLoader.load()
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func applySampleLibrary() {
        guard let mockRepository = environment.photoLibrary as? MockPhotoLibraryRepository else {
            loadError = String(localized: "debug_panel_mock_warning")
            return
        }
        let assets = sampleAssets.map { $0.makeMockAsset() }
        mockRepository.replaceAssets(with: assets)
        loadError = nil
    }
}
