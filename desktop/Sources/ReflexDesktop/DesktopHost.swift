import Foundation
import InventoryCore
import InventoryIntrospection
import InventoryStorage
import ReflexDebugServer
import SwiftCrossUI

/// Owns the Core for the window and republishes its state after every action.
///
/// SwiftCrossUI tracks its own `ObservableObject`s, not the standard `Observation` registrar that
/// the Core uses, so the host copies the screen state into `@Published` properties instead.
@MainActor
final class DesktopHost: SwiftCrossUI.ObservableObject {
    @SwiftCrossUI.Published var list: InventoryListViewModel.State
    @SwiftCrossUI.Published var detail: InventoryDetailViewModel.State?

    private let app: InventoryApp
    private var debugServer: DebugServer?

    init(options: LaunchOptions) {
        // ~/.local/share on Linux, %APPDATA% on Windows.
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = support.appendingPathComponent("Reflex", isDirectory: true)
        if options.reset { try? FileManager.default.removeItem(at: directory) }
        var repository: any InventoryRepository = FileInventoryRepository(directory: directory)
        if options.saveFailures > 0 {
            repository = SaveFailureInjector(wrapping: repository, failures: options.saveFailures)
        }
        app = InventoryApp(repository: repository)
        list = app.navigator.list.state
        detail = app.navigator.detail?.state
        if options.debug { startDebugServer() }
    }

    func send(_ action: InventoryListViewModel.Action) {
        app.navigator.list.send(action: action)
        refresh()
    }

    func send(_ action: InventoryDetailViewModel.Action) {
        app.navigator.detail?.send(action: action)
        refresh()
    }

    func send(_ action: InventoryNavigator.Action) {
        app.navigator.send(action: action)
        refresh()
    }

    private func refresh() {
        let list = app.navigator.list.state
        if self.list != list { self.list = list }
        let detail = app.navigator.detail?.state
        if self.detail != detail { self.detail = detail }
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
            print("Reflex debug server failed: \(error)")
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
