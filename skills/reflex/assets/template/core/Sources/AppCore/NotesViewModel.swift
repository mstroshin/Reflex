#if canImport(Observation)
import Observation
#endif

/// The `notes` screen: the list of notes and a field for a new one.
@MainActor
#if canImport(Observation)
@Observable
#endif
public final class NotesViewModel {
    public struct State: Equatable, Sendable {
        public fileprivate(set) var notes: [Note] = []
        public fileprivate(set) var draft = ""
        public fileprivate(set) var error: String?

        public var canAdd: Bool { !draft.trimmingWhitespace.isEmpty }
    }

    public enum Action: Sendable {
        case setDraft(String)
        case add
        case openNote(id: String)
    }

    /// Everything that changes the state: the screen's actions and the results of its effects.
    private enum Message {
        case viewAction(Action)
        case loaded([Note])
        case loadFailed
        case saved([Note])
        case saveFailed
        case noteDeleted(id: Note.ID)
    }

    /// Work outside the state transition: storage and navigation.
    private enum Effect {
        case load
        case save([Note])
        case open(Note)
    }

    public private(set) var state = State()

    private let store: any NoteStore
    private let open: @MainActor (Note) -> Void

    init(store: any NoteStore, open: @escaping @MainActor (Note) -> Void) {
        self.store = store
        self.open = open
        run(.load)
    }

    public func send(action: Action) {
        if let effect = update(state: &state, message: .viewAction(action)) {
            run(effect)
        }
    }

    func noteDeleted(id: Note.ID) {
        _ = update(state: &state, message: .noteDeleted(id: id))
    }

    private func run(_ effect: Effect) {
        switch effect {
        case .load:
            do {
                _ = update(state: &state, message: .loaded(try store.loadNotes()))
            } catch {
                _ = update(state: &state, message: .loadFailed)
            }
        case .save(let notes):
            do {
                try store.saveNotes(notes)
                _ = update(state: &state, message: .saved(notes))
            } catch {
                _ = update(state: &state, message: .saveFailed)
            }
        case .open(let note):
            open(note)
        }
    }

    /// The only place that changes `state`. Validation and guards live here, so every caller —
    /// a native control, the CLI or a debug socket — follows the same rules.
    private func update(state: inout State, message: Message) -> Effect? {
        switch message {
        case .viewAction(.setDraft(let text)):
            state.draft = text
        case .viewAction(.add):
            guard state.canAdd else { return nil }
            let next = (state.notes.compactMap { Int($0.id) }.max() ?? 0) + 1
            return .save(state.notes + [Note(id: String(next), text: state.draft.trimmingWhitespace)])
        case .viewAction(.openNote(let id)):
            return state.notes.first { $0.id == id }.map(Effect.open)
        case .loaded(let notes):
            state.notes = notes
            state.error = nil
        case .loadFailed:
            state.error = "Couldn’t load notes."
        case .saved(let notes):
            state.notes = notes
            state.draft = ""
            state.error = nil
        case .saveFailed:
            state.error = "Couldn’t save the note. Try again."
        case .noteDeleted(let id):
            state.notes.removeAll { $0.id == id }
        }
        return nil
    }
}
