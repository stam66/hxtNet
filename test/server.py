#!/usr/bin/env python3
"""Local HTTP server for the hxtNet tests.  Prints its port on the first line."""
import json, sys, time, gzip
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *args): pass

    def reply(self, status, body, headers=None):
        self.send_response(status)
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def handle_any(self):
        url = urlparse(self.path)
        query = parse_qs(url.query)
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        if url.path == "/hello":
            self.reply(200, b"hello", {"Content-Type": "text/plain", "X-Test": "yes"})
        elif url.path == "/echo":
            info = {"method": self.command, "body_hex": body.hex(), "body_len": len(body),
                    "headers": {k.lower(): v for k, v in self.headers.items()}}
            self.reply(200, json.dumps(info).encode(), {"Content-Type": "application/json"})
        elif url.path == "/slow":
            time.sleep(int(query.get("ms", ["500"])[0]) / 1000)
            self.reply(200, ("slow " + query.get("tag", [""])[0]).encode())
        elif url.path == "/status":
            self.reply(int(query["code"][0]), b"status body")
        elif url.path == "/redirect":
            self.reply(302, b"", {"Location": "/hello"})
        elif url.path == "/big":
            self.reply(200, bytes(range(256)) * 4096)
        elif url.path == "/gzip":
            self.reply(200, gzip.compress(b"compressed text " * 100), {"Content-Encoding": "gzip"})
        elif url.path == "/count":
            import hashlib
            self.reply(200, ("%d %s" % (len(body), hashlib.md5(body).hexdigest())).encode())
        elif url.path == "/drip":
            # a body that arrives in pieces, so that progress can be watched
            self.send_response(200)
            self.send_header("Content-Length", "100000")
            self.end_headers()
            for i in range(5):
                self.wfile.write(bytes([65 + i]) * 20000)
                self.wfile.flush()
                time.sleep(0.25)
        elif url.path == "/cut":
            # promises more than it sends, then hangs up
            self.send_response(200)
            self.send_header("Content-Length", "100000")
            self.end_headers()
            self.wfile.write(b"x" * 30000)
            self.wfile.flush()
            self.close_connection = True
        elif url.path == "/utf8":
            self.reply(200, "café αβγ".encode("utf-8"), {"Content-Type": "text/plain; charset=utf-8"})
        else:
            self.reply(404, b"not found")

    do_GET = do_POST = do_PUT = do_DELETE = do_PATCH = do_HEAD = handle_any

ThreadingHTTPServer.request_queue_size = 256
server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
print(server.server_address[1], flush=True)
server.serve_forever()
