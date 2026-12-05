import ElementaryUI
import InventoryCore
import InventoryIntrospection
import Reactivity

/// What the views render. Embedded Swift has no Observation, so the host copies the Core state
/// into this reactive snapshot after every action, whether it came from the page or from the debug bridge.
@Reactive
final class InventorySnapshot {
    var list: InventoryListViewModel.State
    var detail: InventoryDetailViewModel.State?

    init(_ screen: Screen) {
        list = screen.list
        detail = screen.detail
    }

    func apply(_ screen: Screen) {
        if list != screen.list { list = screen.list }
        if detail != screen.detail { detail = screen.detail }
    }
}

struct Screen: Sendable {
    let list: InventoryListViewModel.State
    let detail: InventoryDetailViewModel.State?
}

/// Owns the Core on the main actor and answers with value snapshots.
@MainActor
final class InventoryCoreHost {
    let app: InventoryApp
    private lazy var reply = app.introspectionReply()

    init(app: InventoryApp) {
        self.app = app
    }

    var screen: Screen {
        Screen(list: app.navigator.list.state, detail: app.navigator.detail?.state)
    }

    func send(_ action: InventoryListViewModel.Action) -> Screen {
        app.navigator.list.send(action: action)
        return screen
    }

    func send(_ action: InventoryDetailViewModel.Action) -> Screen {
        app.navigator.detail?.send(action: action)
        return screen
    }

    func send(_ action: InventoryNavigator.Action) -> Screen {
        app.navigator.send(action: action)
        return screen
    }

    func introspect(_ line: String) -> (reply: String, screen: Screen) {
        (reply(line), screen)
    }
}

/// Connects nonisolated ElementaryUI views to the main-actor Core.
///
/// ElementaryUI declares no actor isolation, so its event handlers are nonisolated closures.
/// The module runs on the browser's only thread, so every call already happens on the main actor.
final class InventoryHost {
    let snapshot: InventorySnapshot
    private let core: InventoryCoreHost

    @MainActor
    init(app: InventoryApp) {
        core = InventoryCoreHost(app: app)
        snapshot = InventorySnapshot(core.screen)
    }

    func send(_ action: InventoryListViewModel.Action) {
        snapshot.apply(onMainActor { [core] in core.send(action) })
    }

    func send(_ action: InventoryDetailViewModel.Action) {
        snapshot.apply(onMainActor { [core] in core.send(action) })
    }

    func send(_ action: InventoryNavigator.Action) {
        snapshot.apply(onMainActor { [core] in core.send(action) })
    }

    func introspect(_ line: String) -> String {
        let result = onMainActor { [core] in core.introspect(line) }
        snapshot.apply(result.screen)
        return result.reply
    }
}

/// Runs main-actor code from a nonisolated ElementaryUI callback.
///
/// `MainActor.assumeIsolated` traps in Embedded Swift for WebAssembly: its runtime check has no
/// executor hook there, while JavaScriptKit only installs enqueue hooks. The `wasm32-unknown-wasip1`
/// target has no threads, so this boundary is always on the main thread and skips that check.
func onMainActor<Result: Sendable>(_ body: @MainActor () -> Result) -> Result {
    withoutActuallyEscaping(body) { body in
        unsafeBitCast(body, to: (() -> Result).self)()
    }
}
