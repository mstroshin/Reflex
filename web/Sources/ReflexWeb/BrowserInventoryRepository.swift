import InventoryCore
import JavaScriptKit
import ReflexJSON

/// Keeps the inventory in `localStorage` as JSON.
final class BrowserInventoryRepository: InventoryRepository {
    private static let key = "reflex.inventory"
    private static let seed = [
        Product(id: "usb-c-cable", name: "USB-C Cable", quantity: 2),
        Product(id: "desk-stand", name: "Desk Stand", quantity: 0),
    ]

    private let storage = JSObject.global.localStorage

    init(reset: Bool) {
        if reset { _ = storage.removeItem(Self.key) }
    }

    func loadProducts() throws -> [Product] {
        guard let text = storage.getItem(Self.key).string else { return Self.seed }
        guard case .array(let items) = try JSONValue(parsing: text) else { throw StorageError() }
        return try items.map { item throws(StorageError) in
            guard case .object(let fields) = item,
                  case .string(let id) = fields["id"],
                  case .string(let name) = fields["name"],
                  case .number(let number) = fields["quantity"],
                  let quantity = number.exactInt32 else { throw StorageError() }
            return Product(id: id, name: name, quantity: quantity)
        }
    }

    func save(_ product: Product) throws {
        var products = try loadProducts()
        guard let index = products.firstIndex(where: { $0.id == product.id }) else { throw StorageError() }
        products[index] = product
        let json = JSONValue.array(products.map { product in
            .object(["id": .string(product.id), "name": .string(product.name), "quantity": .integer(product.quantity)])
        })
        _ = storage.setItem(Self.key, json.serialized)
    }
}

private struct StorageError: Error {}
