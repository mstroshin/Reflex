#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
import AppCore

/// Keeps the notes in one JSON file. Every host with a file system and Foundation uses it.
public final class FileNoteStore: NoteStore {
    private let url: URL

    public init(directory: URL) {
        url = directory.appending(path: "notes.json")
    }

    public func loadNotes() throws -> [Note] {
        guard FileManager.default.fileExists(atPath: url.path) else { return Note.samples }
        return try JSONDecoder().decode([Note].self, from: Data(contentsOf: url))
    }

    public func saveNotes(_ notes: [Note]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(notes).write(to: url, options: .atomic)
    }
}
