#!/usr/bin/env python3
"""fixture-slices.py <fixture dir> <raw dir>: adds "Bench slices", one webtoon manga whose downloaded chapter is the
long-strip pages cut into 690x1600 JPEG slices, to a copy of a fixture; ids.json gains "slices". The webtoon chapter's
pages are up to 22,400 rows tall, so a 10 s scroll never leaves its second page; at the strip's width each slice is
about 3,800 px, so the same scroll crosses about six slices that must be fetched and decoded. Other rows stay as they were."""
import io, json, os, sqlite3, sys, time, zipfile
from PIL import Image

fix, raw = sys.argv[1:3]
data = os.path.join(fix, "data")
ROWS = 1600
strips = sorted(os.path.join(raw, d, f) for d in os.listdir(raw) if d.startswith("Zero_Scans") for f in os.listdir(os.path.join(raw, d)))
cbz = os.path.join(data, "downloads", "bench", "slices.cbz")
n = 0
with zipfile.ZipFile(cbz, "w", zipfile.ZIP_STORED) as z:
    for p in strips:
        im = Image.open(p).convert("RGB")
        if im.width != 690:
            continue
        for y in range(0, im.height - ROWS // 4, ROWS):
            buf = io.BytesIO()
            im.crop((0, y, 690, min(y + ROWS, im.height))).save(buf, "JPEG", quality=90)
            n += 1
            z.writestr(f"{n:03d}.jpg", buf.getvalue())
db = sqlite3.connect(os.path.join(data, "core.db"))
now = int(time.time() * 1000)
with db:
    c = db.cursor()
    source = c.execute("SELECT source_id FROM manga LIMIT 1").fetchone()[0]
    c.execute("""INSERT INTO manga (source_id, remote_url, remote_title, remote_author, remote_description, remote_genre, remote_status,
                 remote_cover, user_favorite_at, state_chapter_last_update, state_initialized) VALUES (?,?,?,?,?,?,?,?,?,?,1)""",
              (source, "/manga/bench-slices", "Bench slices", "Bench Author", "A bench fixture.", "Action", 1, "", now, now))
    mid = c.execute("SELECT last_insert_rowid()").fetchone()[0]
    c.execute("""INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_date_upload, remote_order, user_read,
                 state_date_fetch, download_path, page_count) VALUES (?,?,?,?,?,?,0,?,?,?)""",
              (mid, "/chapter/bench-slices-1", "Ch. 1", 1.0, now, 0, now, "bench/slices.cbz", n))
    chapter = c.execute("SELECT last_insert_rowid()").fetchone()[0]
    c.execute("INSERT INTO metas (scope, owner, key, value) VALUES ('manga', ?, 'miharchy.readingMode', 'webtoon')", (mid,))
path = os.path.join(fix, "ids.json")
out = json.load(open(path))
out["slices"] = {"manga": mid, "chapter": chapter, "pages": n}
json.dump(out, open(path, "w"))
print(json.dumps(out["slices"]))
