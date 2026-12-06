import AppCore
import UIKit

/// The `notes` screen: a list on `UICollectionView` with a compositional list layout and a diffable
/// data source, and a composer on Liquid Glass that rides on top of the keyboard.
final class NotesViewController: UIViewController, UICollectionViewDelegate, UITextFieldDelegate {
    private enum Section {
        case error, notes
    }

    private enum Item: Hashable {
        case error(String)
        case note(Note.ID)
    }

    let model: NotesViewModel
    private var notes: [Note.ID: Note] = [:]
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, Item>!
    private let composer = UIVisualEffectView(effect: UIGlassEffect())
    private let draftField = UITextField()
    /// iOS 26 draws the symbol of a prominent glass button in a light shade of the button's own blue, whatever
    /// foreground color it is given, and the symbol is hard to see. From iOS 27 the symbol is white, so the
    /// button is glass there and a filled capsule with a white symbol on iOS 26.
    private let addButton: UIButton = {
        if #available(iOS 27, *) {
            return UIButton(configuration: .prominentGlass())
        }
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        return UIButton(configuration: configuration)
    }()

    init(model: NotesViewModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        title = "Notes"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .always

        let layout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .insetGrouped))
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        // A list with a composer: dragging the list pulls the keyboard down.
        collectionView.keyboardDismissMode = .interactive
        collectionView.delegate = self
        view.addSubview(collectionView)
        dataSource = makeDataSource()

        draftField.placeholder = "New note"
        draftField.font = .preferredFont(forTextStyle: .body)
        draftField.adjustsFontForContentSizeCategory = true
        draftField.returnKeyType = .done
        draftField.delegate = self
        draftField.accessibilityLabel = "New note"
        draftField.addAction(UIAction { [weak self] _ in self?.draftEdited() }, for: .editingChanged)

        addButton.configuration?.image = UIImage(systemName: "plus")
        addButton.accessibilityLabel = "Add the note"
        addButton.addAction(UIAction { [weak self] _ in self?.model.send(action: .add) }, for: .primaryActionTriggered)
        addButton.setContentHuggingPriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [draftField, addButton])
        row.spacing = 12
        row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 8)
        row.translatesAutoresizingMaskIntoConstraints = false
        composer.contentView.addSubview(row)
        composer.cornerConfiguration = .capsule()
        composer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(composer)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: composer.contentView.topAnchor),
            row.bottomAnchor.constraint(equalTo: composer.contentView.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: composer.contentView.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: composer.contentView.trailingAnchor),
            composer.leadingAnchor.constraint(equalTo: view.readableContentGuide.leadingAnchor),
            composer.trailingAnchor.constraint(equalTo: view.readableContentGuide.trailingAnchor),
            composer.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -8),
            composer.heightAnchor.constraint(greaterThanOrEqualToConstant: 52),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Keep the last row scrollable above the floating composer and the keyboard.
        let covered = max(0, view.bounds.maxY - composer.frame.minY - view.safeAreaInsets.bottom) + 8
        if collectionView.contentInset.bottom != covered {
            collectionView.contentInset.bottom = covered
            collectionView.verticalScrollIndicatorInsets.bottom = covered
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        collectionView.indexPathsForSelectedItems?.forEach { collectionView.deselectItem(at: $0, animated: animated) }
    }

    /// UIKit tracks `model.state` read here and calls this again when it changes.
    override func updateProperties() {
        super.updateProperties()
        guard let dataSource else { return }
        let state = model.state
        let previous = notes
        notes = Dictionary(uniqueKeysWithValues: state.notes.map { ($0.id, $0) })

        var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
        if let error = state.error {
            snapshot.appendSections([.error])
            snapshot.appendItems([.error(error)], toSection: .error)
        }
        snapshot.appendSections([.notes])
        snapshot.appendItems(state.notes.map { .note($0.id) }, toSection: .notes)
        snapshot.reconfigureItems(state.notes.filter { note in previous[note.id].map { $0 != note } ?? false }.map { .note($0.id) })
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)

        // Write the draft only when it differs, so typing is not overwritten by its own echo.
        if draftField.text != state.draft {
            draftField.text = state.draft
        }
        addButton.isEnabled = state.canAdd
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if model.state.canAdd {
            model.send(action: .add)
        } else {
            textField.resignFirstResponder()
        }
        return false
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        if case .note = dataSource.itemIdentifier(for: indexPath) { true } else { false }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard case .note(let id) = dataSource.itemIdentifier(for: indexPath) else { return }
        view.endEditing(true)
        model.send(action: .openNote(id: id))
    }

    private func draftEdited() {
        model.send(action: .setDraft(draftField.text ?? ""))
    }

    private func makeDataSource() -> UICollectionViewDiffableDataSource<Section, Item> {
        let noteCell = UICollectionView.CellRegistration<UICollectionViewListCell, Note.ID> { [unowned self] cell, _, id in
            var content = UIListContentConfiguration.cell()
            content.text = notes[id]?.text
            content.textProperties.numberOfLines = 2
            cell.contentConfiguration = content
            cell.accessories = [.disclosureIndicator()]
        }
        let errorCell = UICollectionView.CellRegistration<UICollectionViewListCell, String> { cell, _, message in
            var content = cell.defaultContentConfiguration()
            content.text = message
            content.textProperties.color = .systemRed
            content.image = UIImage(systemName: "exclamationmark.triangle.fill")
            content.imageProperties.tintColor = .systemRed
            cell.contentConfiguration = content
        }
        return UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, item in
            switch item {
            case .note(let id):
                collectionView.dequeueConfiguredReusableCell(using: noteCell, for: indexPath, item: id)
            case .error(let message):
                collectionView.dequeueConfiguredReusableCell(using: errorCell, for: indexPath, item: message)
            }
        }
    }
}
