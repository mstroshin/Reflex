// Opens the Web host in headless Chromium for tests and screenshots.
// Usage: node scripts/browser.mjs URL
// Prints "ready" once the Swift module has rendered. Then reads commands from stdin, one per line:
//   screenshot PATH   saves the viewport and prints "ok"
// Closes the browser when stdin ends.
import { chromium } from "playwright";
import readline from "node:readline";

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 430, height: 760 }, deviceScaleFactor: 2 });
page.on("pageerror", (error) => console.error(`pageerror: ${error.message}`));
page.on("console", (message) => {
  if (message.type() === "error") console.error(`console: ${message.text()}`);
});
await page.goto(process.argv[2]);
await page.waitForSelector("#app h1", { timeout: 15000 });
console.log("ready");

for await (const line of readline.createInterface({ input: process.stdin })) {
  const [command, ...rest] = line.trim().split(" ");
  if (command === "screenshot") {
    await page.waitForTimeout(150);
    await page.screenshot({ path: rest.join(" ") });
    console.log("ok");
  }
}
await browser.close();
