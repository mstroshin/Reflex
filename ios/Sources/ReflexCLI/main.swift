import Foundation
import InventoryCore
import InventoryIntrospection

private struct Fixture: Decodable {
    let products: [Product]
    var saveFailures: Int? = nil
}

@MainActor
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

do {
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
        FileHandle.standardOutput.write(reply(Data(line.utf8)) + Data([0x0A]))
    }
} catch FixtureError.usage {
    FileHandle.standardError.write(Data("Usage: reflex-swift --fixture PATH\n".utf8))
    exit(2)
} catch {
    FileHandle.standardError.write(Data("Could not start fixture session: \(error)\n".utf8))
    exit(2)
}
