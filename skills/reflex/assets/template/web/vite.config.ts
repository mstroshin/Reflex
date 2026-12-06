import { defineConfig } from "vite";
import swiftWasm from "@elementary-swift/vite-plugin-swift-wasm";

// `vite build` ships the release bundle. `vite build --mode debug` adds the introspection
// bridge on both sides: Swift gets REFLEX_DEBUG and the TypeScript layer keeps debug-bridge.ts.
export default defineConfig(({ mode }) => ({
  plugins: [
    swiftWasm({
      useEmbeddedSDK: true,
      // Separate scratch paths keep the release and debug flag sets from rebuilding each other.
      scratchPath: mode === "debug" ? ".build-debug" : ".build",
      extraBuildArgs: mode === "debug" ? ["-Xswiftc", "-DREFLEX_DEBUG"] : [],
      js: { wasiRuntime: "uwasi" },
    }),
  ],
}));
