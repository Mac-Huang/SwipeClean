import SwiftUI
import Photos
import PhotosUI
import UIKit

struct RootContainerView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var isRequestingPermission = false
#if DEBUG
    @State private var showDebugPanel = false
#endif

    var body: some View {
        Group {
            switch environment.debugOptions.simulateLimitedAccess ? PHAuthorizationStatus.limited : environment.authorizationStatus {
            case .authorized, .limited:
                ZStack(alignment: .top) {
                    MainTabView()
                    if environment.authorizationStatus == .limited {
                        LimitedAccessBanner(isRequesting: $isRequestingPermission,
                                            manageAccess: presentLimitedLibraryPicker,
                                            requestFullAccess: requestFullAccess)
                        .padding(.horizontal)
                    }
                }
                .task {
                    await environment.refreshQueue()
                }
            case .notDetermined:
                PermissionRequestView(isRequesting: $isRequestingPermission) {
                    isRequestingPermission = true
                    Task {
                        await environment.requestAuthorization()
                        isRequestingPermission = false
                    }
                }
            case .denied, .restricted:
                PermissionDeniedView()
            @unknown default:
                PermissionDeniedView()
            }
        }
        .animation(.easeInOut, value: environment.authorizationStatus)
#if DEBUG
        .onTapGesture(count: 3) {
            showDebugPanel = true
        }
        .sheet(isPresented: $showDebugPanel) {
            NavigationView {
                DebugPanelRootView(environment: environment)
            }
        }
#endif
    }

    private func presentLimitedLibraryPicker() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let controller = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: controller)
    }

    private func requestFullAccess() {
        guard !isRequestingPermission else { return }
        isRequestingPermission = true
        Task {
            await environment.requestAuthorization()
            isRequestingPermission = false
        }
    }
}

private struct LimitedAccessBanner: View {
    @Binding var isRequesting: Bool
    let manageAccess: () -> Void
    let requestFullAccess: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(String(localized: "permission_limited_badge"))
                    .font(.callout.weight(.semibold))
                    .accessibilityIdentifier("perm.limitedBadge")
                Spacer()
            }

            HStack(spacing: 12) {
                Button(String(localized: "permission_button_manage_access")) {
                    manageAccess()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("perm.manageAccess")

                Button {
                    requestFullAccess()
                } label: {
                    if isRequesting {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .frame(maxWidth: .infinity)
                    } else {
                        Text(String(localized: "permission_button_request_full"))
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isRequesting)
                .accessibilityIdentifier("perm.requestFullAccess")
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.top)
    }
}

private struct PermissionRequestView: View {
    @Binding var isRequesting: Bool
    let onRequest: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "rectangle.stack.badge.play")
                .resizable()
                .scaledToFit()
                .frame(width: 80, height: 80)
                .foregroundColor(.accentColor)

            Text(String(localized: "permission_title_photos"))
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("permission_title_label")

            Text(String(localized: "permission_body_photos"))
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Button(action: onRequest) {
                if isRequesting {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .frame(maxWidth: .infinity)
                } else {
                    Text(String(localized: "permission_button_grant"))
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRequesting)
            .accessibilityIdentifier("permission_grant_button")

            Spacer()
        }
        .padding()
    }
}

private struct PermissionDeniedView: View {
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "lock.slash")
                .font(.system(size: 72))
                .foregroundStyle(.secondary)
            Text(String(localized: "permission_denied_title"))
                .font(.title.bold())
            Text(String(localized: "permission_denied_body"))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button(String(localized: "permission_button_open_settings")) {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            }
            .buttonStyle(.bordered)
            Spacer()
        }
        .padding()
    }
}
