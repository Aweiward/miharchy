#!/usr/bin/env python3
"""Writes the bench library into a stopped core's data folder.

  fixtures.py <data dir> <raw dir> <covers dir> <shape.json> <library size> <source id>

The library takes its shape (chapters per manga, read chapters, categories)
from shape.json, a list of {chapters, read, cats} sampled from a real library,
cycled to <library size> manga. Each manga's cover is a real cover placed
in core's covers cache under the name core looks for, so no cover reaches the
network. Four more manga hold the reading fixtures as downloaded .cbz
chapters: a 200-page chapter of real manga pages (ltr, rtl, vertical) and
a webtoon chapter of real long-strip pages. Prints the ids as JSON.
"""
import hashlib, json, os, sqlite3, sys, time, zipfile

data, raw, covers, shape_path, size, source = sys.argv[1:7]
size, source = int(size), int(source)
db = sqlite3.connect(os.path.join(data, "core.db"))
shape = json.load(open(shape_path))
cover_files = sorted(os.path.join(covers, f) for f in os.listdir(covers))
manga_pages = sorted(os.path.join(raw, d, f) for d in os.listdir(raw) if not d.startswith("Zero_Scans") for f in os.listdir(os.path.join(raw, d)))
strip_pages = sorted(os.path.join(raw, d, f) for d in os.listdir(raw) if d.startswith("Zero_Scans") for f in os.listdir(os.path.join(raw, d)))
assert len(manga_pages) >= 40 and len(strip_pages) >= 10, "fetch the raw fixtures first (SKILL.md)"

WORDS = "silver tide hollow ember lantern quiet thorn velvet orbit cinder maple raven glass summit drift ivory harbor static bloom vector".split()
# The clock is the build time: Updates shows the last 3 months, so an old fixture shows none. Rebuild a stale one.
NOW = int(time.time() * 1000)
DAY = 86400000
# Every manga joined a year ago. A quarter still get a chapter a week up to now; the rest stopped 400 days ago.
JOINED = NOW - 365 * DAY
CATEGORIES = ["Reading", "Plan to read", "Completed", "On hold", "Favorites"]


def sha1(s):
    return hashlib.sha1(s.encode()).hexdigest()


def add_cover(manga_id, url, i):
    # From a hash of i, not i itself: titles sort by a word picked from i, and i % 40 would give a screen of
    # neighbouring titles the same few covers.
    dst = os.path.join(data, "covers", f"{manga_id}-{sha1(url)[:16]}")
    os.link(cover_files[int(sha1(str(i))[:8], 16) % len(cover_files)], dst)


def add_manga(c, i, title, chapters, read, cats):
    url = f"/manga/bench-{i:05d}"
    cover = f"https://bench.invalid/covers/{i:05d}.jpg"
    c.execute("""INSERT INTO manga (source_id, remote_url, remote_title, remote_author, remote_description, remote_genre, remote_status,
                 remote_cover, user_favorite_at, state_chapter_last_update, state_initialized) VALUES (?,?,?,?,?,?,?,?,?,?,1)""",
              (source, url, title, "Bench Author", "A bench fixture.", "Action, Drama", 1, cover, JOINED - i * 60000, NOW - i * 3600000))
    mid = c.execute("SELECT last_insert_rowid()").fetchone()[0]
    rows = []
    newest = NOW if i % 4 == 0 else NOW - 400 * DAY
    for k in range(chapters):
        number = chapters - k
        upload = newest - k * 7 * DAY
        # A chapter out before the manga joined came in with it; a later one was fetched an hour after its upload.
        fetched = max(upload + 3600000, JOINED - i * 60000)
        rows.append((mid, f"/chapter/bench-{i:05d}-{number:05d}", f"Ch. {number}", float(number), upload, k,
                     1 if number <= read else 0, fetched))
    c.executemany("""INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_date_upload, remote_order, user_read, state_date_fetch)
                     VALUES (?,?,?,?,?,?,?,?)""", rows)
    for k in range(cats):
        c.execute("INSERT INTO manga_category (manga_id, category_id) VALUES (?, (SELECT id FROM category WHERE `order` = ?))", (mid, k))
    add_cover(mid, cover, i)
    return mid


def add_reading(c, i, title, pages, name):
    mid = add_manga(c, i, title, 1, 0, 0)
    folder = os.path.join(data, "downloads", "bench")
    os.makedirs(folder, exist_ok=True)
    cbz = os.path.join(folder, name)
    if not os.path.exists(cbz):
        with zipfile.ZipFile(cbz, "w", zipfile.ZIP_STORED) as z:
            for n, p in enumerate(pages):
                z.write(p, f"{n + 1:03d}{os.path.splitext(p)[1]}")
    chapter = c.execute("SELECT id FROM chapter WHERE manga_id = ?", (mid,)).fetchone()[0]
    c.execute("UPDATE chapter SET download_path = ?, page_count = ? WHERE id = ?", (f"bench/{name}", len(pages), chapter))
    return {"manga": mid, "chapter": chapter, "pages": len(pages)}


os.makedirs(os.path.join(data, "covers"), exist_ok=True)
with db:
    c = db.cursor()
    for n, name in enumerate(CATEGORIES):
        c.execute("INSERT INTO category (name, `order`) VALUES (?, ?)", (name, n))
    for i in range(size):
        s = shape[i % len(shape)]
        title = f"{WORDS[i % 20].title()} {WORDS[(i * 7) % 20].title()} {WORDS[(i * 13) % 20]} {i:05d}"
        add_manga(c, i, title, s["chapters"], s["read"], min(s["cats"], len(CATEGORIES)))
    two_hundred = [manga_pages[k % len(manga_pages)] for k in range(200)]
    out = {
        "ltr": add_reading(c, size, "Bench 200 left to right", two_hundred, "two-hundred.cbz"),
        "rtl": add_reading(c, size + 1, "Bench 200 right to left", two_hundred, "two-hundred.cbz"),
        "vertical": add_reading(c, size + 2, "Bench 200 vertical", two_hundred, "two-hundred.cbz"),
        "webtoon": add_reading(c, size + 3, "Bench webtoon", strip_pages, "webtoon.cbz"),
    }
print(json.dumps(out))
