#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
import InventoryCore

/// Stores the inventory in one JSON file. iOS, macOS, Android, Linux and Windows share it.
public final class FileInventoryRepository: InventoryRepository {
    public static let seed = [
        Product(id: "usb-c-cable", name: "USB-C Cable", quantity: 2),
        Product(id: "desk-stand", name: "Desk Stand", quantity: 0),
    ]

    private let url: URL

    public init(directory: URL) {
        url = directory.appending(path: "inventory.json")
    }

    public func loadProducts() throws -> [Product] {
        guard FileManager.default.fileExists(atPath: url.path) else { return Self.seed }
        return try JSONDecoder().decode([Product].self, from: Data(contentsOf: url))
    }

    public func save(_ product: Product) throws {
        var products = try loadProducts()
        guard let index = products.firstIndex(where: { $0.id == product.id }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        products[index] = product
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(products).write(to: url, options: .atomic)
    }
}
