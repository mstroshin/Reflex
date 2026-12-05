package reflex.introspection

import kotlinx.serialization.json.*
import reflex.core.*

fun InventoryApp.introspectionReply(): (String) -> String {
    val root = IntrospectionNode("app", child = { navigator.introspectionNode() })
    return IntrospectionSession(root)::reply
}

private fun InventoryNavigator.introspectionNode() = IntrospectionNode(
    name = "inventory",
    inheritedActions = listOf(IntrospectionAction("goBack", "Go back") {
        send(InventoryNavigator.Action.GoBack)
    }),
    child = { detail.value?.introspectionNode() ?: list.introspectionNode() },
)

private fun InventoryListViewModel.introspectionNode() = IntrospectionNode(
    name = "inventory.list",
    state = {
        val state = state.value
        buildJsonObject {
            put("products", JsonArray(state.products.map { it.toJson() }))
            state.error?.let { put("error", it) }
        }
    },
    actions = listOf(
        IntrospectionAction("reload", "Reload inventory") { send(InventoryListViewModel.Action.Reload) },
        IntrospectionAction.text("openProduct", "Open product", "id") {
            send(InventoryListViewModel.Action.OpenProduct(it))
        },
    ),
)

private fun InventoryDetailViewModel.introspectionNode() = IntrospectionNode(
    name = "inventory.detail",
    state = {
        val state = state.value
        buildJsonObject {
            put("product", state.product.toJson())
            put("quantity", state.quantity)
            state.error?.let { put("error", it) }
            put("canDecrement", state.canDecrement)
            put("canIncrement", state.canIncrement)
            put("canSave", state.canSave)
        }
    },
    actions = listOf(
        IntrospectionAction("decrement", "Decrease quantity") { send(InventoryDetailViewModel.Action.Decrement) },
        IntrospectionAction("increment", "Increase quantity") { send(InventoryDetailViewModel.Action.Increment) },
        IntrospectionAction.integer("setQuantity", "Set quantity", "quantity") {
            send(InventoryDetailViewModel.Action.SetQuantity(it))
        },
        IntrospectionAction("save", "Save quantity") { send(InventoryDetailViewModel.Action.Save) },
    ),
)

private fun Product.toJson() = buildJsonObject {
    put("id", id)
    put("name", name)
    put("quantity", quantity)
}
