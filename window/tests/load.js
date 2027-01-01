// Loads a QML JS module in node: drops .pragma, turns each
// `.import "X.js" as Name` into a loaded module named Name, runs it.
// name and imports resolve as QML does: name from window/, an import from
// the importing file's folder.
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

// shared: a Map that makes the modules loaded with it one instance each, as
// QML's library imports are, so a test can change what an import sees
// (Commands.bind). Without it every load is fresh.
module.exports = function load(name, shared) {
  const file = path.join(__dirname, "..", name);
  if (shared && shared.has(file)) return shared.get(file).exports;
  const imports = {};
  const src = fs.readFileSync(file, "utf8")
    .split("\n")
    .map((line) => {
      const m = /^\s*\.import\s+"([^"]+\.js)"\s+as\s+(\w+)/.exec(line);
      if (m) imports[m[2]] = load(path.join(path.dirname(name), m[1]), shared);
      return /^\s*\.(import|pragma)\b/.test(line) ? "" : line;
    })
    .join("\n");
  const mod = { exports: {} };
  if (shared) shared.set(file, mod);
  vm.compileFunction(src, ["module", ...Object.keys(imports)], { filename: file })(mod, ...Object.values(imports));
  return mod.exports;
};
