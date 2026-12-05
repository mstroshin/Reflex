import DefaultBackend
// DefaultBackend picks the toolkit; the app imports it too so its conformances are visible here.
#if canImport(GtkBackend)
import GtkBackend
#elseif canImport(WinUIBackend)
import WinUIBackend
#elseif canImport(AppKitBackend)
import AppKitBackend
#endif
import InventoryCore
import SwiftCrossUI

@main
struct ReflexDesktopApp: App {
    @State var host = DesktopHost(options: LaunchOptions(CommandLine.arguments))

    var body: some Scene {
        WindowGroup("Inventory") {
            InventoryView(host: host)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(16)
        }
        .defaultSize(width: 460, height: 420)
    }
}

struct InventoryView: View {
    var host: DesktopHost

    var body: some View {
        if let detail = host.detail {
            DetailView(host: host, state: detail)
        } else {
            ListView(host: host, state: host.list)
        }
    }
}

struct ListView: View {
    var host: DesktopHost
    var state: InventoryListViewModel.State

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Inventory")
                    .font(.title)
                Spacer()
                Button("Reload") { host.send(.reload) }
            }
            if let error = state.error {
                Text(error).foregroundColor(.red)
            }
            List(state.products, id: { $0.id }, selection: Binding(
                get: { nil },
                set: { id in
                    if let id { host.send(.openProduct(id: id)) }
                }
            )) { product in
                HStack {
                    Text(product.name)
                    Spacer()
                    Text("\(product.quantity)")
                        .foregroundColor(.gray)
                }
            }
        }
    }
}

struct DetailView: View {
    var host: DesktopHost
    var state: InventoryDetailViewModel.State

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button("‹ Inventory") { host.send(.goBack) }
                Text(state.product.name)
                    .font(.title)
            }
            HStack {
                Text("Saved quantity")
                Spacer()
                Text("\(state.product.quantity)")
            }
            HStack(spacing: 8) {
                Button("−") { host.send(.decrement) }
                    .disabled(!state.canDecrement)
                TextField("Quantity", text: Binding(
                    get: { String(state.quantity) },
                    set: { text in
                        if let quantity = Int(text), quantity != state.quantity {
                            host.send(.setQuantity(quantity))
                        }
                    }
                ))
                Button("+") { host.send(.increment) }
                    .disabled(!state.canIncrement)
            }
            if let error = state.error {
                Text(error).foregroundColor(.red)
            }
            Button("Save quantity") { host.send(.save) }
                .disabled(!state.canSave)
        }
    }
}
