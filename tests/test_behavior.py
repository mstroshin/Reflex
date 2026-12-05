import json
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest

from tools.reflex import DEFAULT_FIXTURE, HEADLESS, headless_command

# Seatbelt kills the child on denied network operations, including caught HTTP failures.
SANDBOX = [
    "/usr/bin/sandbox-exec",
    "-p",
    "(version 1) (allow default) (deny network* (with send-signal SIGKILL))",
]


def run(action, **fields):
    request = {"command": "run", "action": action}
    if fields:
        request["input"] = fields
    return request


LS = {"command": "ls"}
CABLE = "usb-c-cable"
STAND = "desk-stand"


class InventoryBehavior(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if sys.platform != "darwin":
            raise RuntimeError("The offline parity runner requires macOS Seatbelt.")
        probe = subprocess.run(
            SANDBOX + [sys.executable, "-c", "import socket; socket.create_connection(('127.0.0.1', 1))"],
            capture_output=True,
            timeout=5,
        )
        if probe.returncode != -signal.SIGKILL:
            raise RuntimeError(f"Network guard did not kill the probe: {probe.stderr.decode()}")

    def journey(self, steps, *, save_failures=0):
        fixture = json.loads(DEFAULT_FIXTURE.read_text(encoding="utf-8"))
        fixture["saveFailures"] = save_failures
        transcript = "".join(
            (request if isinstance(request, str) else json.dumps(request)) + "\n"
            for _, request in steps
        )
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "inventory.json"
            path.write_text(json.dumps(fixture), encoding="utf-8")
            replies = {}
            for target in HEADLESS:
                result = subprocess.run(
                    SANDBOX + headless_command(target, path),
                    input=transcript,
                    text=True,
                    encoding="utf-8",
                    capture_output=True,
                    timeout=10,
                )
                self.assertEqual(
                    result.returncode, 0, f"{target} host exited: {result.stderr}\n{result.stdout}"
                )
                lines = result.stdout.splitlines()
                self.assertEqual(len(lines), len(steps), f"{target}: {result.stdout}\n{result.stderr}")
                replies[target] = [json.loads(line) for line in lines]

        for index, (label, _) in enumerate(steps):
            with self.subTest(step=label):
                self.assertEqual(replies["swift"][index], replies["kotlin"][index])
        return dict(zip((label for label, _ in steps), replies["swift"], strict=True))

    def screen(self, reply, name):
        self.assertTrue(reply["ok"], reply)
        self.assertEqual(reply["screen"]["name"], name, reply)
        return reply["screen"]

    def detail(self, reply, *, quantity, saved, can_save):
        state = self.screen(reply, "inventory.detail")["state"]
        self.assertEqual(state["quantity"], quantity, reply)
        self.assertEqual(state["product"]["quantity"], saved, reply)
        self.assertEqual(state["canSave"], can_save, reply)
        return state

    def test_edit_save_and_navigate(self):
        replies = self.journey([
            ("list", LS),
            ("unknown product", run("openProduct", id="missing")),
            ("open", run("openProduct", id=CABLE)),
            ("hidden action", run("reload")),
            ("increment", run("increment")),
            ("back with draft", run("goBack")),
            ("reopen", run("openProduct", id=CABLE)),
            ("invalid quantity", run("setQuantity", quantity=-1)),
            ("edit", run("setQuantity", quantity=6)),
            ("save", run("save")),
            ("back", run("goBack")),
            ("reload", run("reload")),
        ])
        products = self.screen(replies["list"], "inventory.list")["state"]["products"]
        self.assertEqual([(p["id"], p["quantity"]) for p in products], [(CABLE, 2), (STAND, 0)])
        self.assertEqual(replies["unknown product"], replies["list"])
        self.detail(replies["open"], quantity=2, saved=2, can_save=False)
        self.assertEqual(replies["hidden action"]["error"]["code"], "unknown_action")
        self.assertEqual(replies["hidden action"]["screen"], replies["open"]["screen"])
        self.detail(replies["increment"], quantity=3, saved=2, can_save=True)
        self.assertEqual(replies["back with draft"], replies["list"])
        self.assertEqual(replies["reopen"], replies["open"])
        state = self.detail(replies["invalid quantity"], quantity=2, saved=2, can_save=False)
        self.assertIn("error", state)
        self.assertNotIn("error", self.detail(replies["edit"], quantity=6, saved=2, can_save=True))
        self.detail(replies["save"], quantity=6, saved=6, can_save=False)
        state = self.screen(replies["back"], "inventory.list")["state"]
        self.assertEqual(state["products"][0]["quantity"], 6)
        self.assertEqual(replies["reload"], replies["back"])

    def test_save_failure_preserves_draft_and_can_retry(self):
        replies = self.journey([
            ("open", run("openProduct", id=CABLE)),
            ("unchanged save", run("save")),
            ("edit", run("decrement")),
            ("save fails", run("save")),
            ("retry", run("save")),
            ("back", run("goBack")),
        ], save_failures=1)
        self.assertEqual(replies["unchanged save"], replies["open"])
        state = self.detail(replies["save fails"], quantity=1, saved=2, can_save=True)
        self.assertEqual(state["error"], "Couldn’t save the quantity. Try again.")
        self.assertNotIn("error", self.detail(replies["retry"], quantity=1, saved=1, can_save=False))
        products = self.screen(replies["back"], "inventory.list")["state"]["products"]
        self.assertEqual(products[0]["quantity"], 1)

    def test_bounds_action_schema_and_invalid_requests(self):
        replies = self.journey([
            ("zero", run("openProduct", id=STAND)),
            ("decrement at zero", run("decrement")),
            ("maximum", run("setQuantity", quantity=9999)),
            ("increment at maximum", run("increment")),
            ("wrong type", run("setQuantity", quantity="5")),
            ("boolean", run("setQuantity", quantity=True)),
            ("fraction", run("setQuantity", quantity=1.5)),
            ("precise fraction", '{"command":"run","action":"setQuantity","input":{"quantity":1.00000000000000000001}}'),
            ("overflow", run("setQuantity", quantity=2**31)),
            ("missing", run("setQuantity")),
            ("extra field", run("setQuantity", quantity=1, unit="count")),
            ("null input", {"command": "run", "action": "save", "input": None}),
            ("malformed JSON", '{"command":'),
            ("trailing comma", '{"command":"ls",}'),
            ("leading zero", '{"command":"run","action":"setQuantity","input":{"quantity":01}}'),
            ("unrecognized command", {"command": "unsupported"}),
            ("read after errors", LS),
            ("integer-valued decimal", run("setQuantity", quantity=1.0)),
        ])
        zero = self.detail(replies["zero"], quantity=0, saved=0, can_save=False)
        self.assertFalse(zero["canDecrement"])
        self.assertEqual(replies["decrement at zero"], replies["zero"])
        maximum = self.detail(replies["maximum"], quantity=9999, saved=0, can_save=True)
        self.assertFalse(maximum["canIncrement"])
        self.assertEqual(replies["increment at maximum"], replies["maximum"])
        actions = {action["name"]: action for action in replies["maximum"]["screen"]["actions"]}
        self.assertEqual(set(actions), {"decrement", "increment", "setQuantity", "save", "goBack"})
        schema = actions["setQuantity"]["inputSchema"]
        self.assertEqual(schema["properties"]["quantity"]["type"], "integer")
        self.assertEqual(schema["required"], ["quantity"])
        self.assertFalse(schema["additionalProperties"])
        for label in ("wrong type", "boolean", "fraction", "precise fraction", "overflow", "missing", "extra field", "null input"):
            with self.subTest(request=label):
                self.assertEqual(replies[label]["error"]["code"], "invalid_input")
        self.assertEqual(replies["malformed JSON"]["error"]["code"], "invalid_request")
        self.assertEqual(replies["trailing comma"]["error"]["code"], "invalid_request")
        self.assertEqual(replies["leading zero"]["error"]["code"], "invalid_request")
        self.assertEqual(replies["unrecognized command"]["error"]["code"], "invalid_request")
        self.assertEqual(replies["read after errors"], replies["maximum"])
        self.detail(replies["integer-valued decimal"], quantity=1, saved=0, can_save=True)


if __name__ == "__main__":
    unittest.main()
