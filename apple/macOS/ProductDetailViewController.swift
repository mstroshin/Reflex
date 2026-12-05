import AppKit
import InventoryCore

final class ProductDetailViewController: NSViewController, NSTextFieldDelegate {
    let model: InventoryDetailViewModel
    private let close: @MainActor () -> Void

    private let name = NSTextField(labelWithString: "")
    private let savedQuantity = NSTextField(labelWithString: "")
    private let quantityField = NSTextField()
    private let decrementButton = NSButton()
    private let incrementButton = NSButton()
    private let errorLabel = NSTextField(wrappingLabelWithString: "")
    private let saveButton = NSButton(title: "Save quantity", target: nil, action: nil)
    /// The quantity last written to the field, so typing is not overwritten by its own echo.
    private var renderedQuantity: Int?

    init(model: InventoryDetailViewModel, close: @escaping @MainActor () -> Void) {
        self.model = model
        self.close = close
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        name.font = .preferredFont(forTextStyle: .largeTitle)
        name.lineBreakMode = .byTruncatingTail

        let savedTitle = NSTextField(labelWithString: "Saved quantity")
        savedTitle.textColor = .secondaryLabelColor
        savedQuantity.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let saved = NSStackView(views: [savedTitle, savedQuantity])

        configure(decrementButton, symbol: "minus", label: "Decrease quantity", action: #selector(decrement))
        configure(incrementButton, symbol: "plus", label: "Increase quantity", action: #selector(increment))
        quantityField.alignment = .center
        quantityField.font = .monospacedDigitSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .title2).pointSize, weight: .semibold)
        quantityField.bezelStyle = .roundedBezel
        quantityField.controlSize = .large
        quantityField.delegate = self
        quantityField.setAccessibilityLabel("Quantity")
        quantityField.widthAnchor.constraint(equalToConstant: 96).isActive = true
        let stepper = NSStackView(views: [decrementButton, quantityField, incrementButton])
        stepper.spacing = 10

        errorLabel.textColor = .systemRed

        saveButton.bezelStyle = .glass
        saveButton.tintProminence = .primary
        saveButton.controlSize = .large
        saveButton.keyEquivalent = "\r"
        saveButton.target = self
        saveButton.action = #selector(save)

        let content = NSStackView(views: [name, saved, stepper, errorLabel, saveButton])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 16
        content.setCustomSpacing(24, after: saved)
        content.edgeInsets = NSEdgeInsets(top: 24, left: 32, bottom: 24, right: 32)
        content.setHuggingPriority(.defaultHigh, for: .vertical)

        let container = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: container.topAnchor),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            content.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor),
            content.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor),
        ])
        view = container
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        trackChanges { [weak self] in self?.render() }
    }

    private func render() {
        let state = model.state
        name.stringValue = state.product.name
        savedQuantity.stringValue = state.product.quantity.formatted()
        if state.quantity != renderedQuantity {
            if Int(quantityField.stringValue) != state.quantity {
                quantityField.stringValue = String(state.quantity)
            }
            renderedQuantity = state.quantity
        }
        decrementButton.isEnabled = state.canDecrement
        incrementButton.isEnabled = state.canIncrement
        errorLabel.stringValue = state.error ?? ""
        errorLabel.isHidden = state.error == nil
        saveButton.isEnabled = state.canSave
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let quantity = Int(quantityField.stringValue) else { return }
        model.send(action: .setQuantity(quantity))
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        // Drop text the Core did not accept, such as an empty field.
        quantityField.stringValue = String(model.state.quantity)
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    @objc private func decrement() {
        model.send(action: .decrement)
    }

    @objc private func increment() {
        model.send(action: .increment)
    }

    @objc private func save() {
        model.send(action: .save)
    }

    private func configure(_ button: NSButton, symbol: String, label: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.bezelStyle = .glass
        button.borderShape = .circle
        button.controlSize = .large
        button.target = self
        button.action = action
        button.toolTip = label
    }
}
