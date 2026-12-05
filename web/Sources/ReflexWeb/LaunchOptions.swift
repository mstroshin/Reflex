import JavaScriptKit

/// Debug options from the page URL, the web counterpart of launch arguments:
/// `?reflex-debug&reflex-reset&reflex-save-failures=1`.
struct LaunchOptions {
    var debug = false
    var reset = false
    var saveFailures = 0

    @MainActor static var current: Self {
        var options = Self()
        #if REFLEX_DEBUG
        let query = JSObject.global.location.search.string ?? ""
        for pair in query.utf8.split(separator: UInt8(ascii: "?")).joined().split(separator: UInt8(ascii: "&")) {
            let parts = pair.split(separator: UInt8(ascii: "="), maxSplits: 1)
            let name = String(decoding: parts[0], as: UTF8.self)
            let value = parts.count > 1 ? String(decoding: parts[1], as: UTF8.self) : ""
            switch name {
            case "reflex-debug": options.debug = true
            case "reflex-reset": options.reset = true
            case "reflex-save-failures": options.saveFailures = Int(value) ?? 0
            default: break
            }
        }
        #endif
        return options
    }
}
