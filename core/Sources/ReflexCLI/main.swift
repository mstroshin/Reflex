import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif os(Windows)
import ucrt
#endif
import InventoryCore
import InventoryIntrospection

private struct Fixture: Decodable {
    let products: [Product]
    var saveFailures: Int? = nil
}

private final class FixtureRepository: InventoryRepository {
    private var products: [Product]
    private var remainingFailures: Int

    init(fixture: Fixture) {
        products = fixture.products
        remainingFailures = fixture.saveFailures ?? 0
    }

    func loadProducts() -> [Product] { products }

    func save(_ product: Product) throws {
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw FixtureError.rejectedSave
        }
        guard let index = products.firstIndex(where: { $0.id == product.id }) else {
            throw FixtureError.unknownProduct
        }
        products[index] = product
    }
}

private enum FixtureError: Error {
    case usage, invalidFixture, rejectedSave, unknownProduct
}

private func standardError(_ message: String) {
    var stream = StandardError()
    print(message, to: &stream)
}

private struct StandardError: TextOutputStream {
    mutating func write(_ string: String) {
        FileHandle.standardError.write(Data(string.utf8))
    }
}

@MainActor
private func runSession() throws {
    let arguments = CommandLine.arguments
    guard arguments.count == 3, arguments[1] == "--fixture" else { throw FixtureError.usage }
    let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
    let fixture = try JSONDecoder().decode(Fixture.self, from: data)
    guard (fixture.saveFailures ?? 0) >= 0,
          Set(fixture.products.map(\.id)).count == fixture.products.count,
          fixture.products.allSatisfy({ !$0.id.isEmpty && !$0.name.isEmpty && (0...9_999).contains($0.quantity) }) else {
        throw FixtureError.invalidFixture
    }

    let app = InventoryApp(repository: FixtureRepository(fixture: fixture))
    let reply = app.introspectionReply()
    while let line = readLine() {
        print(reply(line))
    }
}

do {
    try MainActor.assumeIsolated(runSession)
} catch FixtureError.usage {
    standardError("Usage: reflex-swift --fixture PATH")
    exit(2)
} catch {
    standardError("Could not start fixture session: \(error)")
    exit(2)
}
