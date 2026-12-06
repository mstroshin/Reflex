declare global {
  // Installed by DebugBridge.swift when the page runs with ?reflex-debug.
  function reflexIntrospect(line: string): string;
}

/// Long-polls tools/web_host.py for request lines from the loopback port 7334 and posts each reply back.
export function startDebugBridge() {
  const poll = async () => {
    for (;;) {
      try {
        const response = await fetch("/reflex/next", { cache: "no-store" });
        if (response.status !== 200) continue;
        const id = response.headers.get("X-Reflex-Request") ?? "";
        const reply = reflexIntrospect(await response.text());
        await fetch("/reflex/reply", { method: "POST", headers: { "X-Reflex-Request": id }, body: reply });
      } catch {
        await new Promise((resolve) => setTimeout(resolve, 500));
      }
    }
  };
  void poll();
}
