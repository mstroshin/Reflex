import AppCore
import AppIntrospection
import ElementaryUI
import Reactivity

/// What the window shows: the top of the Core's stack, or the root `notes` screen.
enum Screen: Equatable, Sendable {
    case notes
    case note(NoteViewModel.State)
}

/// A value copy of everything the views render.
struct Frame: Sendable {
    let notes: NotesViewModel.State
    let screen: Screen
}

/// What the views render. Embedded Swift has no Observation, so the host copies the Core's state
/// into this reactive snapshot after every action, whether it came from the page or the debug bridge.
@Reactive
final class Snapshot {
    var notes: NotesViewModel.State
    var screen: Screen

    init(_ frame: Frame) {
        notes = frame.notes
        screen = frame.screen
    }

    func apply(_ frame: Frame) {
        if notes != frame.notes { notes = frame.notes }
        if screen != frame.screen { screen = frame.screen }
    }
}

/// Owns the Core on the main actor and answers with value frames.
@MainActor
final class CoreHost {
    let app: AppModel
    private lazy var reply = app.introspectionReply()

    init(app: AppModel) {
        self.app = app
    }

    var frame: Frame {
        let screen: Screen = switch app.navigator.stack.last {
        case .note(let model)?: .note(model.state)
        case nil: .notes
        }
        return Frame(notes: app.navigator.notes.state, screen: screen)
    }

    func send(_ action: NotesViewModel.Action) -> Frame {
        app.navigator.notes.send(action: action)
        return frame
    }

    func send(_ action: NoteViewModel.Action) -> Frame {
        if case .note(let model)? = app.navigator.stack.last {
            model.send(action: action)
        }
        return frame
    }

    func send(_ action: AppNavigator.Action) -> Frame {
        app.navigator.send(action: action)
        return frame
    }

    func introspect(_ line: String) -> (reply: String, frame: Frame) {
        (reply(line), frame)
    }
}

/// Connects nonisolated ElementaryUI views to the main-actor Core.
///
/// ElementaryUI declares no actor isolation, so its event handlers are nonisolated closures.
/// The module runs on the browser's only thread, so every call already happens on the main actor.
final class WebHost {
    let snapshot: Snapshot
    private let core: CoreHost

    @MainActor
    init(app: AppModel) {
        core = CoreHost(app: app)
        snapshot = Snapshot(core.frame)
    }

    func send(_ action: NotesViewModel.Action) {
        snapshot.apply(onMainActor { [core] in core.send(action) })
    }

    func send(_ action: NoteViewModel.Action) {
        snapshot.apply(onMainActor { [core] in core.send(action) })
    }

    func send(_ action: AppNavigator.Action) {
        snapshot.apply(onMainActor { [core] in core.send(action) })
    }

    func introspect(_ line: String) -> String {
        let result = onMainActor { [core] in core.introspect(line) }
        snapshot.apply(result.frame)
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
