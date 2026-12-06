#if canImport(Observation)
import Observation
#endif

/// The root of the Core. A host creates one per process (one per page on the Web) with its
/// dependencies, renders `navigator` and sends user input as typed actions.
@MainActor
public final class AppModel {
    public let navigator: AppNavigator

    public init(dependencies: AppDependencies) {
        navigator = AppNavigator(dependencies: dependencies)
    }
}

/// Owns navigation. The root screen is always `notes`; `stack` holds the screens pushed above it.
/// Hosts show exactly this stack and report system Back gestures as `goBack`.
@MainActor
#if canImport(Observation)
@Observable
#endif
public final class AppNavigator {
    public enum Route {
        case note(NoteViewModel)

        /// Identifies the screen instance, so hosts can keep the view they already show for it.
        public var id: ObjectIdentifier {
            switch self {
            case .note(let model): ObjectIdentifier(model)
            }
        }
    }

    public enum Action: Sendable {
        case goBack
    }

    public private(set) var stack: [Route] = []
    #if canImport(Observation)
    @ObservationIgnored public private(set) lazy var notes = makeNotes()
    #else
    public private(set) lazy var notes = makeNotes()
    #endif

    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    public func send(action: Action) {
        switch action {
        case .goBack:
            if !stack.isEmpty { stack.removeLast() }
        }
    }

    private func makeNotes() -> NotesViewModel {
        NotesViewModel(store: dependencies.store, open: callback(self) { $0.open($1) })
    }

    /// Shows the note above the list. A note that is already open keeps its screen and state.
    private func open(_ note: Note) {
        if case .note(let model) = stack.last, model.state.note.id == note.id { return }
        let model = NoteViewModel(note: note, store: dependencies.store, deleted: callback(self) { $0.deleted($1) })
        stack = [.note(model)]
    }

    private func deleted(_ id: Note.ID) {
        stack.removeAll { route in
            if case .note(let model) = route { model.state.note.id == id } else { false }
        }
        notes.noteDeleted(id: id)
    }
}

/// Calls `body` with `owner` for as long as the owner exists.
///
/// Embedded Swift has no weak references, so there the callback keeps the owner alive.
/// The Web host creates one `AppModel` for the lifetime of the page.
@MainActor
func callback<Owner: AnyObject, Value>(
    _ owner: Owner, _ body: @escaping @MainActor (Owner, Value) -> Void
) -> @MainActor (Value) -> Void {
    #if hasFeature(Embedded)
    return { body(owner, $0) }
    #else
    return { [weak owner] value in
        if let owner { body(owner, value) }
    }
    #endif
}

/// Calls `body` with `owner` for as long as the owner exists: the form for a callback without a value,
/// such as a screen telling the navigator that it is done.
@MainActor
func callback<Owner: AnyObject>(
    _ owner: Owner, _ body: @escaping @MainActor (Owner) -> Void
) -> @MainActor () -> Void {
    #if hasFeature(Embedded)
    return { body(owner) }
    #else
    return { [weak owner] in
        if let owner { body(owner) }
    }
    #endif
}
