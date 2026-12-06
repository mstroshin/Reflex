import ElementaryUI
import InventoryCore

@View
struct InventoryScreen {
    @ViewEquatableIgnored var host: InventoryHost

    var body: some View {
        if let detail = host.snapshot.detail {
            DetailScreen(host: host, state: detail)
        } else {
            ListScreen(host: host, state: host.snapshot.list)
        }
    }
}

@View
struct ListScreen {
    @ViewEquatableIgnored var host: InventoryHost
    var state: InventoryListViewModel.State

    var body: some View {
        header(.class("bar")) {
            h1 { "Inventory" }
            button(.class("plain"), .title("Reload inventory")) { "Reload" }
                .onClick { host.send(InventoryListViewModel.Action.reload) }
        }
        main {
            if let error = state.error {
                p(.class("error")) { error }
            }
            ul(.class("list")) {
                ForEach(state.products) { product in
                    li {
                        button(.class("row")) {
                            span(.class("name")) { product.name }
                            span(.class("quantity")) { "\(product.quantity)" }
                            span(.class("chevron"), .custom(name: "aria-hidden", value: "true")) { "›" }
                        }
                        .onClick { host.send(InventoryListViewModel.Action.openProduct(id: product.id)) }
                    }
                }
            }
        }
    }
}

@View
struct DetailScreen {
    @ViewEquatableIgnored var host: InventoryHost
    var state: InventoryDetailViewModel.State

    var body: some View {
        header(.class("bar")) {
            button(.class("plain back")) { "‹ Inventory" }
                .onClick { host.send(InventoryNavigator.Action.goBack) }
            h1 { state.product.name }
        }
        main {
            section(.class("card")) {
                p(.class("saved")) {
                    span { "Saved quantity" }
                    span(.class("quantity")) { "\(state.product.quantity)" }
                }
                div(.class("stepper")) {
                    button(.class("step"), .custom(name: "aria-label", value: "Decrease quantity")) { "−" }
                        .attributes(.disabled, when: !state.canDecrement)
                        .onClick { host.send(InventoryDetailViewModel.Action.decrement) }
                    input(.type(.text), .custom(name: "inputmode", value: "numeric"),
                          .custom(name: "aria-label", value: "Quantity"))
                        .bindValue(Binding(
                            get: { String(state.quantity) },
                            set: { text in
                                if let quantity = Int(text) {
                                    host.send(InventoryDetailViewModel.Action.setQuantity(quantity))
                                }
                            }
                        ))
                    button(.class("step"), .custom(name: "aria-label", value: "Increase quantity")) { "+" }
                        .attributes(.disabled, when: !state.canIncrement)
                        .onClick { host.send(InventoryDetailViewModel.Action.increment) }
                }
                if let error = state.error {
                    p(.class("error"), .custom(name: "role", value: "alert")) { error }
                }
            }
            button(.class("primary")) { "Save quantity" }
                .attributes(.disabled, when: !state.canSave)
                .onClick { host.send(InventoryDetailViewModel.Action.save) }
        }
        .onKeyDown { event in
            if event.key == "Escape" { host.send(InventoryNavigator.Action.goBack) }
        }
    }
}
