#!/usr/bin/env python3
"""fetch-assets.py: download and prepare verified CC/PD showcase comics outside git.

Reads site/tools/catalog.json, downloads every pinned asset into $MIHARCHY_VERIFY_DIR/assets/raw/,
enforces the pre-2026-10-08 pin on Pepper&Carrot (ep01-ep39) and MiniFantasyTheater (001-040),
extracts covers and chapter pages into $MIHARCHY_VERIFY_DIR/assets/catalog/<slug>/,
re-panels Wuffle Chapter 5 (The Carrot Hunt, CC0 1.0) into a single-column vertical webtoon strip,
prepares the 2 Local-source manga under $MIHARCHY_VERIFY_DIR/assets/local/,
and writes $MIHARCHY_VERIFY_DIR/assets/manifest.json for ShowcaseSources.java and seed.py.
"""
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib, json, os, re, shutil, subprocess, sys, tempfile, threading, time, urllib.error, urllib.parse, urllib.request, zipfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
CATALOG_PATH = HERE / "catalog.json"
RUN = Path(os.environ.get("MIHARCHY_VERIFY_DIR") or (os.environ.get("TMPDIR", "/tmp") + "/miharchy-verify/showcase"))
ASSETS = RUN / "assets"
RAW = ASSETS / "raw"
OUT_CAT = ASSETS / "catalog"
OUT_LOCAL = ASSETS / "local"
OUT_ICONS = ASSETS / "icons"

UA = "MiharchyShowcaseFetcher/1.0 (https://github.com/Aweiward/miharchy; contact via GitHub issues)"
IMG_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp"}
WIKI_LOCK = threading.Lock()
WIKI_LAST = [0.0]


def natkey(s):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", s)]


def raw_path(url):
    h = hashlib.sha256(url.encode("utf-8")).hexdigest()[:16]
    base = Path(urllib.parse.unquote(urllib.parse.urlparse(url).path)).name
    safe = re.sub(r"[^A-Za-z0-9._-]+", "_", base)[:80] or "file"
    return RAW / f"{h}_{safe}"


def download_one(url):
    dest = raw_path(url)
    if dest.exists() and dest.stat().st_size > 0:
        return url, dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    is_wiki = "wikimedia.org" in urllib.parse.urlparse(url).netloc
    last_err = None
    for attempt in range(6):
        try:
            if is_wiki:
                with WIKI_LOCK:
                    wait = 1.1 - (time.monotonic() - WIKI_LAST[0])
                    if wait > 0:
                        time.sleep(wait)
                    req = urllib.request.Request(url, headers={"User-Agent": UA})
                    with urllib.request.urlopen(req, timeout=90) as r, open(tmp, "wb") as f:
                        shutil.copyfileobj(r, f, length=256 * 1024)
                    WIKI_LAST[0] = time.monotonic()
            else:
                req = urllib.request.Request(url, headers={"User-Agent": UA})
                with urllib.request.urlopen(req, timeout=90) as r, open(tmp, "wb") as f:
                    shutil.copyfileobj(r, f, length=256 * 1024)
            if tmp.stat().st_size == 0:
                raise RuntimeError("empty response")
            tmp.replace(dest)
            return url, dest
        except urllib.error.HTTPError as e:
            last_err = e
            if tmp.exists():
                tmp.unlink()
            if e.code == 429:
                ra = e.headers.get("Retry-After")
                delay = float(ra) if ra and ra.isdigit() else 5.0 * (attempt + 1)
                time.sleep(min(delay, 30.0))
            elif e.code == 404:
                break
            else:
                time.sleep(2.0 * (attempt + 1))
        except Exception as e:
            last_err = e
            if tmp.exists():
                tmp.unlink()
            time.sleep(2.0 * (attempt + 1))
    raise RuntimeError(f"download failed for {url}: {last_err}")


def enforce_pins(catalog):
    """Fail fast if Pepper&Carrot or MiniFantasyTheater include items after 2026-10-08."""
    for t in catalog["titles"]:
        if t["slug"] == "pepper-and-carrot":
            for ch in t["chapters"]:
                if ch["number"] > 39:
                    raise SystemExit(f"refusing Pepper&Carrot episode {ch['number']} (> 39)")
                for u in ch.get("urls", []):
                    m = re.search(r"/ep(\d+)_", u)
                    if not m or int(m.group(1)) > 39:
                        raise SystemExit(f"refusing Pepper&Carrot URL outside ep01-ep39: {u}")
        if t["slug"] == "minifantasytheater":
            for ch in t["chapters"]:
                for u in ch.get("urls", []):
                    m = re.search(r"en_(\d+)_miniFantasyTheater\.jpg$", u)
                    if not m or int(m.group(1)) > 40:
                        raise SystemExit(f"refusing MiniFantasyTheater strip > 040: {u}")


def save_jpeg(img, dest, max_w=1600, quality=88):
    dest.parent.mkdir(parents=True, exist_ok=True)
    if img.mode not in ("RGB",):
        if img.mode in ("RGBA", "LA") or ("transparency" in img.info):
            bg = Image.new("RGB", img.size, (255, 255, 255))
            rgba = img.convert("RGBA")
            bg.paste(rgba, mask=rgba.split()[3])
            img = bg
        else:
            img = img.convert("RGB")
    if max_w and img.width > max_w:
        nh = max(1, round(img.height * max_w / img.width))
        img = img.resize((max_w, nh), Image.Resampling.LANCZOS)
    img.save(dest, "JPEG", quality=quality, optimize=True)


def render_pdf_pages(pdf_path, first_page, last_page, out_dir, dpi=150, max_w=1500):
    with tempfile.TemporaryDirectory() as td:
        prefix = Path(td) / "p"
        subprocess.run(
            ["pdftoppm", "-jpeg", "-jpegopt", "quality=92", "-r", str(dpi),
             "-f", str(first_page), "-l", str(last_page), str(pdf_path), str(prefix)],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
        )
        imgs = sorted(Path(td).glob("p-*.jpg"), key=lambda p: natkey(p.name))
        out = []
        for idx, src in enumerate(imgs, 1):
            dst = out_dir / f"{idx:03d}.jpg"
            with Image.open(src) as im:
                save_jpeg(im, dst, max_w=max_w)
            out.append(dst)
        return out


def render_djvu_pages(djvu_path, first_page, last_page, out_dir):
    out = []
    with tempfile.TemporaryDirectory() as td:
        for pno in range(first_page, last_page + 1):
            ppm = Path(td) / f"p{pno:03d}.ppm"
            r = subprocess.run(
                ["ddjvu", "-format=ppm", f"-page={pno}", str(djvu_path), str(ppm)],
                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
            )
            if r.returncode != 0 or not ppm.exists():
                break
            dst = out_dir / f"{len(out) + 1:03d}.jpg"
            with Image.open(ppm) as im:
                save_jpeg(im, dst, max_w=1500)
            out.append(dst)
    return out


def extract_epub_pages(epub_path, out_dir, max_pages=None):
    out = []
    with zipfile.ZipFile(epub_path) as zf:
        # Prefer spine order via OPF if available, fallback to natural image order
        names = [n for n in zf.namelist() if not n.endswith("/") and Path(n).suffix.lower() in IMG_EXTS and "MACOSX" not in n]
        # Filter out tiny icons/logos if we have real pages
        sized = []
        for n in sorted(names, key=natkey):
            info = zf.getinfo(n)
            if info.file_size >= 12 * 1024:
                sized.append(n)
        chosen = sized or sorted(names, key=natkey)
        if max_pages:
            chosen = chosen[:max_pages]
        for idx, name in enumerate(chosen, 1):
            dst = out_dir / f"{idx:03d}.jpg"
            with zf.open(name) as fp, Image.open(fp) as im:
                save_jpeg(im, dst, max_w=1500)
            out.append(dst)
    return out


def extract_cbr_pages(cbr_path, out_dir, max_pages=None):
    out = []
    with tempfile.TemporaryDirectory() as td:
        subprocess.run(["bsdtar", "-xf", str(cbr_path), "-C", td], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        files = sorted(
            [p for p in Path(td).rglob("*") if p.is_file() and p.suffix.lower() in IMG_EXTS and not p.name.startswith(".")],
            key=lambda p: natkey(str(p.relative_to(td))),
        )
        if max_pages:
            files = files[:max_pages]
        for idx, src in enumerate(files, 1):
            dst = out_dir / f"{idx:03d}.jpg"
            with Image.open(src) as im:
                save_jpeg(im, dst, max_w=1500)
            out.append(dst)
    return out


def detect_wuffle_panels(im):
    """Detect the 4 bordered panels of a 2x2 Wuffle Carrot Hunt page (CC0).

    Each page has a parchment background (~245,240,215) and crisp dark panel borders (<110)
    arranged cleanly in 2 rows x 2 columns in the upper ~84% of the page (above the footer grass).
    Returns 4 cropped PIL Images in reading order: TL, TR, BL, BR.
    """
    w, h = im.size
    gray = im.convert("L")
    px = gray.load()
    # Search quadrants within the comic frame (skip header title at y < 5% and grass footer at y > 84%)
    y_top, y_mid, y_bot = int(h * 0.05), int(h * 0.445), int(h * 0.84)
    x_left, x_mid, x_right = int(w * 0.04), int(w * 0.50), int(w * 0.96)
    quads = [
        (x_left, y_top, x_mid, y_mid),
        (x_mid, y_top, x_right, y_mid),
        (x_left, y_mid, x_mid, y_bot),
        (x_mid, y_mid, x_right, y_bot),
    ]
    panels = []
    for x0, y0, x1, y1 in quads:
        qw, qh = x1 - x0, y1 - y0
        # Count dark border pixels per column and per row (panel borders span >55% of quadrant side)
        col_dark = [sum(1 for y in range(y0, y1, 2) if px[x, y] < 110) for x in range(x0, x1)]
        row_dark = [sum(1 for x in range(x0, x1, 2) if px[x, y] < 110) for y in range(y0, y1)]
        col_thresh = (qh / 2) * 0.45
        row_thresh = (qw / 2) * 0.45
        xs = [x0 + i for i, c in enumerate(col_dark) if c >= col_thresh]
        ys = [y0 + i for i, c in enumerate(row_dark) if c >= row_thresh]
        if len(xs) >= 2 and len(ys) >= 2 and (xs[-1] - xs[0]) > qw * 0.5 and (ys[-1] - ys[0]) > qh * 0.5:
            bx0, bx1, by0, by1 = xs[0], xs[-1] + 1, ys[0], ys[-1] + 1
            panels.append(im.crop((bx0, by0, bx1, by1)))
        else:
            # Fallback to fixed quadrant proportions measured on Carrot Hunt pages
            mx, my = int(qw * 0.04), int(qh * 0.04)
            panels.append(im.crop((x0 + mx, y0 + my, x1 - mx, y1 - my)))
    return panels


def build_wuffle_webtoon(raw_files, out_dir):
    """Re-panel CC0 Wuffle Carrot Hunt 2x2 pages into a single-column 800px vertical webtoon strip."""
    strip_w = 800
    pad_x = 24
    panel_w = strip_w - 2 * pad_x
    gap_y = 36
    bg_color = (250, 249, 245)  # clean warm-white webtoon canvas

    all_panels = []
    # Use pages 1..12 (48 vibrant full-color panels -> 16 seamless vertical slices)
    for f in raw_files[:12]:
        with Image.open(f) as im:
            im = im.convert("RGB")
            for p in detect_wuffle_panels(im):
                nh = max(1, round(p.height * panel_w / p.width))
                all_panels.append(p.resize((panel_w, nh), Image.Resampling.LANCZOS))

    # Pack 3 panels per vertical slice (0px seam between slices in webtoon mode!)
    out = []
    per_slice = 3
    for i in range(0, len(all_panels), per_slice):
        chunk = all_panels[i : i + per_slice]
        total_h = sum(p.height for p in chunk) + gap_y * len(chunk)
        canvas = Image.new("RGB", (strip_w, total_h), bg_color)
        y = gap_y // 2
        for p in chunk:
            canvas.paste(p, (pad_x, y))
            y += p.height + gap_y
        dst = out_dir / f"{len(out) + 1:03d}.jpg"
        save_jpeg(canvas, dst, max_w=None, quality=90)
        out.append(dst)
    return out


def make_source_icon(dest, hex_color, glyph):
    dest.parent.mkdir(parents=True, exist_ok=True)
    size = 128
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)
    r = int(hex_color[1:3], 16)
    g = int(hex_color[3:5], 16)
    b = int(hex_color[5:7], 16)
    draw.rounded_rectangle((4, 4, size - 4, size - 4), radius=26, fill=(r, g, b, 255))
    # Subtle inner border
    draw.rounded_rectangle((6, 6, size - 6, size - 6), radius=24, outline=(255, 255, 255, 45), width=2)
    font = None
    for cand in [
        "/usr/share/fonts/TTF/Inter-Bold.ttf",
        "/usr/share/fonts/inter/Inter-Bold.ttf",
        "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/noto/NotoSans-Bold.ttf",
    ]:
        if os.path.exists(cand):
            font = ImageFont.truetype(cand, 52)
            break
    if font is None:
        font = ImageFont.load_default()
    bbox = draw.textbbox((0, 0), glyph, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.text(((size - tw) / 2 - bbox[0], (size - th) / 2 - bbox[1] - 2), glyph, fill=(255, 255, 255, 245), font=font)
    im.save(dest, "PNG")


def autocrop_white(im, thresh=242, pad=16):
    """Trim uniform near-white outer margins from a scanned comic PDF page."""
    gray = im.convert("L")
    w, h = gray.size
    px = gray.load()
    xs = [x for x in range(w) if any(px[x, y] < thresh for y in range(0, h, 4))]
    ys = [y for y in range(h) if any(px[x, y] < thresh for x in range(0, w, 4))]
    if not xs or not ys:
        return im
    x0 = max(0, xs[0] - pad)
    x1 = min(w, xs[-1] + 1 + pad)
    y0 = max(0, ys[0] - pad)
    y1 = min(h, ys[-1] + 1 + pad)
    return im.crop((x0, y0, x1, y1))


def prepare_cover(title_spec, out_path):
    if out_path.exists() and out_path.stat().st_size > 0:
        return
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cov = title_spec["cover"]
    src = raw_path(cov["url"])
    ctype = cov["type"]
    if ctype == "image":
        with Image.open(src) as im:
            save_jpeg(im, out_path, max_w=None if im.height < 1000 else 1200, quality=90)
    elif ctype == "strip_panel":
        # Extract one crisp single panel from a multi-panel horizontal strip (e.g. 3-panel Mimi & Eunice)
        # so the portrait cover card shows clean readable art from the licensed file instead of a zoomed gutter crop.
        with Image.open(src) as im:
            im = im.convert("RGB")
            cols = int(cov.get("panels", 3))
            idx = int(cov.get("panelIndex", 0))
            pw = im.width / cols
            pad = int(cov.get("pad", 12))
            box = (int(idx * pw) + pad, 0, int((idx + 1) * pw) - pad, im.height)
            save_jpeg(im.crop(box), out_path, max_w=1000, quality=92)
    elif ctype == "pdf_page":
        with tempfile.TemporaryDirectory() as td:
            dpi = int(cov.get("dpi", 160))
            pages = render_pdf_pages(src, cov["page"], cov["page"], Path(td), dpi=dpi, max_w=None if cov.get("crop") else 1500)
            if cov.get("crop"):
                x0, y0, x1, y1 = cov["crop"]
                with Image.open(pages[0]) as im:
                    w, h = im.size
                    save_jpeg(im.crop((int(w * x0), int(h * y0), int(w * x1), int(h * y1))), out_path, max_w=1200, quality=92)
            elif cov.get("autocrop"):
                with Image.open(pages[0]) as im:
                    save_jpeg(autocrop_white(im), out_path, max_w=1200, quality=90)
            else:
                shutil.copyfile(pages[0], out_path)
    elif ctype == "djvu_page":
        with tempfile.TemporaryDirectory() as td:
            pages = render_djvu_pages(src, cov["page"], cov["page"], Path(td))
            shutil.copyfile(pages[0], out_path)
    elif ctype == "epub_page":
        with tempfile.TemporaryDirectory() as td:
            pages = extract_epub_pages(src, Path(td), max_pages=cov.get("pageIndex", 0) + 1)
            shutil.copyfile(pages[cov.get("pageIndex", 0)], out_path)
    else:
        raise RuntimeError(f"unknown cover type: {ctype}")


def prepare_chapter(slug, ch, out_dir):
    marker = out_dir / ".done"
    if marker.exists():
        return sorted(out_dir.glob("*.jpg"), key=lambda p: natkey(p.name))
    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    ctype = ch["type"]
    if ctype == "images":
        max_w = 1800 if slug == "pepper-and-carrot" and ch["number"] >= 38 else 1400
        out = []
        for idx, u in enumerate(ch["urls"], 1):
            dst = out_dir / f"{idx:03d}.jpg"
            with Image.open(raw_path(u)) as im:
                save_jpeg(im, dst, max_w=max_w)
            out.append(dst)
    elif ctype == "wuffle_webtoon":
        out = build_wuffle_webtoon([raw_path(u) for u in ch["urls"]], out_dir)
    elif ctype == "pdf":
        out = render_pdf_pages(raw_path(ch["url"]), ch["firstPage"], ch["lastPage"], out_dir, dpi=140)
    elif ctype == "djvu":
        out = render_djvu_pages(raw_path(ch["url"]), ch["firstPage"], ch["lastPage"], out_dir)
    elif ctype == "epub":
        out = extract_epub_pages(raw_path(ch["url"]), out_dir, max_pages=ch.get("maxPages"))
    elif ctype == "cbr":
        out = extract_cbr_pages(raw_path(ch["url"]), out_dir, max_pages=ch.get("maxPages"))
    else:
        raise RuntimeError(f"unknown chapter type: {ctype}")
    if not out:
        raise RuntimeError(f"no pages extracted for {slug} ch {ch['number']}")
    marker.write_text(str(len(out)))
    return out


def pack_cbz(pages, cbz_path):
    cbz_path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(cbz_path, "w", compression=zipfile.ZIP_STORED) as zf:
        for p in pages:
            zf.write(p, arcname=p.name)


def main():
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    enforce_pins(catalog)
    ASSETS.mkdir(parents=True, exist_ok=True)

    # 1. Collect all unique download URLs
    urls = []
    seen = set()
    def add_url(u):
        if u and u not in seen:
            seen.add(u)
            urls.append(u)

    for t in catalog["titles"]:
        add_url(t["cover"]["url"])
        for ch in t["chapters"]:
            if "url" in ch:
                add_url(ch["url"])
            for u in ch.get("urls", []):
                add_url(u)

    print(f"Downloading {len(urls)} pinned files into {RAW} ...", flush=True)
    done = 0
    failed = []
    with ThreadPoolExecutor(max_workers=6) as pool:
        futs = {pool.submit(download_one, u): u for u in urls}
        for fut in as_completed(futs):
            u = futs[fut]
            try:
                fut.result()
                done += 1
                if done % 50 == 0 or done == len(urls):
                    print(f"  downloaded {done}/{len(urls)}", flush=True)
            except Exception as e:
                failed.append((u, str(e)))
                print(f"  FAILED: {u}: {e}", file=sys.stderr, flush=True)
    if failed:
        raise SystemExit(f"{len(failed)} downloads failed; aborting.")

    # 2. Record SHA-256 checksums of every downloaded raw file
    checksums = {}
    for u in urls:
        p = raw_path(u)
        h = hashlib.sha256()
        with open(p, "rb") as fp:
            for chunk in iter(lambda: fp.read(256 * 1024), b""):
                h.update(chunk)
        checksums[u] = {"file": p.name, "bytes": p.stat().st_size, "sha256": h.hexdigest()}
    (ASSETS / "checksums.json").write_text(json.dumps(checksums, indent=2) + "\n", encoding="utf-8")

    # 3. Generate clean source icons
    for s in catalog["sources"]:
        make_source_icon(OUT_ICONS / f"{s['slug']}.png", s["color"], s["glyph"])

    # 4. Prepare covers, chapter pages, and Local-source folders
    manifest_titles = []
    for t in catalog["titles"]:
        slug = t["slug"]
        tdir = OUT_CAT / slug
        cov_path = tdir / "cover.jpg"
        print(f"Preparing {slug} ({t['title']}) ...", flush=True)
        prepare_cover(t, cov_path)

        ch_entries = []
        for ch in t["chapters"]:
            cdir = tdir / f"ch{ch['number']:03d}"
            pages = prepare_chapter(slug, ch, cdir)
            ch_entries.append({
                "number": ch["number"],
                "name": ch["name"],
                "stage": ch["stage"],
                "daysAgo": ch["daysAgo"],
                "pages": [str(p.relative_to(ASSETS)) for p in pages],
            })

        if t["source"] == "local":
            ldir = OUT_LOCAL / t["title"]
            if ldir.exists():
                shutil.rmtree(ldir)
            ldir.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(cov_path, ldir / "cover.jpg")
            details = {
                "title": t["title"],
                "author": t["author"],
                "artist": t["artist"],
                "description": t["description"],
                "genre": t["genres"],
                "status": str(t["status"]),
            }
            (ldir / "details.json").write_text(json.dumps(details, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
            for ch_e in ch_entries:
                cbz_name = re.sub(r"[/\\:*?\"<>|]+", "-", ch_e["name"]) + ".cbz"
                cbz_path = ldir / cbz_name
                pack_cbz([ASSETS / p for p in ch_e["pages"]], cbz_path)
                old_t = time.time() - max(120, int(ch_e.get("daysAgo", 120))) * 86400
                os.utime(cbz_path, (old_t, old_t))

        manifest_titles.append({
            "slug": slug,
            "title": t["title"],
            "author": t["author"],
            "artist": t["artist"],
            "description": t["description"],
            "genres": t["genres"],
            "format": t["format"],
            "status": t["status"],
            "source": t["source"],
            "inLibrary": t["inLibrary"],
            "category": t["category"],
            "readingMode": t.get("readingMode"),
            "notes": t.get("notes"),
            "license": t["license"],
            "cover": str(cov_path.relative_to(ASSETS)),
            "chapters": ch_entries,
        })

    manifest = {
        "sources": catalog["sources"],
        "webtoonSlug": catalog["webtoonSlug"],
        "heroSlug": catalog["heroSlug"],
        "titles": manifest_titles,
    }
    (ASSETS / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    # 5. Write flat TSV tables for ShowcaseSources.java (zero external JSON deps in extension jar)
    cat_lines = ["# source\tslug\ttitle\tcover\tauthor\tartist\tgenre\tformat\tstatus\tlicense\tdescription"]
    ch_lines = ["# slug\tnumber\tname\tstage\tdaysAgo\tpages"]
    def clean(s):
        return str(s or "").replace("\t", " ").replace("\r", "").replace("\n", "\\n")
    for t in manifest_titles:
        if t["source"] == "local":
            continue
        cat_lines.append("\t".join([
            clean(t["source"]), clean(t["slug"]), clean(t["title"]), clean(t["cover"]),
            clean(t["author"]), clean(t["artist"]), clean(", ".join(t["genres"])),
            clean(t["format"]), str(t["status"]), clean(t["license"]), clean(t["description"]),
        ]))
        for ch in t["chapters"]:
            ch_lines.append("\t".join([
                clean(t["slug"]), str(ch["number"]), clean(ch["name"]),
                clean(ch["stage"]), str(ch["daysAgo"]), "|".join(ch["pages"]),
            ]))
    (ASSETS / "catalog.tsv").write_text("\n".join(cat_lines) + "\n", encoding="utf-8")
    (ASSETS / "chapters.tsv").write_text("\n".join(ch_lines) + "\n", encoding="utf-8")
    print(f"Prepared {len(manifest_titles)} titles in {ASSETS}", flush=True)


if __name__ == "__main__":
    main()
