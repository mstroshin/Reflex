package reflex.mobile

import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import org.json.JSONArray
import org.json.JSONObject
import reflex.core.InventoryRepository
import reflex.core.Product

internal class FileInventoryRepository(directory: File) : InventoryRepository {
    private val file = directory.resolve("inventory.json")
    private val seed = listOf(
        Product(id = "usb-c-cable", name = "USB-C Cable", quantity = 2),
        Product(id = "desk-stand", name = "Desk Stand", quantity = 0),
    )

    override fun loadProducts(): List<Product> {
        if (!file.exists()) return seed
        val entries = JSONArray(file.readText())
        return List(entries.length()) { index ->
            val entry = entries.getJSONObject(index)
            Product(entry.getString("id"), entry.getString("name"), entry.getInt("quantity"))
        }
    }

    override fun save(product: Product) {
        val products = loadProducts().toMutableList()
        val index = products.indexOfFirst { it.id == product.id }
        check(index >= 0) { "Unknown product" }
        products[index] = product
        val contents = JSONArray(products.map {
            JSONObject().put("id", it.id).put("name", it.name).put("quantity", it.quantity)
        })
        val temporary = Files.createTempFile(file.parentFile!!.toPath(), "inventory-", ".json")
        try {
            temporary.toFile().writeText(contents.toString())
            Files.move(temporary, file.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
        } finally {
            Files.deleteIfExists(temporary)
        }
    }
}
