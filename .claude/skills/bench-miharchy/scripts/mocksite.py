#!/usr/bin/env python3
"""mocksite.py <raw dir> <log file> <port file>: the site behind the bench's mock source (BenchSource.java).
/list/<chapter> answers the page count, /page/<chapter>/<n> a real page, each after BENCH_SITE_MS (150) as a CDN would.
/url/<chapter>/<n>, the page's image URL request, answers at once.
One line per request in the log: start ms, end ms, path."""
import http.server, os, sys, time

raw, log, port = sys.argv[1:4]
wait = float(os.environ.get("BENCH_SITE_MS", "150")) / 1000
PAGES = 40
manga = sorted(os.path.join(raw, d, f) for d in os.listdir(raw) if not d.startswith("Zero_Scans") for f in os.listdir(os.path.join(raw, d)))
out = open(log, "a", buffering=1)


class Site(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        t = time.time()
        part = self.path.strip("/").split("/")
        if part[0] != "url":
            time.sleep(wait)
        if part[0] == "url":
            body = b"ok"
        elif part[0] == "list":
            body = str(PAGES).encode()
        else:
            n = int(part[-1]) + (PAGES if part[1] == "b" else 0)
            body = open(manga[n % len(manga)], "rb").read()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        out.write(f"{t * 1000:.0f}\t{time.time() * 1000:.0f}\t{self.path}\n")

    def log_message(self, *a):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Site)
with open(port + ".part", "w") as f:
    f.write(str(server.server_port))
os.rename(port + ".part", port)
server.serve_forever()
