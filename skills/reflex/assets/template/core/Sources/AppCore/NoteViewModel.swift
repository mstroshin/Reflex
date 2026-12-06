#if canImport(Observation)
import Observation
#endif

/// The `note` screen: one note and its Delete action. After a successful delete the navigator
/// closes the screen, so hosts never pop it themselves.
@MainActor
#if canImport(Observation)
@Observable
#endif
public final class NoteViewModel {
    public struct State: Equatable, Sendable {
        public fileprivate(set) var note: Note
        public fileprivate(set) var error: String?
    }

    public enum Action: Sendable {
        case delete
    }

    private enum Message {
        case viewAction(Action)
        case deleted
        case deleteFailed
    }

    private enum Effect {
        case delete(Note.ID)
    }

    public private(set) var state: State

    private let store: any NoteStore
    private let deleted: @MainActor (Note.ID) -> Void

    init(note: Note, store: any NoteStore, deleted: @escaping @MainActor (Note.ID) -> Void) {
        state = State(note: note)
        self.store = store
        self.deleted = deleted
    }

    public func send(action: Action) {
        guard let effect = update(state: &state, message: .viewAction(action)) else { return }
        switch effect {
        case .delete(let id):
            do {
                var notes = try store.loadNotes()
                notes.removeAll { $0.id == id }
                try store.saveNotes(notes)
                _ = update(state: &state, message: .deleted)
                deleted(id)
            } catch {
                _ = update(state: &state, message: .deleteFailed)
            }
        }
    }

    private func update(state: inout State, message: Message) -> Effect? {
        switch message {
        case .viewAction(.delete):
            return .delete(state.note.id)
        case .deleted:
            state.error = nil
        case .deleteFailed:
            state.error = "Couldn’t delete the note. Try again."
        }
        return nil
    }
}
