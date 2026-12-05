import Foundation
import InventoryCore

struct FileInventoryRepository: InventoryRepository {
    private let url = URL.applicationSupportDirectory.appending(path: "inventory.json")
    private let seed = [
        Product(id: "usb-c-cable", name: "USB-C Cable", quantity: 2),
        Product(id: "desk-stand", name: "Desk Stand", quantity: 0),
    ]

    func loadProducts() throws -> [Product] {
        do {
            return try JSONDecoder().decode([Product].self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return seed
        }
    }

    func save(_ product: Product) throws {
        var products = try loadProducts()
        guard let index = products.firstIndex(where: { $0.id == product.id }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        products[index] = product
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(products).write(to: url, options: .atomic)
    }
}
