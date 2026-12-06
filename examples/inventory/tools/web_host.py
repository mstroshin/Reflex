#!/usr/bin/env python3
"""Serves the Web build and relays the introspection port 7334 to the page.

A browser page cannot listen on a socket, so this process does it instead. Each TCP request line
waits in a queue; the debug page long-polls /reflex/next, answers through the Swift module and posts
the reply to /reflex/reply. Start the page with ?reflex-debug to connect it.
"""
import argparse
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import itertools
from pathlib import Path
import queue
import select
import socket
import socketserver
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DIST = ROOT / "web/dist-debug"
LIMIT = 65_536


class Bridge:
    def __init__(self):
        self.requests = queue.Queue()
        self.pending = {}
        self.ids = itertools.count(1)
        self.lock = threading.Lock()

    def ask(self, line, timeout=5):
        request_id = str(next(self.ids))
        answer = queue.Queue(maxsize=1)
        with self.lock:
            self.pending[request_id] = answer
        self.requests.put((request_id, line))
        try:
            return answer.get(timeout=timeout)
        except queue.Empty:
            return None
        finally:
            with self.lock:
                self.pending.pop(request_id, None)

    def answer(self, request_id, reply):
        with self.lock:
            target = self.pending.get(request_id)
        if target is not None:
            target.put(reply)


def make_http_handler(bridge, directory):
    class Handler(SimpleHTTPRequestHandler):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, directory=str(directory), **kwargs)

        def log_message(self, format, *args):
            pass

        def end_headers(self):
            self.send_header("Cache-Control", "no-store")
            super().end_headers()

        def do_GET(self):
            if self.path != "/reflex/next":
                return super().do_GET()
            # Wait in short slices: a closed page must not keep a poll open that would take the
            # next request and lose it.
            deadline = time.monotonic() + 20
            while True:
                try:
                    request_id, line = bridge.requests.get(timeout=0.5)
                    break
                except queue.Empty:
                    if self.client_gone():
                        self.close_connection = True
                        return
                    if time.monotonic() > deadline:
                        self.send_response(HTTPStatus.NO_CONTENT)
                        self.end_headers()
                        return
            body = line.encode("utf-8")
            self.send_response(HTTPStatus.OK)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("X-Reflex-Request", request_id)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def client_gone(self):
            try:
                readable, _, _ = select.select([self.connection], [], [], 0)
                return bool(readable) and not self.connection.recv(1, socket.MSG_PEEK)
            except OSError:
                return True

        def do_POST(self):
            if self.path != "/reflex/reply":
                self.send_error(HTTPStatus.NOT_FOUND)
                return
            length = int(self.headers.get("Content-Length", "0"))
            bridge.answer(self.headers.get("X-Reflex-Request", ""), self.rfile.read(length))
            self.send_response(HTTPStatus.NO_CONTENT)
            self.end_headers()

    Handler.extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm"}
    return Handler


def make_socket_handler(bridge):
    class Handler(socketserver.StreamRequestHandler):
        def handle(self):
            self.connection.settimeout(5)
            line = self.rfile.readline(LIMIT)
            if not line.endswith(b"\n"):
                return
            reply = bridge.ask(line.rstrip(b"\r\n").decode("utf-8", errors="replace"))
            if reply is not None:
                self.wfile.write(reply + b"\n")

    return Handler


class SocketServer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dist", type=Path, default=DEFAULT_DIST, help="Built web app to serve.")
    parser.add_argument("--http-port", type=int, default=8734)
    parser.add_argument("--debug-port", type=int, default=7334)
    args = parser.parse_args()
    if not (args.dist / "index.html").is_file():
        parser.error(f"{args.dist} has no index.html. Build it with: npm --prefix web run build:debug")

    bridge = Bridge()
    ThreadingHTTPServer.daemon_threads = True
    http = ThreadingHTTPServer(("127.0.0.1", args.http_port), make_http_handler(bridge, args.dist))
    sockets = SocketServer(("127.0.0.1", args.debug_port), make_socket_handler(bridge))
    threading.Thread(target=sockets.serve_forever, daemon=True).start()
    print(f"Serving {args.dist} at http://127.0.0.1:{args.http_port}/?reflex-debug", flush=True)
    try:
        http.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
