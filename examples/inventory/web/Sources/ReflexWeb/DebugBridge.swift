#if REFLEX_DEBUG
import JavaScriptKit

/// Exposes the introspection reply to the page's debug bridge (`src/debug-bridge.ts`), which relays
/// requests from the loopback port 7334 through `tools/web_host.py`.
enum DebugBridge {
    static func install(host: InventoryHost) {
        let closure = JSClosure { arguments in
            .string(host.introspect(arguments.first?.string ?? ""))
        }
        JSObject.global.reflexIntrospect = .object(closure)
    }
}
#endif
