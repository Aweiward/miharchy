const { test } = require("node:test");
const assert = require("node:assert/strict");
const load = require("./load");

// core.test.js covers a request's POST, its secret and an image.
const config = { url: "http://127.0.0.1:4591", secret: "c0ffee" };

// QML's XMLHttpRequest, answering on a later tick.
function install(answer) {
  const requests = [];
  globalThis.XMLHttpRequest = class {
    static DONE = 4;
    constructor() { this.readyState = 0; this.headers = {}; }
    open(method, url) { this.method = method; this.url = url; }
    setRequestHeader(k, v) { this.headers[k] = v; }
    getResponseHeader() { return null; }
    send(body) {
      requests.push({ method: this.method, url: this.url, headers: this.headers, body });
      setImmediate(() => {
        if (this.readyState === 4) return;
        const a = answer();
        this.finish(a.status, a.body);
      });
    }
    abort() { this.finish(0, ""); }
    finish(status, body) {
      this.readyState = 4;
      this.status = status;
      this.responseText = body;
      this.response = body;
      this.onreadystatechange();
    }
  };
  return requests;
}

test("a server that does not answer reads as down", async () => {
  install(() => ({ status: 0, body: "" }));
  const S = load("Session.js");
  assert.equal((await new Promise((resolve) => S.send(config, { route: "library.list" }, resolve))).state, "down");
});

test("abort answers at once as no answer, and the late reply is dropped", async () => {
  install(() => ({ status: 200, body: "{}" }));
  const S = load("Session.js");
  const got = [];
  const handle = S.send(config, { route: "library.list" }, (r) => got.push(r.state));
  handle.abort();
  assert.deepEqual(got, ["down"]);
  await new Promise((r) => setTimeout(r, 20));
  assert.deepEqual(got, ["down"]);
});

test("a payload that is not a core route never leaves", async () => {
  const requests = install(() => ({ status: 200, body: "{}" }));
  const S = load("Session.js");
  const reply = await new Promise((resolve) => S.send(config, { query: "{ mangas { totalCount } }" }, resolve));
  assert.equal(reply.state, "error");
  assert.equal(requests.length, 0);
});

// QML's XMLHttpRequest, answering only when the test says so.
function held() {
  const open = [];
  globalThis.XMLHttpRequest = class {
    static DONE = 4;
    constructor() { this.readyState = 0; }
    open(method, url) { this.url = url; }
    setRequestHeader() {}
    getResponseHeader() { return null; }
    send() { open.push(this); }
    abort() { this.finish(0); }
    finish(status = 200) {
      if (this.readyState === 4) return;
      this.readyState = 4;
      this.status = status;
      this.response = status ? new ArrayBuffer(1) : null;
      this.responseText = "{}";
      this.onreadystatechange();
    }
  };
  return { open, waiting: () => open.filter((x) => x.readyState !== 4).map((x) => x.url.replace(config.url, "")) };
}

test("covers hold at most four of core's six connections, so a call or a page never waits behind the grid", () => {
  const xhr = held();
  const S = load("Session.js");
  const got = [];
  for (let i = 0; i < 10; i++) S.image(config, `${config.url}/api/cover/${i}/512`, (r) => got.push([i, r.status]));
  S.image(config, `${config.url}/api/page/7/0`, () => {});
  S.send(config, { route: "library.list" }, () => {});
  assert.deepEqual(xhr.waiting(), ["/api/cover/0/512", "/api/cover/1/512", "/api/cover/2/512", "/api/cover/3/512", "/api/page/7/0", "/api/library.list"]);
  xhr.open[1].finish();
  assert.deepEqual(got, [[1, 200]]);
  assert.deepEqual(xhr.waiting().filter((u) => u.startsWith("/api/cover/")), ["/api/cover/0/512", "/api/cover/2/512", "/api/cover/3/512", "/api/cover/4/512"]);
});

test("a cover aborted while it waits for a connection answers at once and never leaves", () => {
  const xhr = held();
  const S = load("Session.js");
  for (let i = 0; i < 4; i++) S.image(config, `${config.url}/api/cover/${i}/512`, () => {});
  const got = [];
  S.image(config, `${config.url}/api/cover/9/512`, (r) => got.push(r.status)).abort();
  assert.deepEqual(got, [0]);
  xhr.open[0].finish();
  assert.ok(!xhr.open.some((x) => x.url.endsWith("/api/cover/9/512")));
});

test("a background image preload sends X-Miharchy-Background: 1 while keeping the plain URL", async () => {
  const requests = install(() => ({ status: 200, body: new ArrayBuffer(4) }));
  const S = load("Session.js");
  await new Promise((resolve) => S.image(config, `${config.url}/api/page/7/0`, resolve, true));
  await new Promise((resolve) => S.image(config, `${config.url}/api/page/7/1`, resolve, false));
  assert.equal(requests[0].headers["X-Miharchy-Background"], "1");
  assert.equal(requests[1].headers["X-Miharchy-Background"], undefined);
});
