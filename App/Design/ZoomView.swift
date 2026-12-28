import SwiftUI
import UIKit

/// Bild zum Vergrößern: zwei Finger, Doppeltippen, sanftes Zurückfedern. Nutzt das System-Scrollen.
struct ZoomView: UIViewRepresentable {
    let image: UIImage
    /// hervorgehobene Zeile (Höhe 0…1)
    var highlight: ClosedRange<Double>?
    /// Startvergrößerung passend zur Höhe (lange, breite Pläne)
    var fillHeight = false
    var onTap: () -> Void = {}

    func makeUIView(context: Context) -> ZoomScrollView {
        let v = ZoomScrollView(image: image, highlight: highlight, fillHeight: fillHeight)
        v.onTap = onTap
        return v
    }

    func updateUIView(_ view: ZoomScrollView, context: Context) { view.onTap = onTap }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    var onTap: () -> Void = {}
    private let picture: UIImageView
    private let marker = UIView()
    /// Linien über und unter der Zeile
    private let edges = [UIView(), UIView()]
    private let highlight: ClosedRange<Double>?
    private let fillHeight: Bool
    private var laidOutFor = CGSize.zero

    init(image: UIImage, highlight: ClosedRange<Double>?, fillHeight: Bool) {
        picture = UIImageView(image: image)
        self.highlight = highlight
        self.fillHeight = fillHeight
        super.init(frame: .zero)
        delegate = self
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        picture.isUserInteractionEnabled = false
        addSubview(picture)
        marker.backgroundColor = UIColor(Theme.sky).withAlphaComponent(0.07)
        for e in edges {
            e.backgroundColor = UIColor(Theme.sky)
            marker.addSubview(e)
        }
        marker.isHidden = highlight == nil
        picture.addSubview(marker)
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        double.numberOfTapsRequired = 2
        addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: self, action: #selector(tapped))
        single.require(toFail: double)
        addGestureRecognizer(single)
        isAccessibilityElement = true
        accessibilityLabel = "Bild, zum Vergrößern doppeltippen"
        accessibilityTraits = .image
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("nicht benutzt") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let size = picture.image?.size, bounds.width > 0, bounds.height > 0, size.width > 0, size.height > 0 else { return }
        if laidOutFor != bounds.size {
            laidOutFor = bounds.size
            minimumZoomScale = 1
            maximumZoomScale = 1
            zoomScale = 1
            picture.frame = CGRect(origin: .zero, size: size)
            contentSize = size
            if let highlight {
                marker.frame = CGRect(x: 0, y: size.height * highlight.lowerBound, width: size.width, height: size.height * (highlight.upperBound - highlight.lowerBound))
                let thick = max(1, size.width / 800)
                edges[0].frame = CGRect(x: 0, y: 0, width: size.width, height: thick)
                edges[1].frame = CGRect(x: 0, y: marker.bounds.height - thick, width: size.width, height: thick)
            }
            let fit = min(bounds.width / size.width, bounds.height / size.height)
            minimumZoomScale = fit
            maximumZoomScale = max(fit * 6, 1)
            let start = fillHeight ? min(max(fit, bounds.height * 0.62 / size.height), fit * 3) : fit
            zoomScale = start
            if let highlight, fillHeight {
                let y = size.height * start * (highlight.lowerBound + highlight.upperBound) / 2 - bounds.height / 2
                contentOffset = CGPoint(x: 0, y: min(max(0, y), max(0, size.height * start - bounds.height)))
            }
        }
        center()
    }

    /// Kleinere Bilder in der Mitte halten.
    private func center() {
        contentInset = UIEdgeInsets(
            top: max(0, (bounds.height - contentSize.height) / 2), left: max(0, (bounds.width - contentSize.width) / 2), bottom: 0, right: 0
        )
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { center() }

    @objc private func tapped() { onTap() }

    @objc private func doubleTapped(_ g: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale * 1.05 {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let p = g.location(in: picture)
            let scale = min(maximumZoomScale, minimumZoomScale * 2.5)
            let w = bounds.width / scale
            let h = bounds.height / scale
            zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
        }
    }
}
