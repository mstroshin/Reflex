#if canImport(Observation)
import Observation
#endif

@MainActor
#if canImport(Observation)
@Observable
#endif
public final class InventoryDetailViewModel {
    public struct State: Equatable, Sendable {
        public fileprivate(set) var product: Product
        public fileprivate(set) var quantity: Int
        public fileprivate(set) var error: String?

        public var canDecrement: Bool { quantity > 0 }
        public var canIncrement: Bool { quantity < 9_999 }
        public var canSave: Bool { quantity != product.quantity }
    }

    public enum Action: Sendable {
        case decrement
        case increment
        case setQuantity(Int)
        case save
    }

    private enum Message {
        case viewAction(Action)
        case saved(Product)
        case saveFailed
    }

    public private(set) var state: State

    private let repository: any InventoryRepository
    private let productSaved: @MainActor (Product) -> Void

    init(product: Product, repository: any InventoryRepository, productSaved: @escaping @MainActor (Product) -> Void) {
        state = State(product: product, quantity: product.quantity)
        self.repository = repository
        self.productSaved = productSaved
    }

    public func send(action: Action) {
        guard let product = update(state: &state, message: .viewAction(action)) else { return }
        do {
            try repository.save(product)
            _ = update(state: &state, message: .saved(product))
            productSaved(product)
        } catch {
            _ = update(state: &state, message: .saveFailed)
        }
    }

    private func update(state: inout State, message: Message) -> Product? {
        switch message {
        case .viewAction(.decrement):
            if state.canDecrement {
                state.quantity -= 1
                state.error = nil
            }
        case .viewAction(.increment):
            if state.canIncrement {
                state.quantity += 1
                state.error = nil
            }
        case .viewAction(.setQuantity(let quantity)):
            guard (0...9_999).contains(quantity) else {
                state.error = "Enter a quantity from 0 to 9,999."
                return nil
            }
            state.quantity = quantity
            state.error = nil
        case .viewAction(.save):
            guard state.canSave else { return nil }
            return Product(id: state.product.id, name: state.product.name, quantity: state.quantity)
        case .saved(let product):
            state.product = product
            state.error = nil
        case .saveFailed:
            state.error = "Couldn’t save the quantity. Try again."
        }
        return nil
    }
}
