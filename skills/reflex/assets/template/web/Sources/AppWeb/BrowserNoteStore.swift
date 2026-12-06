import AppCore
import JavaScriptKit
import ReflexJSON

/// Keeps the notes in `localStorage` as JSON.
final class BrowserNoteStore: NoteStore {
    /// Apps served from the same address share `localStorage`, so the key carries the app's name.
    private static let key = "starter.notes"

    private let storage = JSObject.global.localStorage

    init(reset: Bool) {
        if reset { _ = storage.removeItem(Self.key) }
    }

    func loadNotes() throws -> [Note] {
        guard let text = storage.getItem(Self.key).string else { return Note.samples }
        guard case .array(let items) = try JSONValue(parsing: text) else { throw StorageError() }
        return try items.map { item throws(StorageError) in
            guard case .object(let fields) = item,
                  case .string(let id) = fields["id"],
                  case .string(let text) = fields["text"] else { throw StorageError() }
            return Note(id: id, text: text)
        }
    }

    func saveNotes(_ notes: [Note]) throws {
        let json = JSONValue.array(notes.map { note in
            .object(["id": .string(note.id), "text": .string(note.text)])
        })
        _ = storage.setItem(Self.key, json.serialized)
    }
}

private struct StorageError: Error {}
