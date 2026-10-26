"""Loopback-only HTTP proxy fixture serving silence; no forwarding or DNS."""
import http.server
import io
import json
from pathlib import Path
import sys
import socketserver
import threading
import wave

buffer = io.BytesIO()
with wave.open(buffer, "wb") as audio:
    audio.setnchannels(1)
    audio.setsampwidth(2)
    audio.setframerate(44100)
    audio.writeframes(b"\0\0" * 44100 * 12)
payload = buffer.getvalue()
state_file = Path(sys.argv[1])
requests = []
lock = threading.Lock()

class Proxy(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        # A proxy receives the absolute source URL, not just an origin path.
        if self.path != "http://mercury-fixture.invalid/audio.wav" and not (
            self.path == "/audio.wav" and self.headers.get("Host") == "mercury-fixture.invalid"
        ):
            self.send_error(403)
            return
        range_header = self.headers.get("Range", "")
        with lock:
            requests.append(range_header)
            state_file.write_text(json.dumps(requests))
        start, end = 0, len(payload) - 1
        if range_header.startswith("bytes="):
            first, last = range_header[6:].split("-", 1)
            start = int(first)
            end = min(int(last) if last else end, end)
        if start > end:
            self.send_error(416)
            return
        body = payload[start:end + 1]
        self.send_response(206)
        self.send_header("Content-Type", "audio/wav")
        self.send_header("Content-Range", f"bytes {start}-{end}/{len(payload)}")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Accept-Ranges", "bytes")
        self.end_headers()
        try:
            for offset in range(0, len(body), 8192):
                self.wfile.write(body[offset:offset + 8192])
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass  # AVPlayer cancels completed or superseded range requests.

class Socks(socketserver.BaseRequestHandler):
    def read_exact(self, count):
        data = b""
        while len(data) < count:
            chunk = self.request.recv(count - len(data))
            if not chunk:
                raise EOFError()
            data += chunk
        return data

    def handle(self):
        try:
            version, count = self.read_exact(2)
            methods = self.read_exact(count)
            if version != 5 or 0 not in methods:
                return
            self.request.sendall(b"\x05\x00")
            version, command, _, kind = self.read_exact(4)
            if version != 5 or command != 1 or kind != 3:
                return
            host = self.read_exact(self.read_exact(1)[0]).decode("ascii")
            port = int.from_bytes(self.read_exact(2), "big")
            if host != "mercury-fixture.invalid" or port != 80:
                return
            self.request.sendall(b"\x05\x00\x00\x01\x7f\x00\x00\x01\x00\x00")
            Proxy(self.request, self.client_address, self.server)
        except (EOFError, ConnectionResetError, BrokenPipeError):
            pass

socks = socketserver.ThreadingTCPServer(("127.0.0.1", 0), Socks)
socks.daemon_threads = True
threading.Thread(target=socks.serve_forever, daemon=True).start()
Path(sys.argv[2] + ".socks").write_text(str(socks.server_address[1]))
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Proxy)
Path(sys.argv[2]).write_text(str(server.server_port))
server.serve_forever()
