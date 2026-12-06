"""Drives every selected host through the same journeys and compares each reply with tests/expected.

REFLEX_HOSTS picks the hosts, comma-separated: cli (the default), any live host in tools/reflex.py, or
local for the CLI and every host that runs on a Mac. Live hosts must be built; mobile apps must be
installed on a booted simulator or emulator.

REFLEX_UPDATE_EXPECTED=1 rewrites tests/expected from the headless CLI. The checks in
ExpectedReplies still run against the new files, so review a behavior change there as well.

To add a journey: add it to JOURNEYS, describe what must hold in ExpectedReplies, then run
REFLEX_UPDATE_EXPECTED=1 python3 -m unittest tests.test_behavior and review the new file.
"""
import json
import os
from pathlib import Path
import unittest

from tests.hosts import make_host
from tools.reflex import LOCAL_HOSTS

EXPECTED = Path(__file__).resolve().parent / "expected"
HOSTS = [
    host
    for name in os.environ.get("REFLEX_HOSTS", "cli").split(",") if name.strip()
    for host in (LOCAL_HOSTS if name.strip() == "local" else [name.strip()])
]
UPDATE = os.environ.get("REFLEX_UPDATE_EXPECTED") == "1"


def run(action, **fields):
    request = {"command": "run", "action": action}
    if fields:
        request["input"] = fields
    return request


LS = {"command": "ls"}

# Journey name: (saves that fail first, [(step label, request)]). A request is a dict sent as JSON,
# or a raw string for requests that are not valid JSON on purpose.
JOURNEYS = {
    "add_open_and_delete": (0, [
        ("list", LS),
        ("add without text", run("add")),
        ("blank draft", run("setDraft", text="  \t")),
        ("draft", run("setDraft", text="  Write the first test ")),
        ("add", run("add")),
        ("unknown note", run("openNote", id="missing")),
        ("open", run("openNote", id="3")),
        ("hidden action", run("add")),
        ("delete", run("delete")),
        ("deleted note", run("openNote", id="3")),
        ("open first", run("openNote", id="1")),
        ("back", run("goBack")),
    ]),
    "save_failure_and_retry": (1, [
        ("draft", run("setDraft", text="Retry me")),
        ("add fails", run("add")),
        ("retry", run("add")),
    ]),
    "delete_failure_and_retry": (1, [
        ("open", run("openNote", id="1")),
        ("delete fails", run("delete")),
        ("retry", run("delete")),
    ]),
    "invalid_requests": (0, [
        ("wrong type", run("setDraft", text=5)),
        ("missing input", run("setDraft")),
        ("extra field", run("setDraft", text="a", style="bold")),
        ("input for a plain action", run("add", now=True)),
        ("null input", {"command": "run", "action": "add", "input": None}),
        ("unknown action", run("fly")),
        ("empty action", run("")),
        ("malformed JSON", '{"command":'),
        ("unknown command", {"command": "rm"}),
        ("ls with a field", {"command": "ls", "screen": "notes"}),
        ("unicode text", run("setDraft", text="Привет 👋 \"quoted\"\nline")),
        ("read after errors", LS),
    ]),
}


def request_lines(steps):
    return [request if isinstance(request, str) else json.dumps(request, ensure_ascii=False) for _, request in steps]


def expected_path(journey):
    return EXPECTED / f"{journey}.json"


def write_expected(cli):
    EXPECTED.mkdir(exist_ok=True)
    for journey, (save_failures, steps) in JOURNEYS.items():
        replies = [json.loads(line) for line in cli.run(request_lines(steps), save_failures)]
        if len(replies) != len(steps):
            raise AssertionError(f"{journey}: {len(steps)} requests got {len(replies)} replies")
        document = [
            {"step": label, "request": line, "reply": reply}
            for (label, _), line, reply in zip(steps, request_lines(steps), replies)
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

    def note_ids(self, reply):
        return [note["id"] for note in self.screen(reply, "notes")["state"]["notes"]]

    def actions(self, reply):
        return [action["name"] for action in reply["screen"]["actions"]]

    def test_add_open_and_delete(self):
        replies = load_expected("add_open_and_delete")
        self.assertEqual(self.note_ids(replies["list"]), ["1", "2"])
        self.assertEqual(self.actions(replies["list"]), ["setDraft", "add", "openNote"])
        self.assertEqual(replies["add without text"], replies["list"])
        self.assertFalse(self.screen(replies["blank draft"], "notes")["state"]["canAdd"])
        self.assertTrue(self.screen(replies["draft"], "notes")["state"]["canAdd"])
        state = self.screen(replies["add"], "notes")["state"]
        self.assertEqual(state["notes"][-1], {"id": "3", "text": "Write the first test"})
        self.assertEqual(state["draft"], "")
        self.assertEqual(replies["unknown note"], replies["add"])
        note = self.screen(replies["open"], "note")
        self.assertEqual(note["state"]["note"]["id"], "3")
        self.assertEqual(self.actions(replies["open"]), ["delete", "goBack"])
        self.assertEqual(replies["hidden action"]["error"]["code"], "unknown_action")
        self.assertEqual(replies["hidden action"]["screen"], replies["open"]["screen"])
        self.assertEqual(self.note_ids(replies["delete"]), ["1", "2"])
        self.assertEqual(replies["deleted note"], replies["delete"])
        self.assertEqual(self.screen(replies["open first"], "note")["state"]["note"]["id"], "1")
        self.assertEqual(replies["back"], replies["delete"])

    def test_save_failure_and_retry(self):
        replies = load_expected("save_failure_and_retry")
        state = self.screen(replies["add fails"], "notes")["state"]
        self.assertEqual(state["error"], "Couldn’t save the note. Try again.")
        self.assertEqual(state["draft"], "Retry me")
        self.assertEqual(len(state["notes"]), 2)
        state = self.screen(replies["retry"], "notes")["state"]
        self.assertNotIn("error", state)
        self.assertEqual(state["notes"][-1]["text"], "Retry me")

    def test_delete_failure_and_retry(self):
        replies = load_expected("delete_failure_and_retry")
        state = self.screen(replies["delete fails"], "note")["state"]
        self.assertEqual(state["error"], "Couldn’t delete the note. Try again.")
        self.assertEqual(self.note_ids(replies["retry"]), ["2"])

    def test_invalid_requests(self):
        replies = load_expected("invalid_requests")
        for label in ("wrong type", "missing input", "extra field", "input for a plain action", "null input"):
            with self.subTest(request=label):
                self.assertEqual(replies[label]["error"]["code"], "invalid_input")
        self.assertEqual(replies["unknown action"]["error"]["code"], "unknown_action")
        for label in ("empty action", "malformed JSON", "unknown command", "ls with a field"):
            with self.subTest(request=label):
                self.assertEqual(replies[label]["error"]["code"], "invalid_request")
        state = self.screen(replies["unicode text"], "notes")["state"]
        self.assertEqual(state["draft"], "Привет 👋 \"quoted\"\nline")
        self.assertEqual(replies["read after errors"], replies["unicode text"])


class HostReplies(unittest.TestCase):
    """Every selected host gives exactly the expected reply at every step."""

    def test_hosts_match_expected_replies(self):
        for name in HOSTS:
            host = make_host(name)
            for journey, (save_failures, steps) in JOURNEYS.items():
                with self.subTest(host=name, journey=journey):
                    expected = load_expected(journey)
                    lines = host.run(request_lines(steps), save_failures)
                    self.assertEqual(len(lines), len(steps), f"{name}: {lines}")
                    for (label, _), line in zip(steps, lines):
                        with self.subTest(host=name, journey=journey, step=label):
                            self.assertEqual(json.loads(line), expected[label])


if __name__ == "__main__":
    unittest.main()
