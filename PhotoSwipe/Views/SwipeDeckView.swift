import SwiftUI
import UIKit

struct SwipeDeckView: View {
    @Bindable var viewModel: CurationViewModel
    var onPickDay: () -> Void
    var onFindDuplicates: () -> Void

    @Environment(\.displayScale) private var displayScale
    @State private var dragOffset: CGSize = .zero
    @State private var isFlinging = false
    @State private var isPhotoZoomed = false
    @State private var sharePayload: SharePayload?
    @State private var isPreparingShare = false

    private let swipeThreshold: CGFloat = 120

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.ignoresSafeArea()

                if let next = viewModel.nextPhoto {
                    PhotoImageView(asset: next.asset, loader: viewModel.imageLoader)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .scaleEffect(0.96)
                        .opacity(0.55)
                        .padding(cardPadding)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("preview-photo")
                }

                if let current = viewModel.currentPhoto {
                    PhotoCardView(
                        item: current,
                        progressText: viewModel.progressText,
                        loader: viewModel.imageLoader,
                        dragOffset: dragOffset,
                        canUndo: viewModel.canUndo,
                        isSharing: isPreparingShare,
                        onDelete: { fling(.delete, width: proxy.size.width) },
                        onUndo: { undoLast() },
                        onShare: { shareCurrent() },
                        isZoomed: $isPhotoZoomed
                    )
                    .id(current.id)
                    .padding(cardPadding)
                    // Keep pinch/pan on the photo while zoomed; disable card swipe.
                    .gesture(dragGesture(size: proxy.size), including: isPhotoZoomed ? .subviews : .all)
                }
            }
            .accessibilityIdentifier("swipe-deck")
            .safeAreaInset(edge: .top) {
                deckHeader
            }
            .onAppear {
                viewModel.updateCacheTarget(size: proxy.size, scale: displayScale)
            }
            .onChange(of: proxy.size) {
                viewModel.updateCacheTarget(size: proxy.size, scale: displayScale)
            }
            .onChange(of: viewModel.currentPhoto?.id) {
                isPhotoZoomed = false
                dragOffset = .zero
            }
            .onChange(of: isPhotoZoomed) {
                if isPhotoZoomed {
                    dragOffset = .zero
                }
            }
            .sheet(item: $sharePayload) { payload in
                ShareSheet(items: payload.items)
            }
        }
    }

    private var cardPadding: EdgeInsets {
        EdgeInsets(top: 8, leading: 10, bottom: 10, trailing: 10)
    }

    private var deckHeader: some View {
        HStack(spacing: 10) {
            Button(action: onPickDay) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("On This Day")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(viewModel.selectedDayTitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pick a day, currently \(viewModel.selectedDayTitle)")

            CircleIconButton(
                systemName: "square.on.square",
                label: "Find duplicate photos",
                action: onFindDuplicates
            )
            CircleIconButton(
                systemName: "calendar",
                label: "Pick a day",
                action: onPickDay
            )
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard viewModel.canSwipe, !isFlinging, !isPhotoZoomed else { return }
                if hypot(value.translation.width, value.translation.height) < 12 { return }
                dragOffset = value.translation
            }
            .onEnded { value in
                guard viewModel.canSwipe, !isFlinging, !isPhotoZoomed else {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        dragOffset = .zero
                    }
                    return
                }

                let distance = hypot(value.translation.width, value.translation.height)
                if distance < 16 {
                    if isCenterTap(start: value.startLocation, in: size) {
                        undoLast()
                    }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        dragOffset = .zero
                    }
                    return
                }

                let dx = value.predictedEndTranslation.width
                if dx < -swipeThreshold {
                    fling(.delete, width: size.width)
                } else if dx > swipeThreshold {
                    fling(.keep, width: size.width)
                } else {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    /// Circle centered on the deck whose radius is 50% of the smaller screen dimension.
    private func isCenterTap(start: CGPoint, in size: CGSize) -> Bool {
        let dx = start.x - size.width / 2
        let dy = start.y - size.height / 2
        let radius = 0.5 * min(size.width, size.height)
        return hypot(dx, dy) <= radius
    }

    private func undoLast() {
        guard viewModel.canUndo, !isFlinging else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            dragOffset = .zero
            viewModel.undoLast()
        }
    }

    private func shareCurrent() {
        guard !isPreparingShare, !isFlinging else { return }
        isPreparingShare = true
        Task {
            sharePayload = await viewModel.shareCurrentPhoto()
            isPreparingShare = false
        }
    }

    private func fling(_ action: SwipeAction, width: CGFloat) {
        guard viewModel.canSwipe, !isFlinging else { return }
        isFlinging = true

        let direction: CGFloat = action == .delete ? -1 : 1
        let haptic: UIImpactFeedbackGenerator = action == .delete
            ? UIImpactFeedbackGenerator(style: .medium)
            : UIImpactFeedbackGenerator(style: .light)
        haptic.impactOccurred()

        withAnimation(.easeOut(duration: 0.22)) {
            dragOffset = CGSize(width: direction * (width + 160), height: dragOffset.height)
        } completion: {
            viewModel.apply(action)
            dragOffset = .zero
            isFlinging = false
        }
    }
}
