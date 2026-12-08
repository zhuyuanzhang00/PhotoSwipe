import SwiftUI
import UIKit

/// Pinch-zoom wrapper around a photo. Fit-to-screen is zoom scale 1; max is 4x.
/// UIScrollView keeps the pinch centered on the gesture, pans while zoomed,
/// rubber-bands below fit, and accepts trackpad pinch on iPad.
struct ZoomableImageScrollView: UIViewRepresentable {
    let image: UIImage
    @Binding var isZoomed: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isZoomed: $isZoomed)
    }

    func makeUIView(context: Context) -> ZoomScrollView {
        let view = ZoomScrollView()
        view.zoomHandler = context.coordinator
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.setImage(image)
        return view
    }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        context.coordinator.isZoomed = $isZoomed
        view.zoomHandler = context.coordinator
        view.setImage(image)
    }

    final class Coordinator {
        var isZoomed: Binding<Bool>

        init(isZoomed: Binding<Bool>) {
            self.isZoomed = isZoomed
        }

        func setZoomed(_ zoomed: Bool) {
            if isZoomed.wrappedValue != zoomed {
                isZoomed.wrappedValue = zoomed
            }
        }
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView = UIImageView()
    private var currentImage: UIImage?
    private var fittedSize: CGSize = .zero
    private let fitScale: CGFloat = 1
    private let maxScale: CGFloat = 4
    private let zoomedThreshold: CGFloat = 1.01

    var zoomHandler: ZoomableImageScrollView.Coordinator?

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        backgroundColor = .clear
        minimumZoomScale = fitScale
        maximumZoomScale = maxScale
        bouncesZoom = true
        bounces = true
        alwaysBounceHorizontal = false
        alwaysBounceVertical = false
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        delaysContentTouches = false
        clipsToBounds = true
        isMultipleTouchEnabled = true
        setPanningEnabled(false)

        if let pinch = pinchGestureRecognizer {
            pinch.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.direct.rawValue),
                NSNumber(value: UITouch.TouchType.indirect.rawValue),
                NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)
            ]
        }

        imageView.contentMode = .scaleToFill
        imageView.isUserInteractionEnabled = true
        imageView.clipsToBounds = true
        imageView.accessibilityIdentifier = "zoomable-photo-image"
        accessibilityIdentifier = "zoomable-photo"
        addSubview(imageView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setImage(_ image: UIImage) {
        let isSameInstance = currentImage === image
        let sizeChanged = currentImage?.size != image.size
        currentImage = image
        imageView.image = image

        if isSameInstance || isZooming || zoomScale > zoomedThreshold {
            return
        }

        if sizeChanged || fittedSize == .zero {
            layoutFittedImage()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !isZooming, zoomScale <= zoomedThreshold {
            layoutFittedImage()
        } else {
            centerImage()
        }
    }

    private func layoutFittedImage() {
        guard !isZooming, currentImage != nil, bounds.width > 0, bounds.height > 0 else { return }
        let fitted = aspectFitSize(currentImage?.size ?? .zero, in: bounds.size)
        let needsLayout = fittedSize != fitted || imageView.bounds.size != fitted || zoomScale != fitScale
        guard needsLayout else {
            centerImage()
            return
        }

        fittedSize = fitted
        zoomScale = fitScale
        imageView.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        centerImage()
        setPanningEnabled(false)
        zoomHandler?.setZoomed(false)
    }

    private func setPanningEnabled(_ enabled: Bool) {
        isScrollEnabled = enabled
        panGestureRecognizer.isEnabled = enabled
    }

    private func aspectFitSize(_ imageSize: CGSize, in bounds: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    private func centerImage() {
        let extraX = max((bounds.width - contentSize.width) * 0.5, 0)
        let extraY = max((bounds.height - contentSize.height) * 0.5, 0)
        contentInset = UIEdgeInsets(top: extraY, left: extraX, bottom: extraY, right: extraX)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView.image == nil ? nil : imageView
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        zoomHandler?.setZoomed(true)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerImage()
        let zoomed = isZooming || zoomScale > zoomedThreshold
        setPanningEnabled(zoomScale > zoomedThreshold)
        zoomHandler?.setZoomed(zoomed)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        if scale <= zoomedThreshold {
            if abs(zoomScale - fitScale) > 0.001 {
                setZoomScale(fitScale, animated: true)
            }
            setPanningEnabled(false)
            zoomHandler?.setZoomed(false)
        } else {
            setPanningEnabled(true)
            zoomHandler?.setZoomed(true)
        }
    }
}
