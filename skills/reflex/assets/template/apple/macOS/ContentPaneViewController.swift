import AppCore
import AppKit

/// The content pane: the screen on top of the Core's stack, or a hint when the stack is empty.
final class ContentPaneViewController: NSViewController {
    private let navigator: AppNavigator
    private var shown: (id: ObjectIdentifier, controller: NSViewController)?
    private let placeholder = NSTextField(labelWithString: "Select a note")

    init(navigator: AppNavigator) {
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
        let route = navigator.stack.last
        guard route?.id != shown?.id else { return }
        shown?.controller.view.removeFromSuperview()
        shown?.controller.removeFromParent()
        shown = nil
        placeholder.isHidden = route != nil
        guard let route else { return }

        let controller = makeViewController(for: route)
        addChild(controller)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        shown = (route.id, controller)
    }

    /// The one place that maps a Core route to its screen. Add a case here for every new route.
    private func makeViewController(for route: AppNavigator.Route) -> NSViewController {
        let close: @MainActor () -> Void = { [weak self] in self?.navigator.send(action: .goBack) }
        return switch route {
        case .note(let model): NoteViewController(model: model, close: close)
        }
    }
}

/// The `note` screen. Delete goes to the Core; on success the Core closes this screen.
final class NoteViewController: NSViewController {
    let model: NoteViewModel
    private let close: @MainActor () -> Void

    private let textLabel = NSTextField(wrappingLabelWithString: "")
    private let errorLabel = NSTextField(wrappingLabelWithString: "")
    private let deleteButton = NSButton(title: "Delete note", target: nil, action: nil)

    init(model: NoteViewModel, close: @escaping @MainActor () -> Void) {
        self.model = model
        self.close = close
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        textLabel.font = .preferredFont(forTextStyle: .title1)
        textLabel.isSelectable = true
        errorLabel.textColor = .systemRed

        deleteButton.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
        deleteButton.imagePosition = .imageLeading
        deleteButton.bezelStyle = .glass
        deleteButton.controlSize = .large
        deleteButton.contentTintColor = .systemRed
        deleteButton.keyEquivalent = "\u{8}"
        deleteButton.keyEquivalentModifierMask = .command
        deleteButton.target = self
        deleteButton.action = #selector(deleteNote)

        let content = NSStackView(views: [textLabel, errorLabel, deleteButton])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 16
        content.edgeInsets = NSEdgeInsets(top: 24, left: 32, bottom: 24, right: 32)

        let container = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: container.topAnchor),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor),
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
        textLabel.stringValue = state.note.text
        errorLabel.stringValue = state.error ?? ""
        errorLabel.isHidden = state.error == nil
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    @objc private func deleteNote() {
        model.send(action: .delete)
    }
}
