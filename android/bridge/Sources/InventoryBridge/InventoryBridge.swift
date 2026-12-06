// FoundationEssentials keeps Foundation and its ICU data out of the APK.
import FoundationEssentials
import InventoryCore
import InventoryIntrospection
import InventoryStorage

/// A product as the Android screens show it.
public struct ProductRow: Sendable {
    public let id: String
    public let name: String
    public let quantity: Int

    init(_ product: Product) {
        id = product.id
        name = product.name
        quantity = product.quantity
    }
}

/// The list screen's state, copied out of the Core for Kotlin.
public struct ListScreen: Sendable {
    public let products: [ProductRow]
    public let error: String?
}

/// The detail screen's state, copied out of the Core for Kotlin.
public struct DetailScreen: Sendable {
    public let product: ProductRow
    public let quantity: Int
    public let error: String?
    public let canDecrement: Bool
    public let canIncrement: Bool
    public let canSave: Bool
}

/// The Swift Core for the Android app, exported to Java by jextract. (The class cannot be named
/// `InventoryBridge`: jextract names the module's own Java class after the module.)
///
/// The Core is main-actor isolated, and so is every method here: the Kotlin host calls them on the
/// app's main thread, and hops there for debug requests. `MainActor.assumeIsolated` checks that.
public final class InventorySession: Sendable {
    private let app: InventoryApp
    private let reply: @MainActor (String) -> String

    /// - Parameters:
    ///   - directory: Where the inventory file lives, such as the app's files directory.
    ///   - reset: Deletes the stored inventory first, so the app starts from the seed. Debug builds only.
    ///   - saveFailures: Makes this many saves fail before they succeed. Debug builds only.
    public init(directory: String, reset: Bool, saveFailures: Int) {
        let directory = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent("Reflex", isDirectory: true)
        if reset {
            try? FileManager.default.removeItem(at: directory)
        }
        (app, reply) = MainActor.assumeIsolated {
            var repository: any InventoryRepository = FileInventoryRepository(directory: directory)
            if saveFailures > 0 {
                repository = SaveFailureInjector(wrapping: repository, failures: saveFailures)
            }
            let app = InventoryApp(repository: repository)
            return (app, app.introspectionReply())
        }
    }

    public func list() -> ListScreen {
        MainActor.assumeIsolated {
            let state = app.navigator.list.state
            return ListScreen(products: state.products.map(ProductRow.init), error: state.error)
        }
    }

    /// The open product, or nil while the list is showing.
    public func detail() -> DetailScreen? {
        MainActor.assumeIsolated {
            guard let state = app.navigator.detail?.state else { return nil }
            return DetailScreen(
                product: ProductRow(state.product),
                quantity: state.quantity,
                error: state.error,
                canDecrement: state.canDecrement,
                canIncrement: state.canIncrement,
                canSave: state.canSave
            )
        }
    }

    public func reload() {
        MainActor.assumeIsolated { app.navigator.list.send(action: .reload) }
    }

    public func openProduct(id: String) {
        MainActor.assumeIsolated { app.navigator.list.send(action: .openProduct(id: id)) }
    }

    public func decrement() {
        MainActor.assumeIsolated { app.navigator.detail?.send(action: .decrement) }
    }

    public func increment() {
        MainActor.assumeIsolated { app.navigator.detail?.send(action: .increment) }
    }

    public func setQuantity(_ quantity: Int) {
        MainActor.assumeIsolated { app.navigator.detail?.send(action: .setQuantity(quantity)) }
    }

    public func save() {
        MainActor.assumeIsolated { app.navigator.detail?.send(action: .save) }
    }

    public func goBack() {
        MainActor.assumeIsolated { app.navigator.send(action: .goBack) }
    }

    /// Answers one debug introspection request line, as every other host does.
    public func introspect(_ request: String) -> String {
        MainActor.assumeIsolated { reply(request) }
    }
}
