import AppKit
import InventoryCore

/// The content pane: the product the Core has open, or a hint when none is.
final class ProductPaneViewController: NSViewController {
    private let navigator: InventoryNavigator
    private var shown: ProductDetailViewController?
    private let placeholder = NSTextField(labelWithString: "Select a product")

    init(navigator: InventoryNavigator) {
        self.navigator = navigator
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        view = NSView()
        placeholder.font = .preferredFont(forTextStyle: .title3)
        placeholder.textColor = .tertiaryLabelColor
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(placeholder)
        NSLayoutConstraint.activate([
            placeholder.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        trackChanges { [weak self] in self?.render() }
    }

    private func render() {
        let model = navigator.detail
        guard model !== shown?.model else { return }
        shown?.view.removeFromSuperview()
        shown?.removeFromParent()
        shown = nil
        placeholder.isHidden = model != nil
        guard let model else { return }

        let detail = ProductDetailViewController(model: model) { [weak self] in
            self?.navigator.send(action: .goBack)
        }
        addChild(detail)
        detail.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(detail.view)
        NSLayoutConstraint.activate([
            detail.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            detail.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            detail.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            detail.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        shown = detail
    }
}
