import SwiftUI
import Photos

struct SwipeCardView<Content: View>: View {
    enum SwipeDirection {
        case left, right, up, down, none
    }

    let asset: PHAsset
    var isDragEnabled: Bool
    var onNavigateNext: () -> Void
    var onNavigatePrev: () -> Void
    var onQueueDelete: () -> Void
    var onFavorite: () -> Void
    var content: () -> Content

    @State private var offset: CGSize = .zero
    @State private var rotation: Double = 0
    @State private var activeDirection: SwipeDirection = .none
    @State private var isAnimatingOut = false
    @State private var assetIdentifier: String = ""
    @State private var pendingReset = false

    private let throwDistance: CGFloat = 120
    private let velocityThreshold: CGFloat = 900

    var body: some View {
        content()
            .overlay(indicators)
            .offset(offset)
            .rotationEffect(.degrees(rotation))
            .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.9, blendDuration: 0.1), value: offset)
            .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.9, blendDuration: 0.1), value: rotation)
            .highPriorityGesture(dragGesture())
            .accessibilityIdentifier("swipe.card")
            .accessibilityHint(String(localized: "accessibility_swipe_card_hint"))
            .accessibilityValue(asset.localIdentifier)
            .accessibilityElement(children: .contain)
            .onAppear {
                assetIdentifier = asset.localIdentifier
            }
            .onChange(of: asset.localIdentifier) { newValue in
                assetIdentifier = newValue
                pendingReset = false
                resetState(animated: false)
                isAnimatingOut = false
            }
    }

    private func dragGesture() -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .local)
            .onChanged { value in
                guard isDragEnabled, !isAnimatingOut else { return }
                offset = value.translation
                rotation = rotationAngle(for: offset)
                activeDirection = direction(for: offset)
            }
            .onEnded { value in
                guard isDragEnabled else {
                    resetState(animated: true)
                    return
                }
                handleDragEnd(value: value)
            }
    }

    private func handleDragEnd(value: DragGesture.Value) {
        guard !isAnimatingOut else { return }
        let translation = value.translation
        let predicted = value.predictedEndTranslation

        let decision = determineDecision(translation: translation, predicted: predicted)

        switch decision {
        case .left:
            commit(to: .left, predicted: predicted) {
                onNavigatePrev()
            }
        case .right:
            commit(to: .right, predicted: predicted) {
                onNavigateNext()
            }
        case .down:
            commit(to: .down, predicted: predicted) {
                onQueueDelete()
            }
        case .up:
            commit(to: .up, predicted: predicted) {
                onFavorite()
            }
        case .none:
            resetState(animated: true)
        }
    }

    private func determineDecision(translation: CGSize, predicted: CGSize) -> SwipeDirection {
        let absTranslationX = abs(translation.width)
        let absTranslationY = abs(translation.height)
        let absPredictedX = abs(predicted.width)
        let absPredictedY = abs(predicted.height)

        let horizontalMomentum = max(absTranslationX, absPredictedX)
        let verticalMomentum = max(absTranslationY, absPredictedY)
        let horizontalVelocity = abs(predicted.width - translation.width)
        let verticalVelocity = abs(predicted.height - translation.height)

        if verticalMomentum > throwDistance || verticalVelocity > velocityThreshold {
            if translation.height >= 0 {
                return .down
            } else {
                return .up
            }
        }

        if horizontalMomentum > throwDistance || horizontalVelocity > velocityThreshold {
            return translation.width >= 0 ? .right : .left
        }

        return .none
    }

    private func commit(to direction: SwipeDirection, predicted: CGSize, completion: @escaping () -> Void) {
        isAnimatingOut = true
        pendingReset = true
        let targetOffset = targetOffset(for: direction, predicted: predicted)
        let targetRotation = rotationForCommit(direction: direction)
        withAnimation(.interpolatingSpring(stiffness: 180, damping: 20)) {
            offset = targetOffset
            rotation = targetRotation
            activeDirection = direction
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            completion()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if pendingReset {
                    resetState(animated: true)
                    pendingReset = false
                    isAnimatingOut = false
                }
            }
        }
    }

    private func resetState(animated: Bool) {
        let work = {
            offset = .zero
            rotation = 0
            activeDirection = .none
            pendingReset = false
            isAnimatingOut = false
        }
        if animated {
            withAnimation(.interactiveSpring(response: 0.3, dampingFraction: 0.82, blendDuration: 0.15), work)
        } else {
            work()
        }
    }

    private func rotationAngle(for offset: CGSize) -> Double {
        let raw = Double(offset.width / 18)
        return max(-15, min(15, raw))
    }

    private func direction(for offset: CGSize) -> SwipeDirection {
        let absX = abs(offset.width)
        let absY = abs(offset.height)
        if absX > absY {
            return offset.width >= 0 ? .right : .left
        } else if absY > 0 {
            return offset.height >= 0 ? .down : .up
        }
        return .none
    }

    private func indicatorOpacity(for direction: SwipeDirection) -> Double {
        switch direction {
        case .right:
            return Double(min(1, max(0, offset.width / throwDistance)))
        case .left:
            return Double(min(1, max(0, -offset.width / throwDistance)))
        case .down:
            return Double(min(1, max(0, offset.height / throwDistance)))
        case .up:
            return Double(min(1, max(0, -offset.height / throwDistance)))
        case .none:
            return 0
        }
    }

    @ViewBuilder
    private var indicators: some View {
        ZStack {
            indicator(image: "arrow.left", alignment: .leading, color: .secondary, opacity: indicatorOpacity(for: .left))
            indicator(image: "arrow.right", alignment: .trailing, color: .secondary, opacity: indicatorOpacity(for: .right))
            indicator(image: "arrow.down", alignment: .bottom, color: .red.opacity(0.8), opacity: indicatorOpacity(for: .down))
            indicator(image: "star.fill", alignment: .top, color: .yellow.opacity(0.85), opacity: indicatorOpacity(for: .up))
        }
    }

    @ViewBuilder
    private func indicator(image: String, alignment: Alignment, color: Color, opacity: Double) -> some View {
        Image(systemName: image)
            .font(.system(size: 42, weight: .semibold))
            .foregroundStyle(color)
            .padding(24)
            .opacity(opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    private func targetOffset(for direction: SwipeDirection, predicted: CGSize) -> CGSize {
        switch direction {
        case .left:
            return CGSize(width: -max(600, abs(predicted.width) + 200), height: offset.height)
        case .right:
            return CGSize(width: max(600, abs(predicted.width) + 200), height: offset.height)
        case .down:
            return CGSize(width: offset.width, height: max(800, abs(predicted.height) + 200))
        case .up:
            return CGSize(width: offset.width, height: -max(800, abs(predicted.height) + 200))
        case .none:
            return .zero
        }
    }

    private func rotationForCommit(direction: SwipeDirection) -> Double {
        switch direction {
        case .left:
            return -22
        case .right:
            return 22
        default:
            return 0
        }
    }
}
