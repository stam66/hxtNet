#!/usr/bin/env python3
"""Local HTTP, FTP and mail servers for the hxtNet tests.  Prints their ports, one per line."""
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
        elif url.path == "/moved":
            # keeps the method and the body, so an upload is sent again
            self.reply(307, b"", {"Location": "/count"})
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
        elif url.path == "/range":
            # 1000 bytes that honour a Range header, to resume a download
            data = bytes(i % 251 for i in range(1000))
            rng = self.headers.get("Range")
            if rng and query.get("ignore") is None:
                first = int(rng.split("=")[1].split("-")[0])
                self.reply(206, data[first:], {"Content-Range": "bytes %d-999/1000" % first})
            else:
                self.reply(200, data)
        elif url.path == "/setcookie":
            self.reply(200, b"set", {"Set-Cookie": "session=abc123; Path=/"})
        elif url.path == "/mail":
            # the last message the mail server below was given
            self.reply(200, json.dumps(MAIL).encode())
        elif url.path == "/ftplog":
            self.reply(200, "\n".join(FTPLOG).encode())
        elif url.path == "/utf8":
            self.reply(200, "café αβγ".encode("utf-8"), {"Content-Type": "text/plain; charset=utf-8"})
        else:
            self.reply(404, b"not found")

    do_GET = do_POST = do_PUT = do_DELETE = do_PATCH = do_HEAD = handle_any

# ------------------------------------------------------------------------
# A small FTP server (passive mode only) over a folder, and a mail server
# that keeps the last message.  Enough for libcurl to talk to.
import os, socket, socketserver, threading

FTPROOT = os.environ.get("HXTNET_FTPROOT", "")
FTPLOG = []
MAIL = {}

class FTPHandler(socketserver.StreamRequestHandler):
    def say(self, text):
        self.wfile.write((text + "\r\n").encode()); self.wfile.flush()

    def real(self, path):
        if not path.startswith("/"):
            path = self.cwd.rstrip("/") + "/" + path
        parts = []
        for part in path.split("/"):
            if part == "..":
                parts = parts[:-1]
            elif part not in ("", "."):
                parts.append(part)
        return "/" + "/".join(parts), os.path.join(FTPROOT, *parts)

    def data(self):
        conn, _ = self.passive.accept()
        self.passive.close()
        return conn

    def handle(self):
        self.cwd = "/"; self.passive = None; user = ""; rename = None; rest = 0
        self.say("220 hxtNet test FTP server")
        while True:
            line = self.rfile.readline()
            if not line:
                return
            line = line.decode("utf-8", "replace").rstrip("\r\n")
            verb, _, arg = line.partition(" ")
            verb = verb.upper()
            FTPLOG.append(line if verb != "PASS" else "PASS ...")
            if verb == "USER":
                user = arg; self.say("331 password please")
            elif verb == "PASS":
                self.say("230 logged in" if (user, arg) == ("tester", "secret") else "530 wrong name or password")
            elif verb == "SYST":
                self.say("215 UNIX Type: L8")
            elif verb == "PWD":
                self.say('257 "%s" is the current directory' % self.cwd)
            elif verb == "CWD":
                virtual, real = self.real(arg)
                if os.path.isdir(real):
                    self.cwd = virtual; self.say("250 ok")
                else:
                    self.say("550 no such directory")
            elif verb == "MKD":
                virtual, real = self.real(arg)
                try:
                    os.mkdir(real); self.say('257 "%s" created' % virtual)
                except OSError:
                    self.say("550 could not create it")
            elif verb == "TYPE":
                self.say("200 type set")
            elif verb == "EPSV":
                self.passive = socket.socket(); self.passive.bind(("127.0.0.1", 0)); self.passive.listen(1)
                self.say("229 Entering Extended Passive Mode (|||%d|)" % self.passive.getsockname()[1])
            elif verb == "PASV":
                self.passive = socket.socket(); self.passive.bind(("127.0.0.1", 0)); self.passive.listen(1)
                port = self.passive.getsockname()[1]
                self.say("227 Entering Passive Mode (127,0,0,1,%d,%d)" % (port >> 8, port & 255))
            elif verb == "SIZE":
                _, real = self.real(arg)
                self.say("213 %d" % os.path.getsize(real) if os.path.isfile(real) else "550 no such file")
            elif verb == "REST":
                rest = int(arg); self.say("350 restarting at %d" % rest)
            elif verb == "RETR":
                _, real = self.real(arg)
                if not os.path.isfile(real):
                    self.say("550 no such file"); continue
                self.say("150 here it comes")
                conn = self.data()
                with open(real, "rb") as f:
                    f.seek(rest); conn.sendall(f.read())
                rest = 0
                conn.close(); self.say("226 done")
            elif verb in ("STOR", "APPE"):
                _, real = self.real(arg)
                if not os.path.isdir(os.path.dirname(real)):
                    self.say("553 no such directory"); continue
                self.say("150 send it")
                conn = self.data()
                with open(real, "ab" if verb == "APPE" else "wb") as f:
                    while True:
                        piece = conn.recv(65536)
                        if not piece:
                            break
                        f.write(piece)
                conn.close(); self.say("226 stored")
            elif verb in ("LIST", "NLST"):
                _, real = self.real(arg if arg and not arg.startswith("-") else self.cwd)
                self.say("150 listing")
                conn = self.data()
                for name in sorted(os.listdir(real)):
                    full = os.path.join(real, name)
                    if verb == "NLST":
                        conn.sendall((name + "\r\n").encode())
                    else:
                        kind = "d" if os.path.isdir(full) else "-"
                        conn.sendall(("%srw-r--r-- 1 ftp ftp %d Jan 01 00:00 %s\r\n" % (kind, os.path.getsize(full), name)).encode())
                conn.close(); self.say("226 done")
            elif verb == "DELE":
                _, real = self.real(arg)
                if os.path.isfile(real):
                    os.remove(real); self.say("250 deleted")
                else:
                    self.say("550 no such file")
            elif verb == "RNFR":
                _, rename = self.real(arg); self.say("350 to what?")
            elif verb == "RNTO":
                _, real = self.real(arg)
                os.rename(rename, real); self.say("250 renamed")
            elif verb == "NOOP":
                self.say("200 ok")
            elif verb == "QUIT":
                self.say("221 bye"); return
            else:
                self.say("502 not implemented")

class MailHandler(socketserver.StreamRequestHandler):
    def say(self, text):
        self.wfile.write((text + "\r\n").encode()); self.wfile.flush()

    def handle(self):
        mail = {"from": "", "to": [], "auth": "", "data": ""}
        self.say("220 hxtNet test mail server")
        while True:
            line = self.rfile.readline()
            if not line:
                return
            line = line.decode("utf-8", "replace").rstrip("\r\n")
            upper = line.upper()
            if upper.startswith("EHLO"):
                self.say("250-localhost"); self.say("250 AUTH PLAIN")
            elif upper.startswith("HELO"):
                self.say("250 localhost")
            elif upper.startswith("AUTH PLAIN"):
                import base64
                parts = line.split(" ")
                if len(parts) < 3:
                    self.say("334 ")
                    parts.append(self.rfile.readline().decode().strip())
                mail["auth"] = base64.b64decode(parts[2]).decode().replace("\0", "|")
                self.say("235 ok" if mail["auth"].endswith("|mailer|secret") else "535 wrong name or password")
            elif upper.startswith("MAIL FROM:"):
                mail["from"] = line[10:].strip(); self.say("250 ok")
            elif upper.startswith("RCPT TO:"):
                mail["to"].append(line[8:].strip()); self.say("250 ok")
            elif upper == "DATA":
                self.say("354 go on")
                body = b""
                while not body.endswith(b"\r\n.\r\n"):
                    piece = self.rfile.readline()
                    if not piece:
                        break
                    body += piece
                mail["data"] = body[:-5].decode("utf-8", "replace")
                MAIL.clear(); MAIL.update(mail)
                # the connection may be used for another message
                mail = dict(mail, to=[], data="")
                self.say("250 queued")
            elif upper == "QUIT":
                self.say("221 bye"); return
            else:
                self.say("502 not implemented")

class Threaded(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

ftp = Threaded(("127.0.0.1", 0), FTPHandler)
mailserver = Threaded(("127.0.0.1", 0), MailHandler)
threading.Thread(target=ftp.serve_forever, daemon=True).start()
threading.Thread(target=mailserver.serve_forever, daemon=True).start()

ThreadingHTTPServer.request_queue_size = 256
server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
# The ports: HTTP, FTP and mail, one per line.
print(server.server_address[1], flush=True)
print(ftp.server_address[1], flush=True)
print(mailserver.server_address[1], flush=True)
server.serve_forever()
