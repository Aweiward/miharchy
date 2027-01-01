#!/usr/bin/env node
// Rewrites window/tests/fixtures/search-golden.json with what Mihon v0.21.3's
// own search code finds. Run after changing window/tests/search-gen.js:
//   node tools/search-golden/golden.js <mihon checkout at v0.21.3>
const { execFileSync } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const mihon = process.argv[2];
if (!mihon) throw new Error("usage: golden.js <mihon checkout at v0.21.3>");
const root = path.resolve(__dirname, "../..");
const gen = require(path.join(root, "window/tests/search-gen.js"));
const lib = gen.library(5000);
const body = { manga: lib.manga, texts: lib.texts };
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "search-golden-"));
const input = path.join(tmp, "in.json");
fs.writeFileSync(input, JSON.stringify({ ...body, library: gen.hash(JSON.stringify(body)), queries: gen.queries(3000, lib) }));
const out = path.join(root, "window/tests/fixtures/search-golden.json");
execFileSync(path.join(root, "core/gradlew"), ["-p", __dirname, "-q", "--console=plain", "-Pmihon=" + path.resolve(mihon), "run", "--args=" + input + " " + out], { stdio: "inherit" });
fs.rmSync(tmp, { recursive: true });
console.log("wrote " + out);
