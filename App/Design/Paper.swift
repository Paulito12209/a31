import SwiftUI
import UIKit

/// Maße des linierten Blatts.
enum Paper {
    /// Zeilenabstand bei normaler Schriftgröße
    static let line: CGFloat = 24
    /// Randlinie und Beginn der Schrift, vom linken Bildschirmrand
    static let margin: CGFloat = 28
    static let textLeading: CGFloat = 44
}

extension View {
    /// Linien und Randlinie hinter dem Inhalt einer Scroll-Ansicht. Sie scrollen mit
    /// und reichen oben und unten weit genug hinaus, auch hinter Statusleiste und Leisten.
    func ruledPaper(line: CGFloat) -> some View {
        background {
            PaperRules(line: line)
                .padding(.vertical, -line * 40)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Wischen vom linken Rand geht auch ohne die Navigationsleiste von iOS zurück.
    func swipeBackWithoutBar() -> some View { background(SwipeBack().accessibilityHidden(true)) }

    /// Helle schwebende Fläche auf dem Blatt.
    func paperPill() -> some View {
        background(Theme.surface, in: Capsule()).overlay(Capsule().strokeBorder(Theme.paperBorder))
    }
}

/// Eine Ebene, die sich wiederholt: bleibt auch bei sehr langen Notizen scharf und braucht kaum Speicher.
private struct PaperRules: UIViewRepresentable {
    let line: CGFloat

    func makeUIView(context: Context) -> RulesView { RulesView() }
    func updateUIView(_ view: RulesView, context: Context) { view.line = line }

    final class RulesView: UIView {
        private let rows = CAReplicatorLayer()
        private let rule = CALayer()
        private let margin = CALayer()
        var line: CGFloat = Paper.line { didSet { if line != oldValue { setNeedsLayout() } } }

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            rows.addSublayer(rule)
            layer.addSublayer(rows)
            layer.addSublayer(margin)
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: RulesView, _) in view.setNeedsLayout() }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("nicht benutzt") }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rows.frame = bounds
            rows.instanceCount = max(1, Int(bounds.height / line))
            rows.instanceTransform = CATransform3DMakeTranslation(0, line, 0)
            rule.frame = CGRect(x: 0, y: line - 1, width: bounds.width, height: 1)
            rule.backgroundColor = UIColor(Theme.paperLine).resolvedColor(with: traitCollection).cgColor
            margin.frame = CGRect(x: Paper.margin, y: 0, width: 1.5, height: bounds.height)
            margin.backgroundColor = UIColor(Theme.sky).cgColor
            CATransaction.commit()
        }
    }
}

private struct SwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private weak var before: UIGestureRecognizerDelegate?

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            guard let pop = navigationController?.interactivePopGestureRecognizer, pop.delegate !== self else { return }
            // Ein Eintrag ersetzt einen anderen: das Original von iOS merken, nicht den alten Eintrag
            before = (pop.delegate as? Controller)?.before ?? pop.delegate
            pop.delegate = self
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard let pop = navigationController?.interactivePopGestureRecognizer, pop.delegate === self else { return }
            pop.delegate = before
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let nav = navigationController else { return false }
            return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil
        }
    }
}
