#if canImport(Observation)
import Observation
#endif

public struct Product: Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let quantity: Int

    public init(id: String, name: String, quantity: Int) {
        self.id = id
        self.name = name
        self.quantity = quantity
    }
}

#if !hasFeature(Embedded)
// Embedded Swift has no Codable. Hosts with a file system store products as JSON.
extension Product: Codable {}
#endif

@MainActor
public protocol InventoryRepository: AnyObject {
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
#if canImport(Observation)
@Observable
#endif
public final class InventoryNavigator {
    public enum Action: Sendable {
        case goBack
    }

    public private(set) var detail: InventoryDetailViewModel?
    #if canImport(Observation)
    @ObservationIgnored public private(set) lazy var list = makeList()
    #else
    public private(set) lazy var list = makeList()
    #endif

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

    private func makeList() -> InventoryListViewModel {
        InventoryListViewModel(repository: repository, open: callback(self) { $0.open($1) })
    }

    private func open(_ product: Product) {
        guard detail == nil else { return }
        detail = InventoryDetailViewModel(
            product: product,
            repository: repository,
            productSaved: callback(self) { $0.list.productSaved($1) }
        )
    }
}

/// Calls `body` with `owner` for as long as the owner exists.
///
/// Embedded Swift has no weak references, so there the callback keeps the owner alive.
/// The web host creates one `InventoryApp` for the lifetime of the page.
@MainActor
func callback<Owner: AnyObject, Value>(
    _ owner: Owner, _ body: @escaping @MainActor (Owner, Value) -> Void
) -> @MainActor (Value) -> Void {
    #if hasFeature(Embedded)
    return { body(owner, $0) }
    #else
    return { [weak owner] value in
        if let owner { body(owner, value) }
    }
    #endif
}
