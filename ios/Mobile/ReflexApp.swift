import InventoryCore
import SwiftUI

#if DEBUG && targetEnvironment(simulator)
import Network
#endif

@main
struct ReflexApp: App {
    @State private var app = InventoryApp(repository: FileInventoryRepository())
    #if DEBUG && targetEnvironment(simulator)
    @State private var debugListener: NWListener?
    #endif

    var body: some Scene {
        WindowGroup {
            InventoryNavigationView(navigator: app.navigator)
                #if DEBUG && targetEnvironment(simulator)
                .task {
                    if CommandLine.arguments.contains("--reflex-debug"), debugListener == nil {
                        debugListener = DebugIntrospection.start(app: app)
                    }
                }
                #endif
        }
    }
}

private struct InventoryNavigationView: View {
    let navigator: InventoryNavigator

    var body: some View {
        NavigationStack(path: Binding(
            get: { navigator.detail.map { [$0.state.product.id] } ?? [] },
            set: { if $0.isEmpty { navigator.send(action: .goBack) } }
        )) {
            InventoryListView(model: navigator.list)
                .navigationDestination(for: String.self) { id in
                    if let model = navigator.detail, model.state.product.id == id {
                        InventoryDetailView(model: model)
                    }
                }
        }
    }
}

private struct InventoryListView: View {
    let model: InventoryListViewModel

    var body: some View {
        List {
            if let error = model.state.error {
                Text(error).foregroundStyle(.red)
            }
            ForEach(model.state.products) { product in
                Button {
                    model.send(action: .openProduct(id: product.id))
                } label: {
                    HStack {
                        Text(product.name)
                        Spacer()
                        Text(product.quantity, format: .number)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Inventory")
        .toolbar {
            Button("Reload inventory", systemImage: "arrow.clockwise") {
                model.send(action: .reload)
            }
        }
    }
}

private struct InventoryDetailView: View {
    let model: InventoryDetailViewModel

    var body: some View {
        Form {
            LabeledContent("Saved quantity", value: model.state.product.quantity.formatted())
            Section("Quantity") {
                HStack(spacing: 12) {
                    Button {
                        model.send(action: .decrement)
                    } label: {
                        Label("Decrease quantity", systemImage: "minus")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(!model.state.canDecrement)

                    TextField("Quantity", value: Binding(
                        get: { model.state.quantity },
                        set: { model.send(action: .setQuantity($0)) }
                    ), format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel("Quantity")

                    Button {
                        model.send(action: .increment)
                    } label: {
                        Label("Increase quantity", systemImage: "plus")
                            .labelStyle(.iconOnly)
                    }
                    .disabled(!model.state.canIncrement)
                }
                .buttonStyle(.bordered)
                if let error = model.state.error {
                    Text(error).foregroundStyle(.red)
                }
            }
            Button("Save quantity") {
                model.send(action: .save)
            }
            .disabled(!model.state.canSave)
        }
        .navigationTitle(model.state.product.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
