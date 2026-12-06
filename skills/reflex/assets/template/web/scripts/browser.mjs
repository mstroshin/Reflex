// Opens the Web host in headless Chromium for tests and screenshots.
// Usage: node scripts/browser.mjs URL
// Prints "ready" once the Swift module has rendered. Then reads commands from stdin, one per line,
// and prints "ok" after each one, or "error: MESSAGE":
//   screenshot PATH        saves the viewport
//   click SELECTOR         clicks the element, such as click button.back
//   fill SELECTOR TEXT     types TEXT into the field, replacing its value
//   press KEY              presses a key on the focused element, such as press Escape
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
  const [command, target = "", ...rest] = line.trim().split(" ");
  try {
    if (command === "screenshot") {
      await page.waitForTimeout(150);
      await page.screenshot({ path: [target, ...rest].join(" ") });
    } else if (command === "click") {
      await page.click(target, { timeout: 5000 });
    } else if (command === "fill") {
      await page.fill(target, rest.join(" "), { timeout: 5000 });
    } else if (command === "press") {
      await page.keyboard.press(target);
    } else {
      throw new Error(`unknown command ${command}`);
    }
    console.log("ok");
  } catch (error) {
    console.log(`error: ${error.message.split("\n")[0]}`);
  }
}
await browser.close();
