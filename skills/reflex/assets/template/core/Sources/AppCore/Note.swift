/// A note: the one domain value of the starter app.
public struct Note: Hashable, Identifiable, Sendable {
    public let id: String
    public let text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }

    /// The notes every host starts from until the user saves their own.
    public static let samples = [
        Note(id: "1", text: "Plan the first screen"),
        Note(id: "2", text: "Try the headless CLI"),
    ]
}

#if !hasFeature(Embedded)
// Embedded Swift has no Codable. Hosts with a file system store notes as JSON.
extension Note: Codable {}
#endif

/// Where notes live. The Core declares the contract; each host passes an implementation:
/// a JSON file (`AppStorage`), the browser's `localStorage`, or a fixture in the headless CLI.
@MainActor
public protocol NoteStore: AnyObject {
    func loadNotes() throws -> [Note]
    func saveNotes(_ notes: [Note]) throws
}

/// Everything the Core needs from the outside world. Add a dependency here as a protocol and let
/// every host, the CLI included, pass its own implementation.
@MainActor
public struct AppDependencies {
    public var store: any NoteStore

    public init(store: any NoteStore) {
        self.store = store
    }
}

extension String {
    /// The text without leading and trailing spaces, tabs and line breaks.
    ///
    /// Works on Unicode scalars: Embedded Swift has no Foundation and no character property tables.
    var trimmingWhitespace: String {
        let scalars = unicodeScalars
        let isSpace: (Unicode.Scalar) -> Bool = { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" }
        guard let first = scalars.firstIndex(where: { !isSpace($0) }),
              let last = scalars.lastIndex(where: { !isSpace($0) }) else { return "" }
        return String(scalars[first...last])
    }
}
