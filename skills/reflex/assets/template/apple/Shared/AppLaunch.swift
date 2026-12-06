import AppCore
import AppIntrospection
import AppStorage
import Foundation

/// Creates the Core for the process with its production dependencies. Debug builds read test options
/// from the launch arguments: `--reflex-debug` opens the introspection socket, `--reflex-reset`
/// restores the sample notes and `--reflex-save-failures N` makes the next N saves fail.
@MainActor
final class AppLaunch {
    let app: AppModel
    #if DEBUG
    private var debugServer: DebugServer?
    #endif

    init(arguments: [String] = CommandLine.arguments, debugPort: UInt16) {
        let options = Options(arguments)
        let directory = URL.applicationSupportDirectory.appending(path: "Starter", directoryHint: .isDirectory)
        if options.reset {
            try? FileManager.default.removeItem(at: directory)
        }
        var store: any NoteStore = FileNoteStore(directory: directory)
        if options.saveFailures > 0 {
            store = SaveFailureInjector(wrapping: store, failures: options.saveFailures)
        }
        app = AppModel(dependencies: AppDependencies(store: store))
        #if DEBUG
        if options.debug {
            debugServer = DebugServer(port: debugPort, reply: app.introspectionReply())
        }
        #endif
    }

    private struct Options {
        var debug = false
        var reset = false
        var saveFailures = 0

        init(_ arguments: [String]) {
            #if DEBUG
            var arguments = arguments.dropFirst()[...]
            while let argument = arguments.popFirst() {
                switch argument {
                case "--reflex-debug": debug = true
                case "--reflex-reset": reset = true
                case "--reflex-save-failures": saveFailures = arguments.popFirst().flatMap { Int($0) } ?? 0
                default: break
                }
            }
            #endif
        }
    }
}
