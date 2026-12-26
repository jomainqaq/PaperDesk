"""Use only the IPv4 loopback adapter. Never contact an external provider."""
from http.server import HTTPServer, BaseHTTPRequestHandler
from pathlib import Path
from threading import Thread
import os, subprocess, tempfile, json

requests = []
class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def do_POST(self):
        requests.append((self.path, self.headers.get("Cookie"), self.headers.get("Authorization")))
        length = int(self.headers.get("Content-Length", 0))
        self.rfile.read(length)
        if self.path == "/redirect-target":
            self.send_error(400)
            return
        status = int(self.path.split("/")[1])
        self.send_response(status)
        self.send_header("Set-Cookie","session=offline-test; Path=/")
        self.send_header("Cache-Control","public, max-age=600")
        if status != 200:
            self.send_header("Location","/redirect-target")
        self.end_headers()
        if status == 200:
            self.wfile.write(json.dumps({"choices":[{"message":{"content":"fixture response"}}]}).encode())
    do_GET=do_POST

with HTTPServer(("127.0.0.1",0),Fixture) as server, tempfile.TemporaryDirectory(dir="Build") as home:
    Thread(target=server.serve_forever,daemon=True).start()
    try:
        subprocess.run(["Build/test-Translation",str(server.server_port)],check=True,timeout=35,
                       env=dict(os.environ,PAPERDESK_TEST_HOME=str(Path(home).resolve()),NO_PROXY="127.0.0.1",no_proxy="127.0.0.1"))
    finally:
        server.shutdown()
assert requests==[(f"/{n}/chat/completions",None,None) for n in [301,302,303,307,308,200,200]]
print("PASS: 7 requests to the fixture, 0 forwarded, 0 cookies, 0 credentials, 2 uncached 200s")
