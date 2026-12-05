package reflex.mobile

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.swift.swiftkit.core.SwiftArena
import reflex.bridge.DetailScreen
import reflex.bridge.InventorySession
import reflex.bridge.ListScreen
import reflex.bridge.ProductRow

data class ProductUi(val id: String, val name: String, val quantity: Long)

data class ListUi(val products: List<ProductUi>, val error: String?)

data class DetailUi(
    val product: ProductUi,
    val quantity: Long,
    val error: String?,
    val canDecrement: Boolean,
    val canIncrement: Boolean,
    val canSave: Boolean,
)

/**
 * The Swift Core seen from Compose. Every action goes to Swift, then the screens' state is copied back
 * into Compose state. Call it on the main thread only: the Swift Core is main-actor isolated.
 */
class Inventory(directory: String, reset: Boolean, saveFailures: Int) : AutoCloseable {
    private val arena = SwiftArena.ofConfined()
    private val session = InventorySession.init(directory, reset, saveFailures.toLong(), arena)

    var list by mutableStateOf(ListUi(emptyList(), null))
        private set
    var detail by mutableStateOf<DetailUi?>(null)
        private set

    init {
        refresh()
    }

    fun reload() = send { session.reload() }
    fun openProduct(id: String) = send { session.openProduct(id) }
    fun decrement() = send { session.decrement() }
    fun increment() = send { session.increment() }
    fun setQuantity(quantity: Long) = send { session.setQuantity(quantity) }
    fun save() = send { session.save() }
    fun goBack() = send { session.goBack() }

    /** Answers a debug introspection request; the action it runs shows up on screen too. */
    fun introspect(request: String): String = session.introspect(request).also { refresh() }

    override fun close() = arena.close()

    private fun send(action: () -> Unit) {
        action()
        refresh()
    }

    private fun refresh() {
        SwiftArena.ofConfined().use { arena ->
            list = session.list(arena).toUi(arena)
            detail = session.detail(arena).map { it.toUi(arena) }.orElse(null)
        }
    }
}

private fun ProductRow.toUi() = ProductUi(id, name, quantity)

private fun ListScreen.toUi(arena: SwiftArena) =
    ListUi(getProducts(arena).map { it.toUi() }, error.orElse(null))

private fun DetailScreen.toUi(arena: SwiftArena) = DetailUi(
    product = getProduct(arena).toUi(),
    quantity = quantity,
    error = error.orElse(null),
    canDecrement = isCanDecrement,
    canIncrement = isCanIncrement,
    canSave = isCanSave,
)
