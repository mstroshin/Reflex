import AppKit
import InventoryCore

/// The sidebar. Selecting a product opens it in the Core; the selection follows the Core's open product.
final class ProductListViewController: NSViewController, NSTableViewDelegate {
    private enum Section {
        case main
    }

    private enum Item: Hashable {
        case error(String)
        case product(Product.ID)
    }

    private let navigator: InventoryNavigator
    private let tableView = NSTableView()
    private var dataSource: NSTableViewDiffableDataSource<Section, Item>!
    private var products: [Product.ID: Product] = [:]
    private var isApplyingSelection = false

    init(navigator: InventoryNavigator) {
        self.navigator = navigator
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        tableView.addTableColumn(NSTableColumn(identifier: .init("product")))
        tableView.headerView = nil
        tableView.style = .sourceList
        tableView.delegate = self
        tableView.setAccessibilityLabel("Products")
        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        view = scrollView
        dataSource = NSTableViewDiffableDataSource(tableView: tableView) { [unowned self] tableView, _, _, item in
            cell(for: item, in: tableView)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        trackChanges { [weak self] in self?.render() }
    }

    private func render() {
        let state = navigator.list.state
        let openID = navigator.detail?.state.product.id
        let previous = products
        products = Dictionary(uniqueKeysWithValues: state.products.map { ($0.id, $0) })

        var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
        snapshot.appendSections([.main])
        if let error = state.error {
            snapshot.appendItems([.error(error)])
        }
        snapshot.appendItems(state.products.map { .product($0.id) })
        snapshot.reloadItems(state.products.filter { product in previous[product.id].map { $0 != product } ?? false }.map { .product($0.id) })
        dataSource.apply(snapshot, animatingDifferences: false)

        isApplyingSelection = true
        if let openID, let row = dataSource.row(forItemIdentifier: .product(openID)) {
            tableView.selectRowIndexes([row], byExtendingSelection: false)
        } else {
            tableView.deselectAll(nil)
        }
        isApplyingSelection = false
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .product = dataSource.itemIdentifier(forRow: row) { true } else { false }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isApplyingSelection else { return }
        let row = tableView.selectedRow
        if row >= 0, case .product(let id) = dataSource.itemIdentifier(forRow: row) {
            navigator.list.send(action: .openProduct(id: id))
        } else if navigator.detail != nil {
            navigator.send(action: .goBack)
        }
    }

    private func cell(for item: Item, in tableView: NSTableView) -> NSView {
        let identifier = NSUserInterfaceItemIdentifier("ProductCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? ProductCell ?? ProductCell(identifier: identifier)
        switch item {
        case .product(let id):
            let product = products[id]
            cell.show(name: product?.name ?? "", quantity: product.map { $0.quantity.formatted() } ?? "", isError: false)
        case .error(let message):
            cell.show(name: message, quantity: "", isError: true)
        }
        return cell
    }
}

private final class ProductCell: NSTableCellView {
    private let name = NSTextField(labelWithString: "")
    private let quantity = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        textField = name
        name.lineBreakMode = .byTruncatingTail
        quantity.textColor = .secondaryLabelColor
        quantity.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        quantity.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = NSStackView(views: [name, quantity])
        row.distribution = .fill
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(name: String, quantity: String, isError: Bool) {
        self.name.stringValue = name
        self.name.textColor = isError ? .systemRed : .labelColor
        self.quantity.stringValue = quantity
    }
}
