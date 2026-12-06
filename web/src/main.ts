import { init } from "virtual:swift-wasm?js";

// The Swift module renders the whole interface. TypeScript only boots it and, in debug builds,
// relays introspection requests.
await init();

if (import.meta.env.MODE === "debug" && new URLSearchParams(location.search).has("reflex-debug")) {
  const { startDebugBridge } = await import("./debug-bridge");
  startDebugBridge();
}
