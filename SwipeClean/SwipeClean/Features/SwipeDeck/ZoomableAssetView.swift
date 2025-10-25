import SwiftUI
import Photos

struct ZoomableAssetView: View {
    let asset: PHAsset
    let repository: PhotoLibraryRepositoryProtocol
    var isFullscreen: Bool
    var onZoomStateChange: (Bool) -> Void = { _ in }

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var accumulatedOffset: CGSize = .zero
    @State private var isZooming = false

    var body: some View {
        PhotoAssetImageView(asset: asset, repository: repository, contentMode: isFullscreen ? .aspectFit : .aspectFill)
            .scaleEffect(scale)
            .offset(offset)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: scale)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: offset)
            .gesture(magnificationGesture())
            .gesture(panGesture())
            .onDisappear {
                resetZoom()
            }
            .onChange(of: isFullscreen) { newValue in
                if !newValue {
                    resetZoom()
                }
            }
    }

    private func magnificationGesture() -> some Gesture {
        MagnificationGesture()
            .onChanged { value in
                let delta = value / lastScale
                lastScale = value
                scale = max(1.0, min(scale * delta, 4.0))
                let zooming = scale > 1.02
                if zooming != isZooming {
                    isZooming = zooming
                    onZoomStateChange(zooming)
                }
                if scale == 1.0 {
                    offset = .zero
                    accumulatedOffset = .zero
                }
            }
            .onEnded { _ in
                lastScale = 1.0
                accumulatedOffset = offset
                if scale <= 1.02, isZooming {
                    isZooming = false
                    onZoomStateChange(false)
                }
            }
    }

    private func panGesture() -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1.0 else { return }
                offset = CGSize(width: accumulatedOffset.width + value.translation.width,
                                 height: accumulatedOffset.height + value.translation.height)
            }
            .onEnded { _ in
                accumulatedOffset = offset
            }
    }

    private func resetZoom() {
        scale = 1.0
        offset = .zero
        accumulatedOffset = .zero
        if isZooming {
            isZooming = false
            onZoomStateChange(false)
        }
    }
}
