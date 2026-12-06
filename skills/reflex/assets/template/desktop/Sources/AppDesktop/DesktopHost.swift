import AppCore
import AppIntrospection
import AppStorage
import Foundation
import ReflexDebugServer
import SwiftCrossUI

/// Owns the Core for the window and republishes its state after every action.
///
/// SwiftCrossUI tracks its own `ObservableObject`s, not the standard `Observation` registrar that
/// the Core uses, so the host copies each screen's state into `@Published` properties.
@MainActor
final class DesktopHost: SwiftCrossUI.ObservableObject {
    /// What the window shows: the top of the Core's stack, or the root `notes` screen.
    enum Screen: Equatable {
        case notes
        case note(NoteViewModel.State)
    }

    @SwiftCrossUI.Published var notes: NotesViewModel.State
    @SwiftCrossUI.Published var screen: Screen

    private let app: AppModel
    private var debugServer: DebugServer?

    init(options: LaunchOptions) {
        // The platform's per-user application data folder.
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = support.appendingPathComponent("Starter", isDirectory: true)
        if options.reset { try? FileManager.default.removeItem(at: directory) }
        var store: any NoteStore = FileNoteStore(directory: directory)
        if options.saveFailures > 0 {
            store = SaveFailureInjector(wrapping: store, failures: options.saveFailures)
        }
        app = AppModel(dependencies: AppDependencies(store: store))
        notes = app.navigator.notes.state
        screen = .notes
        refresh()
        if options.debug { startDebugServer() }
    }

    func send(_ action: NotesViewModel.Action) {
        app.navigator.notes.send(action: action)
        refresh()
    }

    func send(_ action: NoteViewModel.Action) {
        if case .note(let model)? = app.navigator.stack.last {
            model.send(action: action)
        }
        refresh()
    }

    func send(_ action: AppNavigator.Action) {
        app.navigator.send(action: action)
        refresh()
    }

    private func refresh() {
        let notes = app.navigator.notes.state
        if self.notes != notes { self.notes = notes }
        let screen: Screen = switch app.navigator.stack.last {
        case .note(let model)?: .note(model.state)
        case nil: .notes
        }
        if self.screen != screen { self.screen = screen }
    }

    private func startDebugServer() {
        let reply = app.introspectionReply()
        do {
            debugServer = try DebugServer.start(port: LaunchOptions.debugPort) { [weak self] line in
                let response = reply(line)
                self?.refresh()
                return response
            }
        } catch {
            print("Debug server failed: \(error)")
        }
    }
}

/// Debug launch arguments: `--reflex-debug`, `--reflex-reset` and `--reflex-save-failures N`.
struct LaunchOptions {
    #if os(Windows)
    static let debugPort: UInt16 = 7336
    #else
    static let debugPort: UInt16 = 7335
    #endif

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
