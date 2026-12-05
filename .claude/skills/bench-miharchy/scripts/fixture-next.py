#!/usr/bin/env python3
"""fixture-next.py <fixture dir> <raw dir>: adds "Bench next", one manga with three downloaded 20-page chapters, to a
copy of a fixture, for the transition scenario; ids.json gains "next". The library's other rows stay as they were."""
import json, os, sqlite3, sys, time, zipfile

fix, raw = sys.argv[1:3]
data = os.path.join(fix, "data")
pages = sorted(os.path.join(raw, d, f) for d in os.listdir(raw) if not d.startswith("Zero_Scans") for f in os.listdir(os.path.join(raw, d)))
db = sqlite3.connect(os.path.join(data, "core.db"))
now = int(time.time() * 1000)
with db:
    c = db.cursor()
    source = c.execute("SELECT source_id FROM manga LIMIT 1").fetchone()[0]
    c.execute("""INSERT INTO manga (source_id, remote_url, remote_title, remote_author, remote_description, remote_genre, remote_status,
                 remote_cover, user_favorite_at, state_chapter_last_update, state_initialized) VALUES (?,?,?,?,?,?,?,?,?,?,1)""",
              (source, "/manga/bench-next", "Bench next", "Bench Author", "A bench fixture.", "Action", 1, "", now, now))
    mid = c.execute("SELECT last_insert_rowid()").fetchone()[0]
    ids = []
    for number in (1, 2, 3):
        name = f"next-{number}.cbz"
        cbz = os.path.join(data, "downloads", "bench", name)
        with zipfile.ZipFile(cbz, "w", zipfile.ZIP_STORED) as z:
            for n, p in enumerate([pages[(k + (number - 1) * 20) % len(pages)] for k in range(20)]):
                z.write(p, f"{n + 1:03d}{os.path.splitext(p)[1]}")
        c.execute("""INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_date_upload, remote_order, user_read,
                     state_date_fetch, download_path, page_count) VALUES (?,?,?,?,?,?,0,?,?,20)""",
                  (mid, f"/chapter/bench-next-{number}", f"Ch. {number}", float(number), now - (3 - number) * 86400000, 3 - number, now, f"bench/{name}"))
        ids.append(c.execute("SELECT last_insert_rowid()").fetchone()[0])
path = os.path.join(fix, "ids.json")
out = json.load(open(path))
out["next"] = {"manga": mid, "chapters": ids, "pages": 20}
json.dump(out, open(path, "w"))
print(json.dumps(out["next"]))
