package reflex.core

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

class InventoryDetailViewModel internal constructor(
    product: Product,
    private val repository: InventoryRepository,
    private val productSaved: (Product) -> Unit,
) {
    data class State(val product: Product, val quantity: Int, val error: String? = null) {
        val canDecrement get() = quantity > 0
        val canIncrement get() = quantity < 9_999
        val canSave get() = quantity != product.quantity
    }

    sealed interface Action {
        data object Decrement : Action
        data object Increment : Action
        data class SetQuantity(val quantity: Int) : Action
        data object Save : Action
    }

    private sealed interface Message {
        data class ViewAction(val action: Action) : Message
        data class Saved(val product: Product) : Message
        data object SaveFailed : Message
    }

    private val currentState = MutableStateFlow(State(product, product.quantity))
    val state = currentState.asStateFlow()

    fun send(action: Action) {
        val product = update(Message.ViewAction(action)) ?: return
        try {
            repository.save(product)
        } catch (_: Exception) {
            update(Message.SaveFailed)
            return
        }
        update(Message.Saved(product))
        productSaved(product)
    }

    private fun update(message: Message): Product? {
        val state = currentState.value
        currentState.value = when (message) {
            is Message.ViewAction -> when (val action = message.action) {
                Action.Decrement -> if (state.canDecrement) state.copy(quantity = state.quantity - 1, error = null) else state
                Action.Increment -> if (state.canIncrement) state.copy(quantity = state.quantity + 1, error = null) else state
                is Action.SetQuantity -> if (action.quantity in 0..9_999) {
                    state.copy(quantity = action.quantity, error = null)
                } else {
                    state.copy(error = "Enter a quantity from 0 to 9,999.")
                }
                Action.Save -> return state.product.copy(quantity = state.quantity).takeIf { state.canSave }
            }
            is Message.Saved -> state.copy(product = message.product, error = null)
            Message.SaveFailed -> state.copy(error = "Couldn’t save the quantity. Try again.")
        }
        return null
    }
}
