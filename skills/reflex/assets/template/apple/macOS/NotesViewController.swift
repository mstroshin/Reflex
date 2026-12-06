import AppCore
import AppKit

/// The sidebar: the `notes` screen. Selecting a note opens it in the Core, and the selection follows
/// the note the Core has open. The field at the bottom types a new note; Return or + adds it.
final class NotesViewController: NSViewController, NSTableViewDelegate, NSTextFieldDelegate {
    private enum Section {
        case main
    }

    private enum Item: Hashable {
        case error(String)
        case note(Note.ID)
    }

    private let navigator: AppNavigator
    private let tableView = NSTableView()
    private let draftField = NSTextField()
    private let addButton = NSButton()
    private var dataSource: NSTableViewDiffableDataSource<Section, Item>!
    private var notes: [Note.ID: Note] = [:]
    private var isApplyingSelection = false

    init(navigator: AppNavigator) {
        self.navigator = navigator
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        tableView.addTableColumn(NSTableColumn(identifier: .init("note")))
        tableView.headerView = nil
        tableView.style = .sourceList
        tableView.delegate = self
        tableView.setAccessibilityLabel("Notes")
        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        dataSource = NSTableViewDiffableDataSource(tableView: tableView) { [unowned self] tableView, _, _, item in
            cell(for: item, in: tableView)
        }

        draftField.placeholderString = "New note"
        draftField.bezelStyle = .roundedBezel
        draftField.controlSize = .large
        draftField.delegate = self
        draftField.target = self
        draftField.action = #selector(add)
        draftField.setAccessibilityLabel("New note")

        addButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Add the note")
        addButton.bezelStyle = .glass
        addButton.borderShape = .circle
        addButton.tintProminence = .primary
        addButton.controlSize = .large
        addButton.target = self
        addButton.action = #selector(add)
        addButton.toolTip = "Add the note"

        let composer = NSStackView(views: [draftField, addButton])
        composer.spacing = 8
        composer.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 12, right: 12)
        addButton.setContentHuggingPriority(.required, for: .horizontal)

        let content = NSStackView(views: [scrollView, composer])
        content.orientation = .vertical
        content.spacing = 0
        content.setHuggingPriority(.defaultLow, for: .vertical)
        scrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        view = content
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        trackChanges { [weak self] in self?.render() }
    }

    private func render() {
        let state = navigator.notes.state
        let openID: Note.ID? = switch navigator.stack.last {
        case .note(let model)?: model.state.note.id
        case nil: nil
        }
        let previous = notes
        notes = Dictionary(uniqueKeysWithValues: state.notes.map { ($0.id, $0) })

        var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
        snapshot.appendSections([.main])
        if let error = state.error {
            snapshot.appendItems([.error(error)])
        }
        snapshot.appendItems(state.notes.map { .note($0.id) })
        snapshot.reloadItems(state.notes.filter { note in previous[note.id].map { $0 != note } ?? false }.map { .note($0.id) })
        dataSource.apply(snapshot, animatingDifferences: false)

        isApplyingSelection = true
        if let openID, let row = dataSource.row(forItemIdentifier: .note(openID)) {
            tableView.selectRowIndexes([row], byExtendingSelection: false)
        } else {
            tableView.deselectAll(nil)
        }
        isApplyingSelection = false

        // Write the draft only when it differs, so typing is not overwritten by its own echo.
        if draftField.stringValue != state.draft {
            draftField.stringValue = state.draft
        }
        addButton.isEnabled = state.canAdd
    }

    func controlTextDidChange(_ notification: Notification) {
        navigator.notes.send(action: .setDraft(draftField.stringValue))
    }

    @objc private func add() {
        navigator.notes.send(action: .add)
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .note = dataSource.itemIdentifier(forRow: row) { true } else { false }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isApplyingSelection else { return }
        let row = tableView.selectedRow
        if row >= 0, case .note(let id) = dataSource.itemIdentifier(forRow: row) {
            navigator.notes.send(action: .openNote(id: id))
        } else if !navigator.stack.isEmpty {
            navigator.send(action: .goBack)
        }
    }

    private func cell(for item: Item, in tableView: NSTableView) -> NSView {
        let identifier = NSUserInterfaceItemIdentifier("NoteCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? NoteCell ?? NoteCell(identifier: identifier)
        switch item {
        case .note(let id):
            cell.show(notes[id]?.text ?? "", isError: false)
        case .error(let message):
            cell.show(message, isError: true)
        }
        return cell
    }
}

private final class NoteCell: NSTableCellView {
    private let label = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        textField = label
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ text: String, isError: Bool) {
        label.stringValue = text
        label.textColor = isError ? .systemRed : .labelColor
    }
}
