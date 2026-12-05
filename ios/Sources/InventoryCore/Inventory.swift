import Observation

public struct Product: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let quantity: Int

    public init(id: String, name: String, quantity: Int) {
        self.id = id
        self.name = name
        self.quantity = quantity
    }
}

@MainActor
public protocol InventoryRepository {
    func loadProducts() throws -> [Product]
    func save(_ product: Product) throws
}

@MainActor
public final class InventoryApp {
    public let navigator: InventoryNavigator

    public init(repository: any InventoryRepository) {
        navigator = InventoryNavigator(repository: repository)
    }
}

@MainActor
@Observable
public final class InventoryNavigator {
    public enum Action {
        case goBack
    }

    public private(set) var detail: InventoryDetailViewModel?
    @ObservationIgnored public private(set) lazy var list = InventoryListViewModel(
        repository: repository,
        open: { [weak self] in self?.open($0) }
    )

    private let repository: any InventoryRepository

    init(repository: any InventoryRepository) {
        self.repository = repository
    }

    public func send(action: Action) {
        switch action {
        case .goBack:
            detail = nil
        }
    }

    private func open(_ product: Product) {
        guard detail == nil else { return }
        detail = InventoryDetailViewModel(product: product, repository: repository) { [weak self] in
            self?.list.productSaved($0)
        }
    }
}
