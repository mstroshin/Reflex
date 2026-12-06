import AppCore
import AppIntrospection
import ElementaryUI

let options = LaunchOptions.current
var store: any NoteStore = BrowserNoteStore(reset: options.reset)
#if REFLEX_DEBUG
if options.saveFailures > 0 {
    store = SaveFailureInjector(wrapping: store, failures: options.saveFailures)
}
#endif
let host = WebHost(app: AppModel(dependencies: AppDependencies(store: store)))
#if REFLEX_DEBUG
if options.debug { DebugBridge.install(host: host) }
#endif
_ = Application(RootView(host: host)).mount(in: "#app")
