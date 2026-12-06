import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif os(Windows)
import ucrt
#endif
import AppCore
import AppIntrospection

/// The headless host: the same Core and introspection as the apps, with data from a fixture held in
/// memory for the session. One NDJSON request per stdin line, one reply per stdout line.
///
/// Usage: reflex-cli [--fixture PATH]. Without a fixture the session starts from `Note.samples`.
/// A fixture is `{"notes": [{"id": "1", "text": "…"}], "saveFailures": 0}`.
private struct Fixture: Decodable {
    var notes: [Note]
    var saveFailures: Int? = nil
}

private final class FixtureStore: NoteStore {
    private var notes: [Note]
    private var remainingFailures: Int

    init(fixture: Fixture) {
        notes = fixture.notes
        remainingFailures = fixture.saveFailures ?? 0
    }

    func loadNotes() -> [Note] { notes }

    func saveNotes(_ notes: [Note]) throws {
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw CLIError.rejectedSave
        }
        self.notes = notes
    }
}

private enum CLIError: Error {
    case usage, invalidFixture, rejectedSave
}

private func loadFixture(_ arguments: [String]) throws -> Fixture {
    switch arguments.count {
    case 1:
        return Fixture(notes: Note.samples)
    case 3 where arguments[1] == "--fixture":
        let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
        let fixture = try JSONDecoder().decode(Fixture.self, from: data)
        guard (fixture.saveFailures ?? 0) >= 0,
              Set(fixture.notes.map(\.id)).count == fixture.notes.count,
              fixture.notes.allSatisfy({ !$0.id.isEmpty }) else {
            throw CLIError.invalidFixture
        }
        return fixture
    default:
        throw CLIError.usage
    }
}

/// Reads the next stdin line off the main actor, so effects the Core starts as main-actor tasks keep
/// running between requests.
private func nextLine() async -> String? {
    await withCheckedContinuation { continuation in
        Thread.detachNewThread { continuation.resume(returning: readLine()) }
    }
}

@main
struct ReflexCLI {
    @MainActor static func main() async {
        let fixture: Fixture
        do {
            fixture = try loadFixture(CommandLine.arguments)
        } catch CLIError.usage {
            standardError("Usage: reflex-cli [--fixture PATH]")
            exit(2)
        } catch {
            standardError("Could not read the fixture: \(error)")
            exit(2)
        }

        let app = AppModel(dependencies: AppDependencies(store: FixtureStore(fixture: fixture)))
        let reply = app.introspectionReply()
        while let line = await nextLine() {
            // Unbuffered, so a client that keeps the pipe open gets each reply at once.
            FileHandle.standardOutput.write(Data((reply(line) + "\n").utf8))
        }
    }

    private static func standardError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}
