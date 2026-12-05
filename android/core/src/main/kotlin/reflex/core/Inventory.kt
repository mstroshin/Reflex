package reflex.core

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

data class Product(val id: String, val name: String, val quantity: Int)

interface InventoryRepository {
    fun loadProducts(): List<Product>
    fun save(product: Product)
}

// The host serializes all model access on its UI or command thread.
class InventoryApp(repository: InventoryRepository) {
    val navigator = InventoryNavigator(repository)
}

class InventoryNavigator internal constructor(private val repository: InventoryRepository) {
    enum class Action { GoBack }

    private val currentDetail = MutableStateFlow<InventoryDetailViewModel?>(null)
    val detail = currentDetail.asStateFlow()
    val list = InventoryListViewModel(repository, ::open)

    fun send(action: Action) {
        when (action) {
            Action.GoBack -> currentDetail.value = null
        }
    }

    private fun open(product: Product) {
        if (currentDetail.value != null) return
        currentDetail.value = InventoryDetailViewModel(product, repository, list::productSaved)
    }
}
