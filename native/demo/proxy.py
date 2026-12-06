#!/usr/bin/env python3
# proxy.py <port> <core url> [--fail i,j] [--truncate i,j] [--png]: core's page route with faults, for the checks.
# --fail: those pages answer HTTP 500. --truncate: those pages lose their second half (a damaged JPEG, status 200).
# --png: every page re-encoded as PNG by page % 4: 0 RGB, 1 RGBA (a transparent band), 2 palette + tRNS, 3 gray + alpha.
import io, sys, urllib.request, http.server
from functools import lru_cache
from PIL import Image

port, core = int(sys.argv[1]), sys.argv[2]
args = sys.argv[3:]
def ints(flag): return {int(x) for x in args[args.index(flag) + 1].split(",")} if flag in args else set()
FAIL, TRUNC, PNG = ints("--fail"), ints("--truncate"), "--png" in args

def png(b, i):
    im = Image.open(io.BytesIO(b)).convert("RGB")
    kind = i % 4
    if kind == 1:
        a = Image.new("L", im.size, 255)
        a.paste(0, (0, im.size[1] // 3, im.size[0], im.size[1] // 2))   # fully transparent band
        a.paste(128, (0, im.size[1] // 2, im.size[0], 2 * im.size[1] // 3))   # half transparent band
        im.putalpha(a)
    elif kind == 2:
        im = im.convert("P", palette=Image.ADAPTIVE, colors=64)
        im.info["transparency"] = im.getpixel((0, 0))   # the corner colour is transparent
    elif kind == 3:
        g = im.convert("L"); a = Image.new("L", im.size, 255); a.paste(0, (0, 0, im.size[0] // 4, im.size[1])); g.putalpha(a); im = g
    out = io.BytesIO(); im.save(out, "PNG", transparency=im.info.get("transparency")) if kind == 2 else im.save(out, "PNG")
    return out.getvalue()

@lru_cache(maxsize=256)
def fetch(path, auth):
    rq = urllib.request.Request(core + path, headers={"Authorization": auth})
    with urllib.request.urlopen(rq) as r:
        return r.read(), r.headers.get("X-Image-Size")

class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_GET(self):
        i = int(self.path.rstrip("/").split("/")[-1])
        if i in FAIL:
            self.send_response(500); self.send_header("Content-Length", "0"); self.end_headers(); print("500", i, flush=True); return
        body, size = fetch(self.path, self.headers.get("Authorization", ""))
        if PNG: body = png(body, i)
        if i in TRUNC: body = body[: len(body) // 2]; print("truncated", i, flush=True)
        self.send_response(200)
        self.send_header("Content-Type", "image/png" if PNG else "image/jpeg")
        if size: self.send_header("X-Image-Size", size)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)

http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
