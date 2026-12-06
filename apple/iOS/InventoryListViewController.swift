import InventoryCore
import UIKit

final class InventoryListViewController: UIViewController, UICollectionViewDelegate {
    private enum Section {
        case error, products
    }

    private enum Item: Hashable {
        case error(String)
        case product(Product.ID)
    }

    let model: InventoryListViewModel
    private var products: [Product.ID: Product] = [:]
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, Item>!

    init(model: InventoryListViewModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        title = "Inventory"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .always
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Reload inventory",
            image: UIImage(systemName: "arrow.clockwise"),
            primaryAction: UIAction { [weak self] _ in self?.model.send(action: .reload) }
        )

        let layout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .insetGrouped))
        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.keyboardDismissMode = .onDrag
        collectionView.delegate = self
        view.addSubview(collectionView)
        dataSource = makeDataSource()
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
        let previous = products
        products = Dictionary(uniqueKeysWithValues: state.products.map { ($0.id, $0) })

        var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
        if let error = state.error {
            snapshot.appendSections([.error])
            snapshot.appendItems([.error(error)], toSection: .error)
        }
        snapshot.appendSections([.products])
        snapshot.appendItems(state.products.map { .product($0.id) }, toSection: .products)
        snapshot.reconfigureItems(state.products.filter { product in previous[product.id].map { $0 != product } ?? false }.map { .product($0.id) })
        dataSource.apply(snapshot, animatingDifferences: view.window != nil)
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        if case .product = dataSource.itemIdentifier(for: indexPath) { true } else { false }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard case .product(let id) = dataSource.itemIdentifier(for: indexPath) else { return }
        model.send(action: .openProduct(id: id))
    }

    private func makeDataSource() -> UICollectionViewDiffableDataSource<Section, Item> {
        let productCell = UICollectionView.CellRegistration<UICollectionViewListCell, Product.ID> { [unowned self] cell, _, id in
            guard let product = products[id] else { return }
            var content = UIListContentConfiguration.valueCell()
            content.text = product.name
            content.secondaryText = product.quantity.formatted()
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
            case .product(let id):
                collectionView.dequeueConfiguredReusableCell(using: productCell, for: indexPath, item: id)
            case .error(let message):
                collectionView.dequeueConfiguredReusableCell(using: errorCell, for: indexPath, item: message)
            }
        }
    }
}
