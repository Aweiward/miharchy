#!/usr/bin/env python3
"""fixture-net.py <from fixture dir> <new fixture dir> <core lib dir>: a copy of a fixture plus "Bench net", a manga
with two 40-page chapters that are not downloaded and come from the mock source, whose signed extension it installs.
bench.sh starts mocksite.py for a fixture that has a file named net. ids.json gains "net"."""
import glob, hashlib, json, os, shutil, sqlite3, subprocess, sys, tempfile, time, zipfile

src, dst, lib = map(os.path.abspath, sys.argv[1:4])
here = os.path.dirname(os.path.abspath(__file__))
assert not os.path.exists(dst), dst + " exists"
os.makedirs(dst)
subprocess.run(["cp", "-RP", "--preserve=mode,timestamps", "--reflink=always", src + "/data", src + "/ids.json", dst], check=True)
PKG = "miharchy.bench.net"
work = tempfile.mkdtemp()
run = lambda *a: subprocess.run(a, check=True, capture_output=True, cwd=work)
run("javac", "-proc:none", "-cp", lib + "/*", "-d", work + "/cls", here + "/BenchSource.java")
jar = f"{PKG}-1.jar"
with zipfile.ZipFile(f"{work}/{jar}", "w") as z:
    z.writestr("AndroidManifest.xml", f'<manifest package="{PKG}"><meta-data android:name="tachiyomi.extension.class" android:value="miharchy.bench.BenchSource"/></manifest>')
    for f in glob.glob(work + "/cls/**/*.class", recursive=True):
        z.write(f, os.path.relpath(f, work + "/cls"))
run("keytool", "-genkeypair", "-keystore", "k.p12", "-storetype", "PKCS12", "-storepass", "secret", "-alias", "k", "-keyalg", "RSA", "-keysize", "2048", "-dname", "CN=bench", "-validity", "3650")
run("jarsigner", "-keystore", "k.p12", "-storepass", "secret", jar, "k")
cert = subprocess.run(["keytool", "-exportcert", "-keystore", "k.p12", "-storepass", "secret", "-alias", "k"], check=True, capture_output=True, cwd=work).stdout
key = hashlib.sha256(cert).hexdigest()
ext = dst + "/data/extensions/"
shutil.move(f"{work}/{jar}", ext + jar)
index = "https://bench.invalid/index.json"   # never reached: the jar is in place already
json.dump({"pkgName": PKG, "name": "Bench Net", "lang": "en", "versionName": "1", "versionCode": 1, "contentWarning": "SAFE",
           "iconUrl": "", "indexUrl": index, "signingKey": key, "jar": jar}, open(ext + PKG + ".json", "w"))
db = sqlite3.connect(dst + "/data/core.db")
now = int(time.time() * 1000)
with db:
    db.execute("INSERT INTO extension_store VALUES (?, 'Bench', '', ?, '', NULL, 0, NULL)", (index, key))
    mid = db.execute("""INSERT INTO manga (source_id, remote_url, remote_title, remote_status, remote_cover, user_favorite_at, state_chapter_last_update, state_initialized)
                        VALUES (4242, '/net', 'Bench net', 1, '', ?, ?, 1) RETURNING id""", (now, now)).fetchone()[0]
    ids = [db.execute("""INSERT INTO chapter (manga_id, remote_url, remote_name, remote_chapter_number, remote_date_upload, remote_order, state_date_fetch, page_count)
                         VALUES (?, ?, ?, ?, ?, ?, ?, 40) RETURNING id""", (mid, "/" + u, "Ch. " + u, n, now, 2 - n, now)).fetchone()[0] for n, u in ((1, "a"), (2, "b"))]
    db.execute("INSERT INTO metas (scope, owner, key, value) VALUES ('manga', ?, 'miharchy.readingMode', 'paged-ltr')", (mid,))
out = json.load(open(dst + "/ids.json"))
out["net"] = {"manga": mid, "chapters": ids, "chapter": ids[0], "pages": 40}
json.dump(out, open(dst + "/ids.json", "w"))
open(dst + "/net", "w").close()
shutil.rmtree(work)
print(json.dumps(out["net"]))
