import Foundation
import IntrospectionKit
import InventoryCore

extension InventoryApp {
    public func introspectionReply() -> @MainActor (Data) -> Data {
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
            state: { self.state },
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
    private struct Snapshot: Encodable {
        let product: Product
        let quantity: Int
        let error: String?
        let canDecrement: Bool
        let canIncrement: Bool
        let canSave: Bool

        init(_ state: State) {
            product = state.product
            quantity = state.quantity
            error = state.error
            canDecrement = state.canDecrement
            canIncrement = state.canIncrement
            canSave = state.canSave
        }
    }

    fileprivate var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "inventory.detail",
            state: { Snapshot(self.state) },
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
