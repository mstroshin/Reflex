import AppCore
import Testing

/// Unit tests for rules that do not need a whole journey. Journeys through every host live in
/// tests/test_behavior.py.
@MainActor
struct AppCoreTests {
    @Test func addTrimsTheDraftAndClearsIt() throws {
        let app = AppModel(dependencies: AppDependencies(store: MemoryStore()))
        app.navigator.notes.send(action: .setDraft("  Buy milk \n"))
        app.navigator.notes.send(action: .add)
        let state = app.navigator.notes.state
        #expect(state.notes.last == Note(id: "3", text: "Buy milk"))
        #expect(state.draft.isEmpty)
        #expect(!state.canAdd)
    }

    @Test func blankDraftCannotBeAdded() {
        let store = MemoryStore()
        let app = AppModel(dependencies: AppDependencies(store: store))
        app.navigator.notes.send(action: .setDraft(" \t"))
        app.navigator.notes.send(action: .add)
        #expect(store.saves == 0)
        #expect(app.navigator.notes.state.notes == Note.samples)
    }

    @Test func deleteClosesTheNoteAndUpdatesTheList() throws {
        let store = MemoryStore()
        let app = AppModel(dependencies: AppDependencies(store: store))
        app.navigator.notes.send(action: .openNote(id: "1"))
        guard case .note(let note)? = app.navigator.stack.last else {
            Issue.record("The note did not open")
            return
        }
        note.send(action: .delete)
        #expect(app.navigator.stack.isEmpty)
        #expect(app.navigator.notes.state.notes.map(\.id) == ["2"])
        #expect(store.notes.map(\.id) == ["2"])
    }

    @Test func failedSaveKeepsTheDraftAndReportsAnError() {
        let store = MemoryStore()
        store.failures = 1
        let app = AppModel(dependencies: AppDependencies(store: store))
        app.navigator.notes.send(action: .setDraft("Retry me"))
        app.navigator.notes.send(action: .add)
        #expect(app.navigator.notes.state.draft == "Retry me")
        #expect(app.navigator.notes.state.error != nil)
        app.navigator.notes.send(action: .add)
        #expect(app.navigator.notes.state.error == nil)
        #expect(app.navigator.notes.state.notes.count == 3)
    }
}

@MainActor
private final class MemoryStore: NoteStore {
    var notes = Note.samples
    var failures = 0
    var saves = 0

    func loadNotes() -> [Note] { notes }

    func saveNotes(_ notes: [Note]) throws {
        saves += 1
        if failures > 0 {
            failures -= 1
            throw Failure()
        }
        self.notes = notes
    }

    private struct Failure: Error {}
}
