import ElementaryUI
import InventoryCore
import InventoryIntrospection

let options = LaunchOptions.current
var repository: any InventoryRepository = BrowserInventoryRepository(reset: options.reset)
#if REFLEX_DEBUG
if options.saveFailures > 0 {
    repository = SaveFailureInjector(wrapping: repository, failures: options.saveFailures)
}
#endif
let host = InventoryHost(app: InventoryApp(repository: repository))
#if REFLEX_DEBUG
if options.debug { DebugBridge.install(host: host) }
#endif
_ = Application(InventoryScreen(host: host)).mount(in: "#app")
