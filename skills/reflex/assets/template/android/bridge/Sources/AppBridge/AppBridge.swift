import AppCore
import AppIntrospection
import AppStorage
// FoundationEssentials keeps Foundation and its ICU data out of the APK.
import FoundationEssentials

/// A note as the Android screens show it.
public struct NoteRow: Sendable {
    public let id: String
    public let text: String

    init(_ note: Note) {
        id = note.id
        text = note.text
    }
}

/// The `notes` screen's state, copied out of the Core for Kotlin.
public struct NotesScreen: Sendable {
    public let notes: [NoteRow]
    public let draft: String
    public let canAdd: Bool
    public let error: String?
}

/// The `note` screen's state, copied out of the Core for Kotlin.
public struct NoteScreen: Sendable {
    public let note: NoteRow
    public let error: String?
}

/// The Swift Core for the Android app, exported to Java by jextract. (The class cannot be named
/// `AppBridge`: jextract names the module's own Java class after the module.)
///
/// The Core is main-actor isolated, and so is every method here: the Kotlin host calls them on the
/// app's main thread, and hops there for debug requests. `MainActor.assumeIsolated` checks that.
/// Add a method here for every new action, and a screen struct for every new screen.
public final class AppSession: Sendable {
    private let app: AppModel
    private let reply: @MainActor (String) -> String

    /// - Parameters:
    ///   - directory: Where the notes file lives, such as the app's files directory.
    ///   - reset: Deletes the stored notes first, so the app starts from the samples. Debug builds only.
    ///   - saveFailures: Makes this many saves fail before they succeed. Debug builds only.
    public init(directory: String, reset: Bool, saveFailures: Int) {
        let directory = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent("Starter", isDirectory: true)
        if reset {
            try? FileManager.default.removeItem(at: directory)
        }
        (app, reply) = MainActor.assumeIsolated {
            var store: any NoteStore = FileNoteStore(directory: directory)
            if saveFailures > 0 {
                store = SaveFailureInjector(wrapping: store, failures: saveFailures)
            }
            let app = AppModel(dependencies: AppDependencies(store: store))
            return (app, app.introspectionReply())
        }
    }

    public func notes() -> NotesScreen {
        MainActor.assumeIsolated {
            let state = app.navigator.notes.state
            return NotesScreen(notes: state.notes.map(NoteRow.init), draft: state.draft, canAdd: state.canAdd, error: state.error)
        }
    }

    /// The open note, or nil while the list is showing.
    public func note() -> NoteScreen? {
        MainActor.assumeIsolated {
            guard case .note(let model)? = app.navigator.stack.last else { return nil }
            return NoteScreen(note: NoteRow(model.state.note), error: model.state.error)
        }
    }

    public func setDraft(_ text: String) {
        MainActor.assumeIsolated { app.navigator.notes.send(action: .setDraft(text)) }
    }

    public func add() {
        MainActor.assumeIsolated { app.navigator.notes.send(action: .add) }
    }

    public func openNote(id: String) {
        MainActor.assumeIsolated { app.navigator.notes.send(action: .openNote(id: id)) }
    }

    public func deleteNote() {
        MainActor.assumeIsolated {
            if case .note(let model)? = app.navigator.stack.last { model.send(action: .delete) }
        }
    }

    public func goBack() {
        MainActor.assumeIsolated { app.navigator.send(action: .goBack) }
    }

    /// Answers one debug introspection request line, as every other host does.
    public func introspect(_ request: String) -> String {
        MainActor.assumeIsolated { reply(request) }
    }
}
