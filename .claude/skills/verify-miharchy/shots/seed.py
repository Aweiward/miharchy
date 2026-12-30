#!/usr/bin/env python3
"""Fills a stopped scratch core with the shots' library: 245 manga with drawn covers and made-up titles.

  seed.py <core data dir> <fixture dir> <now, seconds>

Every cover, page and title is drawn or made up here, none is real, and the same input gives the same library. The
fixture dir gets what the mock sources serve (ShotSources.java): catalog.tsv, covers/ and pages/. Prints the counts
and the ids that shots.js opens, as JSON."""
import hashlib, json, os, random, sqlite3, sys, zipfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw, ImageFilter

data, fixture, now = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), int(sys.argv[3])
real = os.path.expanduser("~/.local/share/miharchy")
assert os.path.commonpath([data, real]) != real, "that is the user's own core"
db = sqlite3.connect(os.path.join(data, "core.db"))
assert db.execute("SELECT count(*) FROM manga").fetchone()[0] == 0, "the library is not empty"
rng = random.Random(245)
MS, HOUR, DAY = now * 1000, 3600000, 86400000
SIZE, CATALOG = 245, 90
LANTERN, EMBER, HARBOR, GONE, LOCAL = 7001, 7002, 7003, 9999, 0
A = "Paper Silver Hollow Quiet Crimson Winter Glass Ember Velvet Salt Copper Distant Hidden Gentle Broken Amber Moonlit Wandering".split()
B = "Lantern Harbor Orchard Compass Garden Archive Comet Kitchen Lighthouse Sparrow Railway Festival Atelier Tide Workshop Meadow".split()
C = ["", "", "", " of the North", " Diaries", " at Dusk", " Club", " and the Fox", " Chronicle", ", Again"]
PEOPLE = ["Ren Asakura-Vale", "Mika Thorn", "Jo Haldane", "Sora Linden", "Ada Kestrel", "Noor Vance", "Iris Holloway"]
GENRES = ["Adventure", "Comedy", "Drama", "Fantasy", "Mystery", "Slice of life", "Science fiction", "Sports"]
STORY = ("A lamplighter finds a map that redraws itself each night, and follows it past the last tram stop. "
         "The town she reaches keeps its own calendar, and everyone there has been waiting for her to be late. "
         "With a borrowed bicycle, a stubborn fox and a kettle that never cools, she sets out to return what was lost.")
SPECIAL = ["夜明けの灯台と紙の船", "등대지기의 노래", "The Exceedingly Long and Winding Account of a Clockmaker Who Repaired the Moon and Asked for Nothing"]

titles = SPECIAL[:]
while len(titles) < SIZE + CATALOG:
    t = rng.choice(A) + " " + rng.choice(B) + rng.choice(C)
    if t not in titles:
        titles.append(t)
library, extra = titles[:SIZE], titles[SIZE:]
library[8] = library[7] + " (Color)"   # the library check's duplicate pair


def sha1(s):
    return hashlib.sha1(s.encode()).hexdigest()


def draw_cover(job):
    path, title, seed = job
    r = random.Random(seed)
    w, h = 460, 690
    hue, light = r.randrange(256), r.choice([60, 95, 130, 170, 215])
    ground = Image.new("HSV", (w, h), (hue, r.randrange(60, 200), light)).convert("RGB")
    d = ImageDraw.Draw(ground, "RGBA")
    for y in range(0, h, 6):
        d.rectangle([0, y, w, y + 5], fill=(0, 0, 0, y * 110 // h))
    for _ in range(r.randrange(4, 9)):
        x, y, s = r.randrange(-60, w), r.randrange(-60, h), r.randrange(80, 380)
        color = Image.new("HSV", (1, 1), ((hue + r.choice([0, 25, 110, 140])) % 256, r.randrange(80, 230), r.randrange(80, 255))).convert("RGB").getpixel((0, 0)) + (r.randrange(110, 230),)
        kind = r.randrange(3)
        if kind == 0:
            d.ellipse([x, y, x + s, y + s], fill=color)
        elif kind == 1:
            d.polygon([(x, y + s), (x + s // 2, y), (x + s, y + s)], fill=color)
        else:
            d.rectangle([x, y, x + s // 3, y + s * 2], fill=color)
    d.rectangle([0, h - 150, w, h], fill=(0, 0, 0, 120))
    if title.isascii():   # Pillow's own font has Latin letters only
        for n, word in enumerate(title.split()[:3]):
            d.text((24, h - 138 + n * 42), word, fill=(255, 255, 255, 235), font_size=38)
    ground.save(path, quality=88)


def draw_page(path, n, size):
    r = random.Random(n)
    w, h = size
    im = Image.new("RGB", size, (252, 252, 250))
    d = ImageDraw.Draw(im)
    y = 40
    while y < h - 200:
        row = min(r.randrange(260, 520), h - 40 - y)
        cut = r.randrange(w // 3, 2 * w // 3)
        for x0, x1 in ((40, cut - 10), (cut + 10, w - 40)):
            tone = r.randrange(90, 235)
            d.rectangle([x0, y, x1, y + row], fill=(tone,) * 3, outline=(15, 15, 15), width=5)
            cx, cy, s = (x0 + x1) // 2, y + row // 2, min(x1 - x0, row) // 3
            d.ellipse([cx - s, cy - s, cx + s, cy + s], fill=(255 - tone // 2,) * 3, outline=(15, 15, 15), width=4)
        y += row + 20
    d.text((w // 2, h - 22), str(n + 1), fill=(60, 60, 60), anchor="mm", font_size=26)
    im.save(path, quality=88)


for sub in ("covers", "pages", "strip"):
    os.makedirs(os.path.join(fixture, sub), exist_ok=True)
covers = os.path.join(data, "covers")
os.makedirs(covers, exist_ok=True)
jobs = [(os.path.join(fixture, "covers", f"{i:03d}.jpg"), t, i) for i, t in enumerate(titles)]
with ThreadPoolExecutor(8) as pool:
    list(pool.map(draw_cover, jobs))
    list(pool.map(lambda n: draw_page(os.path.join(fixture, "pages", f"{n:03d}.jpg"), n, (1600, 1100) if n == 5 else (1000, 1450)), range(12)))
    list(pool.map(lambda n: draw_page(os.path.join(fixture, "strip", f"{n:03d}.jpg"), 40 + n, (800, 2000)), range(8)))
# The catalog holds 25 of the library's titles too, so "in library" shows and Migrate finds matches.
picks = list(range(3, 28)) + list(range(SIZE, SIZE + CATALOG))
rng.shuffle(picks)
with open(os.path.join(fixture, "catalog.tsv"), "w") as f:
    for i in picks:
        f.write("\t".join([f"/m/{i:03d}", titles[i], f"{i:03d}.jpg", PEOPLE[i % 7], ", ".join(GENRES[(i + k) % 8] for k in range(3)), STORY]) + "\n")
os.makedirs(os.path.join(data, "downloads", "shots"), exist_ok=True)
for name in ("pages", "strip"):
    with zipfile.ZipFile(os.path.join(fixture, name + ".cbz"), "w", zipfile.ZIP_STORED) as z:
        for page in sorted(os.listdir(os.path.join(fixture, name))):
            z.writestr(zipfile.ZipInfo(page), open(os.path.join(fixture, name, page), "rb").read())

CATEGORIES = ["Reading", "Weekend stack", "On hold", "Finished", "Long strips"]
ids, downloads, queue, history = {}, 0, [], []
with db:
    for n, name in enumerate(CATEGORIES):
        db.execute("INSERT INTO category (id, name, `order`) VALUES (?, ?, ?)", (n + 1, name, n + 1))
    for i, title in enumerate(library):
        source = LOCAL if i % 20 == 19 else GONE if i % 41 == 40 else HARBOR if i % 11 == 10 else EMBER if i % 3 == 2 else LANTERN
        url = title if source == LOCAL else f"/m/{i:03d}"
        cover = f"{title}/cover.jpg?0" if source == LOCAL else f"https://shots.invalid/covers/{i:03d}.jpg"
        joined = MS - (20 + i) * DAY
        status = 6 if i % 13 == 12 else 2 if i % 5 == 4 else 1
        following = i < 60 and status == 1
        mid = db.execute(
            """INSERT INTO manga (source_id, remote_url, remote_title, remote_author, remote_artist, remote_description, remote_genre,
               remote_status, remote_cover, user_favorite_at, state_chapter_last_update, state_chapter_next_update,
               state_chapter_fetch_interval, state_initialized) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,1) RETURNING id""",
            (source, url, title, PEOPLE[i % 7], PEOPLE[(i * 3) % 7], STORY, ", ".join(GENRES[(i + k) % 8] for k in range(4)), status, cover,
             joined, MS - DAY, MS + (i % 12) * DAY if following else None, 7)).fetchone()[0]
        ids[i] = mid
        os.link(os.path.join(fixture, "covers", f"{i:03d}.jpg"), os.path.join(covers, f"{mid}-{sha1(cover)[:16]}"))
        if i % 7 != 6:
            db.execute("INSERT INTO manga_category VALUES (?, ?)", (mid, 1 + (i * i) % 5))
        if i % 17 == 0:
            db.execute("INSERT INTO manga_category VALUES (?, ?)", (mid, 1 + (i * i + 1) % 5))
        count = 0 if i == 50 else 4 + rng.randrange(60)
        read = count if i % 6 == 5 else count * rng.randrange(0, 95) // 100
        newest = MS - rng.randrange(1, 40) * HOUR * 6 if following else MS - rng.randrange(30, 500) * DAY
        for k in range(count):
            number = count - k
            upload = newest - k * 7 * DAY
            # A chapter out before the manga joined came in with it; a later one is an Updates row.
            fetched = upload + HOUR if upload > joined else joined
            is_read = number <= read
            on_disk = i % 4 == 0 and source not in (LOCAL, GONE) and read < number <= read + 4 or i == 12
            path = None
            if on_disk:
                kind = "strip" if i == 12 else "pages"
                path = f"shots/{mid}-{number}.cbz"
                os.link(os.path.join(fixture, kind + ".cbz"), os.path.join(data, "downloads", path))
                downloads += 1
            cid = db.execute(
                """INSERT INTO chapter (manga_id, remote_url, remote_name, remote_scanlator, remote_chapter_number, remote_date_upload, remote_order,
                   user_read, user_bookmark, user_last_page_read, state_date_fetch, page_count, download_path) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?) RETURNING id""",
                (mid, f"{url}/{number}", f"Chapter {number}" + (": " + rng.choice(B) + " Song" if number % 4 == 0 else ""), "Lamp Room" if number % 3 == 0 else "Night Ferry",
                 float(number), upload, k, int(is_read), int(rng.random() < 0.04), 3 if number == read + 1 and i % 3 == 0 else 0, fetched,
                 (8 if i == 12 else 12) if on_disk else 0, path)).fetchone()[0]
            if is_read and number > read - 3 and i < 80:
                history.append((mid, cid, MS - (i * 9 + (read - number) * 5) * HOUR - 1800000, 240000 + number * 1000))
            if i in (3, 5, 6, 9) and read + 4 < number <= read + 7:
                queue.append(cid)
    db.executemany("INSERT INTO history (manga_id, chapter_id, read_at, read_duration) VALUES (?,?,?,?)", history)
    for n, cid in enumerate(queue):
        failed = n == 4
        db.execute("INSERT INTO download_queue VALUES (?,?,?,?,?,?)", (cid, n, "ERROR" if failed else "QUEUED", 3 if failed else 0, "network" if failed else None, "HTTP error 503" if failed else None))
    meta = lambda scope, owner, key, value: db.execute("INSERT INTO metas VALUES (?,?,?,?) ON CONFLICT DO UPDATE SET value = excluded.value", (scope, owner, "miharchy." + key, value if isinstance(value, str) else json.dumps(value)))
    # Nothing runs behind a shot: no library update, no backup, no auto-download.
    for key, value in {"globalUpdateInterval": "0", "backupInterval": "0", "autoDownloadNewChapters": "false",
                       # A mark read asks before it would push to a tracker, and the reader never pushes.
                       "trackOnMarkRead": "ask", "trackAfterReading": "false", "pinnedSources": ["7001"], "lastUsedSource": "7002",
                       "enabledLanguages": ["all", "en", "es", "other"], "sourceNames": {str(GONE): "Old Quay"},
                       "savedSearches": [{"source": "7001", "name": "Harbors", "query": "harbor", "filters": []}, {"source": "7001", "name": "Quiet ones", "query": "quiet", "filters": []}],
                       "feed": [{"source": "7002", "savedSearch": None}, {"source": "7001", "savedSearch": "Harbors"}]}.items():
        meta("global", 0, key, value)
    meta("global", 0, "lastUpdateFailed", [{"mangaId": ids[i], "title": library[i], "source": "Ember Scans (EN)", "kind": "network", "message": "HTTP error 503"} for i in (5, 8)])
    meta("manga", ids[0], "notes", "Reread **chapter 4** before the next volume.\n\n- the map changes\n- the fox knows")
    meta("manga", ids[12], "readingMode", "webtoon")
    # A made-up login, never sent: the tracking panel needs one to show its fields.
    for key, value in {"username": "shots", "password": "shots", "displayUsername": "shots"}.items():
        db.execute("INSERT INTO tracker_pref VALUES (2, ?, ?)", (key, value))
    db.execute("""INSERT INTO manga_track (manga_id, tracker_id, remote_id, remote_url, title, last_chapter_read, total_chapters, status, score, start_date)
                  VALUES (?, 2, 1, 'https://shots.invalid/track/1', ?, 2, 60, 1, 8, ?)""", (ids[0], library[0], MS - 90 * DAY))
for i in range(19, SIZE, 20):   # the local manga's folders, for the local source
    folder = os.path.join(data, "local", library[i], "Chapter 1")
    os.makedirs(folder)
    os.link(os.path.join(fixture, "covers", f"{i:03d}.jpg"), os.path.join(data, "local", library[i], "cover.jpg"))
    for n in range(3):
        os.link(os.path.join(fixture, "pages", f"{n:03d}.jpg"), os.path.join(folder, f"{n:03d}.jpg"))
one = lambda sql: db.execute(sql).fetchone()[0]
# Setup's phone step shows a QR code: a drawn one does, it is only looked at.
qr = Image.new("1", (29, 29), 1)
for x in range(4, 25):
    for y in range(4, 25):
        qr.putpixel((x, y), rng.randrange(2))
qr.resize((174, 174), 0).save(os.path.join(fixture, "qr.png"))
print(json.dumps({
    "manga": one("SELECT count(*) FROM manga WHERE user_favorite_at IS NOT NULL"), "chapters": one("SELECT count(*) FROM chapter"),
    "categories": one("SELECT count(*) FROM category WHERE id > 0"), "unread": one("SELECT count(*) FROM chapter WHERE user_read = 0"),
    "downloaded": downloads, "bookmarked": one("SELECT count(*) FROM chapter WHERE user_bookmark = 1"), "history": len(history), "queued": len(queue),
    "ids": {"notes": ids[0], "webtoon": ids[12], "paged": ids[4], "empty": ids[50], "gone": ids[40]}}))
