# miharchy-core runs a lazy WebView bridge through miharchy-webview

Status: accepted (2027-01-01). Supersedes the "no WebView" decision and consequence of ADR 0009.

ADR 0009 deferred a WebView bridge because only one source in the initial spike needed it. Since then, major Keiyoushi extensions (Comix, MangaFire, AllManga) require a real browser engine to run ES modules, `Proxy`, `SubtleCrypto`, and Cloudflare Turnstile widgets through `android.webkit.WebView`. `core/host` already implements NanoYomi's `WebViews` JSON-lines protocol, and Miharchy already ships `native/webview` (`miharchy-webview`, Qt 6 WebEngine) for manual source login.

miharchy-core therefore attaches a lazy WebView bridge backed by `miharchy-webview --bridge`:

- **Lazy process supervision**: core spawns `miharchy-webview --bridge` on the first `WebView` creation, speaking `WebViews.kt`'s existing JSON-lines protocol over private stdin/stdout pipes (no TCP socket). When the binary is absent, core falls back to `WebViewUnavailableException` as before.
- **Idle reaping and concurrency cap**: `WebViewBridge` tracks live views (`create`, `destroy`, renderer `gone`, and crashes), caps concurrent views at 2 via a non-blocking per-view queue so `Looper.getMainLooper()` cannot deadlock, and closes the helper 3 minutes after live views drop to 0 so idle Chromium memory returns to 0.
- **Sandboxed Chromium**: the bridge runs Qt WebEngine with the Chromium sandbox enabled (never `--no-sandbox`) and per-view User-Agent isolation, omitting NanoYomi's stale macOS Safari default UA when an extension sets none.
- **Two-way cookie sync and incognito isolation**: non-incognito views share a persistent profile under core's data folder (`<core-data>/webview`), seeded from `HostCookieJar` on startup and synced back on cookie additions without echo loops, neutralizing Qt's identical-cookie overwrite quirk. When `NetworkHelper.unkept > 0` (incognito), views use an off-the-record `QWebEngineProfile` with no cookie sync.
- **Interactive vs background `present`**: interactive calls (reader, Browse, manual refresh) allow `WebViews.present` to show a Wayland window titled `"Miharchy: verify you're human"` so the user can complete a human check themselves (closing it emits `presentClosed`), and publish `{ presenting: true }` on the `webview` live topic so the reader shows a hint. Unattended background calls (library updates, downloads, prefetches) reject `present` immediately with `WebViewInteractionRequiredException` (`kind: "webview"`) and never open a window.
- **Setup and packaging**: Setup's optional "WebView login" step checks `qt6-webengine` and `qt6-webchannel`, builds `native/webview/` outside the plugin folder into `~/.local/share/miharchy/native/miharchy-webview`, and fingerprints `native/webview/` + Qt version so updates trigger a rebuild cleanly.

## Considered Options

- **Keep no WebView (ADR 0009)**. Rejected: Comix, MangaFire, and AllManga chapter reading fail unconditionally, and cookies from manual `W` login cannot supply their per-session JS keys or Turnstile tokens.
- **Embed a standalone JS runtime (GraalJS / QuickJS-ng / Node)**. Rejected: requires maintaining fragile DOM/module/WebCrypto shims, bloats core's distribution or dependencies, and still cannot display interactive Turnstile checks.
- **Always show a visible WebView window**. Rejected: flashes windows during headless key extraction and cannot run during unattended background library updates.

## Consequences

- Comix and MangaFire work headlessly in Browse, library updates, and reading once `miharchy-webview` is built; AllManga chapter reading can show a human verification window interactively and fails fast without popping a window in the background.
- While active, the Chromium bridge uses ~170–240 MB PSS, dropping back to 0 after 3 minutes idle.
- `native/webview` now links `Qt6::WebChannel` in addition to `Qt6::Widgets` and `Qt6::WebEngineWidgets`; `qt6-webengine` already depends on `qt6-webchannel` on Arch, and Setup checks both explicitly.
- FlareSolverr remains available for non-WebView Cloudflare-challenged HTTP requests; `W` (Open in WebView) remains available for manual site logins.
- Known limit: OkHttp call-state propagation does not reach raw `Callback.onResponse` callbacks or clients that replace `NetworkHelper.client`'s `EventListener`. For calls without carried state, the fallback refuses interactive `present` windows while any background call is in flight so background work never pops a window.
