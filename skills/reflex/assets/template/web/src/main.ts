import { init } from "virtual:swift-wasm?js";

// The Swift module renders the whole interface. TypeScript boots it, hides the on-screen keyboard
// like the native hosts do, maps Escape to Back and, in debug builds, relays introspection requests.
await init();

// A shown keyboard always hides: on a tap outside a field or a button, and when the user scrolls.
const dismissKeyboard = () => {
  const active = document.activeElement;
  if (active instanceof HTMLInputElement || active instanceof HTMLTextAreaElement) active.blur();
};
document.addEventListener("pointerdown", (event) => {
  if (!(event.target instanceof Element) || !event.target.closest("input, textarea, button")) dismissKeyboard();
});
document.addEventListener("touchmove", dismissKeyboard, { passive: true });

// Escape goes back wherever the focus is, like the Back button of each pushed screen.
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") document.querySelector<HTMLButtonElement>("button.back")?.click();
});

if (import.meta.env.MODE === "debug" && new URLSearchParams(location.search).has("reflex-debug")) {
  const { startDebugBridge } = await import("./debug-bridge");
  startDebugBridge();
}
