"""Drives every selected host through the same journeys and compares each reply with tests/expected.

REFLEX_HOSTS picks the hosts, comma-separated: cli (the default), ios, android, macos, web, linux,
windows. Live hosts must be built and, for ios and android, installed on a booted device.

REFLEX_UPDATE_EXPECTED=1 rewrites tests/expected from the headless CLI. The checks in this file
still run against the new files, so a behavior change has to be reviewed here as well.
"""
import json
import os
from pathlib import Path
import unittest

from tests.hosts import make_host

EXPECTED = Path(__file__).resolve().parent / "expected"
HOSTS = [name.strip() for name in os.environ.get("REFLEX_HOSTS", "cli").split(",") if name.strip()]
UPDATE = os.environ.get("REFLEX_UPDATE_EXPECTED") == "1"


def run(action, **fields):
    request = {"command": "run", "action": action}
    if fields:
        request["input"] = fields
    return request


LS = {"command": "ls"}
CABLE = "usb-c-cable"
STAND = "desk-stand"

JOURNEYS = {
    "edit_save_and_navigate": (0, [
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
    ]),
    "save_failure_and_retry": (1, [
        ("open", run("openProduct", id=CABLE)),
        ("unchanged save", run("save")),
        ("edit", run("decrement")),
        ("save fails", run("save")),
        ("retry", run("save")),
        ("back", run("goBack")),
    ]),
    "bounds_schema_and_invalid_requests": (0, [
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
    ]),
}


def request_lines(steps):
    return [request if isinstance(request, str) else json.dumps(request) for _, request in steps]


def expected_path(journey):
    return EXPECTED / f"{journey}.json"


def write_expected(cli):
    EXPECTED.mkdir(exist_ok=True)
    for journey, (save_failures, steps) in JOURNEYS.items():
        replies = [json.loads(line) for line in cli.run(request_lines(steps), save_failures)]
        document = [
            {"step": label, "request": line, "reply": reply}
            for (label, _), line, reply in zip(steps, request_lines(steps), replies, strict=True)
        ]
        text = json.dumps(document, ensure_ascii=False, indent=2) + "\n"
        expected_path(journey).write_text(text, encoding="utf-8")


def load_expected(journey):
    _, steps = JOURNEYS[journey]
    document = json.loads(expected_path(journey).read_text(encoding="utf-8"))
    assert [entry["step"] for entry in document] == [label for label, _ in steps], f"{journey}: steps changed"
    assert [entry["request"] for entry in document] == request_lines(steps), f"{journey}: requests changed"
    return {entry["step"]: entry["reply"] for entry in document}


class ExpectedReplies(unittest.TestCase):
    """What the expected replies must say, independent of any host."""

    @classmethod
    def setUpClass(cls):
        if UPDATE:
            write_expected(make_host("cli"))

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
        replies = load_expected("edit_save_and_navigate")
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

    def test_save_failure_and_retry(self):
        replies = load_expected("save_failure_and_retry")
        self.assertEqual(replies["unchanged save"], replies["open"])
        state = self.detail(replies["save fails"], quantity=1, saved=2, can_save=True)
        self.assertEqual(state["error"], "Couldn’t save the quantity. Try again.")
        self.assertNotIn("error", self.detail(replies["retry"], quantity=1, saved=1, can_save=False))
        products = self.screen(replies["back"], "inventory.list")["state"]["products"]
        self.assertEqual(products[0]["quantity"], 1)

    def test_bounds_schema_and_invalid_requests(self):
        replies = load_expected("bounds_schema_and_invalid_requests")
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
        for label in ("malformed JSON", "trailing comma", "leading zero", "unrecognized command"):
            with self.subTest(request=label):
                self.assertEqual(replies[label]["error"]["code"], "invalid_request")
        self.assertEqual(replies["read after errors"], replies["maximum"])
        self.detail(replies["integer-valued decimal"], quantity=1, saved=0, can_save=True)


class HostReplies(unittest.TestCase):
    """Every selected host gives exactly the expected reply at every step."""

    def test_hosts_match_expected_replies(self):
        for name in HOSTS:
            host = make_host(name)
            for journey, (save_failures, steps) in JOURNEYS.items():
                expected = load_expected(journey)
                with self.subTest(host=name, journey=journey):
                    lines = host.run(request_lines(steps), save_failures)
                    self.assertEqual(len(lines), len(steps), f"{name}: {lines}")
                    for (label, _), line in zip(steps, lines):
                        with self.subTest(host=name, journey=journey, step=label):
                            self.assertEqual(json.loads(line), expected[label])


if __name__ == "__main__":
    unittest.main()
