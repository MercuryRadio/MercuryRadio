"""Range-capable loopback server for the single generated equalizer test fixture."""
import http.server
import pathlib
import re
import sys

fixture = pathlib.Path(sys.argv[1]) / "tone.caf"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_HEAD(self):
        self.respond(False)

    def do_GET(self):
        self.respond(True)

    def respond(self, body):
        if self.path != "/tone.caf":
            self.send_error(404)
            return
        size = fixture.stat().st_size
        start, end = 0, size - 1
        requested = self.headers.get("Range")
        if requested:
            match = re.fullmatch(r"bytes=(\d*)-(\d*)", requested)
            if not match:
                self.send_error(416)
                return
            first, last = match.groups()
            if first:
                start = int(first)
                end = min(end, int(last)) if last else end
            elif last:
                start = max(0, size - int(last))
            if start > end or start >= size:
                self.send_error(416)
                return
        self.send_response(206 if requested else 200)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Type", "audio/x-caf")
        self.send_header("Content-Length", end - start + 1)
        if requested:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        if body:
            with fixture.open("rb") as stream:
                stream.seek(start)
                self.wfile.write(stream.read(end - start + 1))

    def log_message(self, *_):
        pass


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
print(server.server_port, flush=True)
server.serve_forever()
