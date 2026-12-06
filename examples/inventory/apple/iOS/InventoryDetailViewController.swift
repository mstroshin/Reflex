import InventoryCore
import UIKit

final class InventoryDetailViewController: UIViewController, UITextFieldDelegate {
    let model: InventoryDetailViewModel

    private let savedQuantity = UILabel()
    private let quantityField = UITextField()
    private let decrementButton = UIButton(configuration: .glass())
    private let incrementButton = UIButton(configuration: .glass())
    private let errorLabel = UILabel()
    /// iOS 26 draws the title of a prominent glass button in a light shade of the button's own blue, whatever
    /// foreground color it is given, and the title is hard to read. From iOS 27 the title is white, so the
    /// button is glass there and a filled capsule with a white title on iOS 26.
    private let saveButton: UIButton = {
        if #available(iOS 27, *) {
            return UIButton(configuration: .prominentGlass())
        }
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        return UIButton(configuration: configuration)
    }()
    /// The quantity last written to the field, so typing is not overwritten by its own echo.
    private var renderedQuantity: Int?

    init(model: InventoryDetailViewModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let content = UIStackView(arrangedSubviews: [savedQuantityCard(), stepper(), errorLabel, saveButton])
        content.axis = .vertical
        content.spacing = 20
        content.setCustomSpacing(12, after: content.arrangedSubviews[1])
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)

        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0

        saveButton.configuration?.title = "Save quantity"
        saveButton.configuration?.buttonSize = .large
        saveButton.addAction(UIAction { [weak self] _ in self?.save() }, for: .primaryActionTriggered)

        let margins = scrollView.contentLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.topAnchor.constraint(equalTo: margins.topAnchor, constant: 20),
            content.bottomAnchor.constraint(equalTo: margins.bottomAnchor, constant: -20),
            content.leadingAnchor.constraint(equalTo: scrollView.readableContentGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.readableContentGuide.trailingAnchor),
        ])
    }

    /// UIKit tracks `model.state` read here and calls this again when it changes.
    override func updateProperties() {
        super.updateProperties()
        let state = model.state
        title = state.product.name
        savedQuantity.text = state.product.quantity.formatted()
        if state.quantity != renderedQuantity {
            if Int(quantityField.text ?? "") != state.quantity {
                quantityField.text = String(state.quantity)
            }
            renderedQuantity = state.quantity
        }
        decrementButton.isEnabled = state.canDecrement
        incrementButton.isEnabled = state.canIncrement
        errorLabel.text = state.error
        errorLabel.isHidden = state.error == nil
        saveButton.isEnabled = state.canSave
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        // Drop text the Core did not accept, such as an empty field.
        textField.text = String(model.state.quantity)
    }

    private func save() {
        view.endEditing(true)
        model.send(action: .save)
    }

    private func savedQuantityCard() -> UIView {
        let title = UILabel()
        title.text = "Saved quantity"
        savedQuantity.textColor = .secondaryLabel
        for label in [title, savedQuantity] {
            label.font = .preferredFont(forTextStyle: .body)
            label.adjustsFontForContentSizeCategory = true
        }
        let row = UIStackView(arrangedSubviews: [title, savedQuantity])
        row.distribution = .equalSpacing
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        row.backgroundColor = .secondarySystemGroupedBackground
        row.layer.cornerRadius = 26
        row.layer.cornerCurve = .continuous
        return row
    }

    private func stepper() -> UIView {
        decrementButton.configuration?.image = UIImage(systemName: "minus")
        decrementButton.accessibilityLabel = "Decrease quantity"
        decrementButton.addAction(UIAction { [weak self] _ in self?.model.send(action: .decrement) }, for: .primaryActionTriggered)
        incrementButton.configuration?.image = UIImage(systemName: "plus")
        incrementButton.accessibilityLabel = "Increase quantity"
        incrementButton.addAction(UIAction { [weak self] _ in self?.model.send(action: .increment) }, for: .primaryActionTriggered)
        for button in [decrementButton, incrementButton] {
            button.configuration?.buttonSize = .large
            button.widthAnchor.constraint(equalTo: button.heightAnchor).isActive = true
        }

        quantityField.font = .monospacedDigitSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .title2).pointSize, weight: .semibold)
        quantityField.textAlignment = .center
        quantityField.keyboardType = .numberPad
        quantityField.accessibilityLabel = "Quantity"
        quantityField.backgroundColor = .secondarySystemGroupedBackground
        quantityField.layer.cornerRadius = 22
        quantityField.layer.cornerCurve = .continuous
        quantityField.delegate = self
        quantityField.addAction(UIAction { [weak self] _ in self?.quantityEdited() }, for: .editingChanged)

        let row = UIStackView(arrangedSubviews: [decrementButton, quantityField, incrementButton])
        row.spacing = 12
        row.alignment = .fill
        return row
    }

    private func quantityEdited() {
        guard let quantity = Int(quantityField.text ?? "") else { return }
        model.send(action: .setQuantity(quantity))
    }
}
