#if canImport(Observation)
import Observation
#endif

@MainActor
#if canImport(Observation)
@Observable
#endif
public final class InventoryListViewModel {
    public struct State: Equatable, Sendable {
        public fileprivate(set) var products: [Product] = []
        public fileprivate(set) var error: String?
    }

    public enum Action: Sendable {
        case reload
        case openProduct(id: String)
    }

    private enum Message {
        case viewAction(Action)
        case loaded([Product])
        case loadFailed
        case productSaved(Product)
    }

    private enum Effect {
        case load
        case open(Product)
    }

    public private(set) var state = State()

    private let repository: any InventoryRepository
    private let open: @MainActor (Product) -> Void

    init(repository: any InventoryRepository, open: @escaping @MainActor (Product) -> Void) {
        self.repository = repository
        self.open = open
        send(action: .reload)
    }

    public func send(action: Action) {
        switch update(state: &state, message: .viewAction(action)) {
        case .load:
            do {
                let products = try repository.loadProducts()
                _ = update(state: &state, message: .loaded(products))
            } catch {
                _ = update(state: &state, message: .loadFailed)
            }
        case .open(let product):
            open(product)
        case nil:
            break
        }
    }

    func productSaved(_ product: Product) {
        _ = update(state: &state, message: .productSaved(product))
    }

    private func update(state: inout State, message: Message) -> Effect? {
        switch message {
        case .viewAction(.reload):
            return .load
        case .viewAction(.openProduct(let id)):
            return state.products.first { $0.id == id }.map(Effect.open)
        case .loaded(let products):
            state = State(products: products)
        case .loadFailed:
            state.error = "Couldn’t load inventory."
        case .productSaved(let product):
            if let index = state.products.firstIndex(where: { $0.id == product.id }) {
                state.products[index] = product
            }
        }
        return nil
    }
}
