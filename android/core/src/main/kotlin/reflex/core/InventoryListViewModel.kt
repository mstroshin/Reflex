package reflex.core

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

class InventoryListViewModel internal constructor(
    private val repository: InventoryRepository,
    private val open: (Product) -> Unit,
) {
    data class State(val products: List<Product> = emptyList(), val error: String? = null)

    sealed interface Action {
        data object Reload : Action
        data class OpenProduct(val id: String) : Action
    }

    private sealed interface Message {
        data class ViewAction(val action: Action) : Message
        data class Loaded(val products: List<Product>) : Message
        data object LoadFailed : Message
        data class ProductSaved(val product: Product) : Message
    }

    private sealed interface Effect {
        data object Load : Effect
        data class Open(val product: Product) : Effect
    }

    private val currentState = MutableStateFlow(State())
    val state = currentState.asStateFlow()

    init { send(Action.Reload) }

    fun send(action: Action) {
        when (val effect = update(Message.ViewAction(action))) {
            Effect.Load -> {
                val message = try {
                    Message.Loaded(repository.loadProducts().toList())
                } catch (_: Exception) {
                    Message.LoadFailed
                }
                update(message)
            }
            is Effect.Open -> open(effect.product)
            null -> Unit
        }
    }

    internal fun productSaved(product: Product) {
        update(Message.ProductSaved(product))
    }

    private fun update(message: Message): Effect? {
        val state = currentState.value
        currentState.value = when (message) {
            is Message.ViewAction -> return when (val action = message.action) {
                Action.Reload -> Effect.Load
                is Action.OpenProduct -> state.products.firstOrNull { it.id == action.id }?.let(Effect::Open)
            }
            is Message.Loaded -> State(products = message.products)
            Message.LoadFailed -> state.copy(error = "Couldn’t load inventory.")
            is Message.ProductSaved -> state.copy(products = state.products.map {
                if (it.id == message.product.id) message.product else it
            })
        }
        return null
    }
}
