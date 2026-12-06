import AppCore
import UIKit

/// The `note` screen. Delete goes to the Core; on success the Core closes this screen.
final class NoteViewController: UIViewController, RouteViewController {
    let model: NoteViewModel
    var routeID: ObjectIdentifier { ObjectIdentifier(model) }

    private let textLabel = UILabel()
    private let errorLabel = UILabel()
    private let deleteButton = UIButton(configuration: .glass())

    init(model: NoteViewModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        title = "Note"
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
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        textLabel.font = .preferredFont(forTextStyle: .title2)
        textLabel.adjustsFontForContentSizeCategory = true
        textLabel.numberOfLines = 0

        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.adjustsFontForContentSizeCategory = true
        errorLabel.textColor = .systemRed
        errorLabel.numberOfLines = 0

        deleteButton.configuration?.title = "Delete note"
        deleteButton.configuration?.image = UIImage(systemName: "trash")
        deleteButton.configuration?.imagePadding = 8
        deleteButton.configuration?.baseForegroundColor = .systemRed
        deleteButton.configuration?.buttonSize = .large
        deleteButton.tintColor = .systemRed
        deleteButton.addAction(UIAction { [weak self] _ in self?.model.send(action: .delete) }, for: .primaryActionTriggered)

        let content = UIStackView(arrangedSubviews: [textLabel, errorLabel, deleteButton])
        content.axis = .vertical
        content.alignment = .leading
        content.spacing = 20
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            content.leadingAnchor.constraint(equalTo: scrollView.readableContentGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.readableContentGuide.trailingAnchor),
        ])
    }

    /// UIKit tracks `model.state` read here and calls this again when it changes.
    override func updateProperties() {
        super.updateProperties()
        let state = model.state
        textLabel.text = state.note.text
        errorLabel.text = state.error
        errorLabel.isHidden = state.error == nil
    }
}
