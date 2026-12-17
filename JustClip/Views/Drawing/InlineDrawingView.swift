#if os(iOS)
import PencilKit
import UIKit

/// One drawing block in the editor: a transparent PencilKit canvas laid over the
/// drawing's (hidden) line of text.
///
/// Idle, it only accepts the Pencil, so finger swipes scroll the page and the strokes
/// just sit there like part of the text. Active, it gets an outline, a Done button
/// and a handle at the bottom to change its height.
final class InlineDrawingView: UIView {
    static let minimumHeight: CGFloat = 120
    static let maximumHeight: CGFloat = 1200

    let canvas = PKCanvasView()
    var onExpand: () -> Void = {}
    var onDone: () -> Void = {}
    /// Called while the height handle moves (`isFinal == false`) and when it's released.
    var onResize: (_ height: CGFloat, _ isFinal: Bool) -> Void = { _, _ in }

    private let expandButton = UIButton(configuration: .glass())
    private let doneButton = UIButton(configuration: .glass())
    private let handle = UIView()
    private var heightAtPanStart: CGFloat = 0

    var isActive = false {
        didSet {
            guard isActive != oldValue else { return }
            updateAppearance()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = .pencilOnly
        canvas.overrideUserInterfaceStyle = .unspecified
        addSubview(canvas)

        var configuration = UIButton.Configuration.glass()
        configuration.title = String(localized: "Done")
        configuration.buttonSize = .small
        doneButton.configuration = configuration
        doneButton.addAction(UIAction { [weak self] _ in self?.onDone() }, for: .primaryActionTriggered)
        addSubview(doneButton)

        expandButton.configuration?.image = UIImage(systemName: "arrow.up.left.and.arrow.down.right")
        expandButton.accessibilityLabel = String(localized: "Expand Drawing")
        expandButton.addAction(UIAction { [weak self] _ in self?.onExpand() }, for: .primaryActionTriggered)
        addSubview(expandButton)

        handle.backgroundColor = .tintColor
        handle.layer.cornerRadius = 3
        handle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(resize(_:))))
        handle.accessibilityLabel = String(localized: "Drawing height")
        addSubview(handle)

        layer.cornerRadius = 12
        layer.borderColor = UIColor.tintColor.cgColor
        // CGColors don't follow light/dark mode by themselves.
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: InlineDrawingView, _: UITraitCollection) in
            view.layer.borderColor = UIColor.tintColor.cgColor
        }
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !isActive { setNonDrawingGestures(enabled: false, in: canvas) }
        canvas.frame = bounds
        canvas.contentSize = bounds.size
        let buttonSize = doneButton.intrinsicContentSize
        doneButton.frame = CGRect(
            x: bounds.maxX - buttonSize.width - 8,
            y: 8,
            width: buttonSize.width,
            height: buttonSize.height
        )
        expandButton.frame = CGRect(x: 8, y: 8, width: 44, height: 44)
        // A thin bar, with a taller invisible hit area for fingers.
        handle.frame = CGRect(x: bounds.midX - 22, y: bounds.maxY - 6, width: 44, height: 6)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if isActive, handle.frame.insetBy(dx: -12, dy: -14).contains(point) { return true }
        return super.point(inside: point, with: event)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if isActive, handle.frame.insetBy(dx: -12, dy: -14).contains(point) { return handle }
        return super.hitTest(point, with: event)
    }

    private func updateAppearance() {
        layer.borderWidth = isActive ? 1.5 : 0
        backgroundColor = isActive ? UIColor.secondarySystemFill.withAlphaComponent(0.25) : .clear
        expandButton.isHidden = !isActive
        doneButton.isHidden = !isActive
        handle.isHidden = !isActive
        // Fingers draw only while active (and then the system Pencil-only setting decides).
        canvas.drawingPolicy = isActive ? .default : .pencilOnly
        // While idle, PencilKit's own taps (its edit menu, selection) would swallow finger
        // taps meant for the text, so only the drawing recognizer stays on: the Pencil
        // still draws, and a finger tap reaches the text view underneath.
        setNonDrawingGestures(enabled: isActive, in: canvas)
    }

    private func setNonDrawingGestures(enabled: Bool, in view: UIView) {
        for recognizer in view.gestureRecognizers ?? [] where recognizer !== canvas.drawingGestureRecognizer {
            recognizer.isEnabled = enabled
        }
        for subview in view.subviews {
            setNonDrawingGestures(enabled: enabled, in: subview)
        }
    }

    @objc private func resize(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            heightAtPanStart = bounds.height
        case .changed, .ended:
            let proposed = heightAtPanStart + gesture.translation(in: self).y
            let height = min(max(proposed, Self.minimumHeight), Self.maximumHeight)
            onResize(height, gesture.state == .ended)
        default:
            break
        }
    }
}
#endif
