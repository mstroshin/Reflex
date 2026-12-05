import Foundation
import InventoryCore
import InventoryIntrospection
import InventoryStorage

/// Creates the Core for the process. Debug builds read their test options from the launch arguments:
/// `--reflex-debug` opens the introspection socket, `--reflex-reset` restores the seed inventory and
/// `--reflex-save-failures N` makes the next N saves fail.
@MainActor
final class InventoryLaunch {
    let app: InventoryApp
    #if DEBUG
    private var debugServer: DebugServer?
    #endif

    init(arguments: [String] = CommandLine.arguments, debugPort: UInt16) {
        let options = Options(arguments)
        let directory = URL.applicationSupportDirectory.appending(path: "Reflex", directoryHint: .isDirectory)
        if options.reset {
            try? FileManager.default.removeItem(at: directory)
        }
        var repository: any InventoryRepository = FileInventoryRepository(directory: directory)
        if options.saveFailures > 0 {
            repository = SaveFailureInjector(wrapping: repository, failures: options.saveFailures)
        }
        app = InventoryApp(repository: repository)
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
