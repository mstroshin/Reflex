package reflex.cli

import java.io.File
import kotlin.system.exitProcess
import kotlinx.serialization.json.*
import reflex.core.InventoryApp
import reflex.core.InventoryRepository
import reflex.core.Product
import reflex.introspection.introspectionReply

private class FixtureRepository(fixture: JsonObject) : InventoryRepository {
    private val products = fixture.getValue("products").jsonArray.map { item ->
        val product = item.jsonObject
        Product(
            id = product.getValue("id").jsonPrimitive.requiredString(),
            name = product.getValue("name").jsonPrimitive.requiredString(),
            quantity = product.getValue("quantity").jsonPrimitive.requiredInt(),
        )
    }.toMutableList()
    private var remainingFailures = fixture["saveFailures"]?.takeUnless { it == JsonNull }?.jsonPrimitive
        ?.requiredInt() ?: 0

    init {
        require(remainingFailures >= 0)
        require(products.map { it.id }.toSet().size == products.size)
        require(products.all { it.id.isNotEmpty() && it.name.isNotEmpty() && it.quantity in 0..9_999 })
    }

    override fun loadProducts(): List<Product> = products.toList()

    override fun save(product: Product) {
        if (remainingFailures > 0) {
            remainingFailures--
            error("Fixture rejected the save")
        }
        val index = products.indexOfFirst { it.id == product.id }
        check(index >= 0) { "Unknown product" }
        products[index] = product
    }

    private fun JsonPrimitive.requiredString(): String {
        require(isString)
        return content
    }

    private fun JsonPrimitive.requiredInt(): Int {
        require(!isString)
        return content.toBigDecimal().intValueExact()
    }
}

fun main(args: Array<String>) {
    if (args.size != 2 || args[0] != "--fixture") {
        System.err.println("Usage: reflex-kotlin --fixture PATH")
        exitProcess(2)
    }
    val repository = try {
        val fixture = Json.parseToJsonElement(File(args[1]).readText()).jsonObject
        FixtureRepository(fixture)
    } catch (error: Exception) {
        System.err.println("Could not start fixture session: ${error.message}")
        exitProcess(2)
    }

    val reply = InventoryApp(repository).introspectionReply()
    System.`in`.bufferedReader(Charsets.UTF_8).forEachLine { line ->
        System.out.write((reply(line) + "\n").toByteArray(Charsets.UTF_8))
        System.out.flush()
    }
}
