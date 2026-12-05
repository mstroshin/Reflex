import IntrospectionKit
import InventoryCore
import ReflexJSON

extension InventoryApp {
    /// Answers one introspection request line. Every live host and the headless CLI use this reply.
    public func introspectionReply() -> @MainActor (String) -> String {
        let session = IntrospectionSession(root: IntrospectionNode(name: "app", child: {
            self.navigator.introspectionNode
        }))
        return { session.reply(to: $0) }
    }
}

extension InventoryNavigator {
    fileprivate var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "inventory",
            inheritedActions: [
                IntrospectionAction("goBack", title: "Go back") { self.send(action: .goBack) },
            ],
            child: { self.detail?.introspectionNode ?? self.list.introspectionNode }
        )
    }
}

extension InventoryListViewModel {
    fileprivate var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "inventory.list",
            state: {
                var state: [String: JSONValue] = ["products": .array(self.state.products.map { $0.json })]
                if let error = self.state.error { state["error"] = .string(error) }
                return .object(state)
            },
            actions: [
                IntrospectionAction("reload", title: "Reload inventory") { self.send(action: .reload) },
                .text("openProduct", title: "Open product", field: "id") {
                    self.send(action: .openProduct(id: $0))
                },
            ]
        )
    }
}

extension InventoryDetailViewModel {
    fileprivate var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "inventory.detail",
            state: {
                let state = self.state
                var json: [String: JSONValue] = [
                    "product": state.product.json,
                    "quantity": .integer(state.quantity),
                    "canDecrement": .bool(state.canDecrement),
                    "canIncrement": .bool(state.canIncrement),
                    "canSave": .bool(state.canSave),
                ]
                if let error = state.error { json["error"] = .string(error) }
                return .object(json)
            },
            actions: [
                IntrospectionAction("decrement", title: "Decrease quantity") { self.send(action: .decrement) },
                IntrospectionAction("increment", title: "Increase quantity") { self.send(action: .increment) },
                .integer("setQuantity", title: "Set quantity", field: "quantity") {
                    self.send(action: .setQuantity($0))
                },
                IntrospectionAction("save", title: "Save quantity") { self.send(action: .save) },
            ]
        )
    }
}

extension Product {
    fileprivate var json: JSONValue {
        .object(["id": .string(id), "name": .string(name), "quantity": .integer(quantity)])
    }
}

/// Debug launch option shared by the live hosts: the first `failures` saves throw, so scenarios can
/// check the save error and the retry without a broken disk.
public final class SaveFailureInjector: InventoryRepository {
    private let repository: any InventoryRepository
    private var remainingFailures: Int

    public init(wrapping repository: any InventoryRepository, failures: Int) {
        self.repository = repository
        remainingFailures = max(failures, 0)
    }

    public func loadProducts() throws -> [Product] {
        try repository.loadProducts()
    }

    public func save(_ product: Product) throws {
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw InjectedSaveFailure()
        }
        try repository.save(product)
    }
}

private struct InjectedSaveFailure: Error {}
