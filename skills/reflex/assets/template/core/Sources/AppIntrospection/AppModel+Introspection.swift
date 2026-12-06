import AppCore
import IntrospectionKit
import ReflexJSON

extension AppModel {
    /// Answers one introspection request line. The headless CLI and every live host's debug socket
    /// use this reply, so all of them give the same answer to the same request.
    public func introspectionReply() -> @MainActor (String) -> String {
        let session = IntrospectionSession(root: IntrospectionNode(name: "app", child: {
            self.navigator.introspectionNode
        }))
        return { session.reply(to: $0) }
    }
}

extension AppNavigator {
    /// The focused screen is the top of the stack, or `notes` when the stack is empty. The navigator
    /// lends `goBack` to the focused screen only while there is a screen to close.
    fileprivate var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "navigator",
            inheritedActions: stack.isEmpty ? [] : [
                IntrospectionAction("goBack", title: "Go back") { self.send(action: .goBack) },
            ],
            child: {
                switch self.stack.last {
                case .note(let model)?: model.introspectionNode
                case nil: self.notes.introspectionNode
                }
            }
        )
    }
}

extension NotesViewModel {
    fileprivate var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "notes",
            state: {
                let state = self.state
                var json: [String: JSONValue] = [
                    "notes": .array(state.notes.map { $0.json }),
                    "draft": .string(state.draft),
                    "canAdd": .bool(state.canAdd),
                ]
                if let error = state.error { json["error"] = .string(error) }
                return .object(json)
            },
            actions: [
                .text("setDraft", title: "Type a new note", field: "text") { self.send(action: .setDraft($0)) },
                IntrospectionAction("add", title: "Add the note") { self.send(action: .add) },
                .text("openNote", title: "Open a note", field: "id") { self.send(action: .openNote(id: $0)) },
            ]
        )
    }
}

extension NoteViewModel {
    fileprivate var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "note",
            state: {
                var json: [String: JSONValue] = ["note": self.state.note.json]
                if let error = self.state.error { json["error"] = .string(error) }
                return .object(json)
            },
            actions: [
                IntrospectionAction("delete", title: "Delete the note") { self.send(action: .delete) },
            ]
        )
    }
}

extension Note {
    fileprivate var json: JSONValue {
        .object(["id": .string(id), "text": .string(text)])
    }
}

/// Debug launch option shared by the live hosts: the next `failures` saves throw, so scenarios can
/// check save errors and retries without a broken disk.
public final class SaveFailureInjector: NoteStore {
    private let store: any NoteStore
    private var remainingFailures: Int

    public init(wrapping store: any NoteStore, failures: Int) {
        self.store = store
        remainingFailures = max(failures, 0)
    }

    public func loadNotes() throws -> [Note] {
        try store.loadNotes()
    }

    public func saveNotes(_ notes: [Note]) throws {
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw InjectedSaveFailure()
        }
        try store.saveNotes(notes)
    }
}

private struct InjectedSaveFailure: Error {}
