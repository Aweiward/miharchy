#include "bridge.h"

#include <QCloseEvent>
#include <QDateTime>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMetaObject>
#include <QRegularExpression>
#include <QUrl>
#include <QWebEngineCookieStore>
#include <QWebEngineHttpRequest>
#include <QWebEngineScript>
#include <QWebEngineScriptCollection>
#include <QWebEngineSettings>
#include <cmath>
#include <cstdio>
#include <iostream>
#include <string>
#include <thread>
#include <unistd.h>

// Hard cap on JS-originated bridge payloads and emitted protocol lines (prevents OOM from hostile pages).
static constexpr qsizetype kMaxJsPostBytes = 16 * 1024 * 1024;
static constexpr qsizetype kMaxEmitLineBytes = 16 * 1024 * 1024;

JsTransport::JsTransport(BridgeServer *server, int viewId, QObject *parent)
    : QObject(parent), server_(server), viewId_(viewId) {}

void JsTransport::post(const QString &json) { server_->handleJsPost(viewId_, json); }

BridgePage::BridgePage(QWebEngineProfile *profile, BridgeServer *server, int viewId, QObject *parent)
    : QWebEnginePage(profile, parent), server_(server), viewId_(viewId) {}

void BridgePage::javaScriptConsoleMessage(JavaScriptConsoleMessageLevel level, const QString &message, int lineNumber,
                                          const QString &sourceID) {
  QString lvl = QStringLiteral("LOG");
  if (level == WarningMessageLevel) lvl = QStringLiteral("WARNING");
  else if (level == ErrorMessageLevel) lvl = QStringLiteral("ERROR");
  server_->emitEvent({
      {"wvEvent", "console"},
      {"view", viewId_},
      {"level", lvl},
      {"message", message},
      {"source", sourceID},
      {"line", lineNumber},
  });
}

void BridgePage::javaScriptAlert(const QUrl &, const QString &) {
  // Never pop a modal Qt dialog from a hidden bridge page.
}

bool BridgePage::javaScriptConfirm(const QUrl &, const QString &) { return false; }

bool BridgePage::javaScriptPrompt(const QUrl &, const QString &, const QString &, QString *) { return false; }

BridgeInterceptor::BridgeInterceptor(BridgeServer *server, int viewId, QObject *parent)
    : QWebEngineUrlRequestInterceptor(parent), server_(server), viewId_(viewId) {}

void BridgeInterceptor::setUserAgent(const QString &ua) {
  std::lock_guard<std::mutex> g(uaMu_);
  customUa_ = ua.toUtf8();
}

void BridgeInterceptor::interceptRequest(QWebEngineUrlRequestInfo &info) {
  QByteArray ua;
  {
    std::lock_guard<std::mutex> g(uaMu_);
    ua = customUa_;
  }
  if (!ua.isEmpty()) {
    info.setHttpHeader("User-Agent", ua);
  }
  const QString url = info.requestUrl().toString();
  const QString method = QString::fromUtf8(info.requestMethod());
  const bool isMain = info.resourceType() == QWebEngineUrlRequestInfo::ResourceTypeMainFrame;
  QJsonObject headers;
  const auto hdrs = info.httpHeaders();
  for (auto it = hdrs.constBegin(); it != hdrs.constEnd(); ++it) {
    headers.insert(QString::fromUtf8(it.key()), QString::fromUtf8(it.value()));
  }
  if (!ua.isEmpty()) {
    headers.insert(QStringLiteral("User-Agent"), QString::fromUtf8(ua));
  }
  QMetaObject::invokeMethod(
      server_,
      [server = server_, id = viewId_, url, method, isMain, headers]() {
        server->emitEvent({
            {"wvEvent", "request"},
            {"view", id},
            {"url", url},
            {"method", method},
            {"main", isMain},
            {"headers", headers},
        });
      },
      Qt::QueuedConnection);
}

BridgeView::BridgeView(BridgeServer *server, int viewId, QWidget *parent)
    : QWebEngineView(parent), server_(server), viewId_(viewId) {
  setAttribute(Qt::WA_DeleteOnClose, false);
}

void BridgeView::closeEvent(QCloseEvent *event) {
  QWebEngineView::closeEvent(event);
  server_->handlePresentClosed(viewId_);
}

BridgeServer::BridgeServer(int outFd, const QString &profileDir, bool allowPresent, QObject *parent)
    : QObject(parent), outFd_(outFd), allowPresent_(allowPresent) {
  QFile qwc(QStringLiteral(":/qtwebchannel/qwebchannel.js"));
  if (qwc.open(QIODevice::ReadOnly)) {
    qwebchannelJs_ = QString::fromUtf8(qwc.readAll());
  } else {
    fprintf(stderr, "miharchy-webview: failed to load :/qtwebchannel/qwebchannel.js\n");
  }

  profile_ = new QWebEngineProfile(QStringLiteral("miharchy-bridge"), this);
  if (!profileDir.isEmpty()) {
    profile_->setPersistentStoragePath(profileDir);
    profile_->setCachePath(profileDir + QStringLiteral("/cache"));
  }
  // HostCookieJar is the single source of truth and seeds each bridge start; never persist cookies
  // across respawns on disk (prevents signed-out cookies from reappearing).
  profile_->setPersistentCookiesPolicy(QWebEngineProfile::NoPersistentCookies);
  // Sites see the Chromium underneath, not Qt's token. Never mutated per view; views override UA independently.
  defaultUa_ = profile_->httpUserAgent().remove(QRegularExpression(QStringLiteral("\\s*QtWebEngine/\\S+")));
  profile_->setHttpUserAgent(defaultUa_);

  QWebEngineCookieStore *store = profile_->cookieStore();
  connect(store, &QWebEngineCookieStore::cookieAdded, this, &BridgeServer::onCookieAdded);
  connect(store, &QWebEngineCookieStore::cookieRemoved, this, &BridgeServer::onCookieRemoved);

  fprintf(stderr, "miharchy-webview: bridge ready (pid=%d, ua=%s, profile=%s, present=%d)\n", int(getpid()),
          defaultUa_.toUtf8().constData(), profileDir.toUtf8().constData(), allowPresent_ ? 1 : 0);
}

BridgeServer::~BridgeServer() {
  const auto ids = views_.keys();
  for (int id : ids) cmdDestroy(id);
  // Pages hold the profile: destroy every page before the shared profile leaves.
  delete profile_;
  profile_ = nullptr;
}

void BridgeServer::emitEvent(const QJsonObject &obj) {
  QByteArray line = QJsonDocument(obj).toJson(QJsonDocument::Compact) + "\n";
  if (line.size() > kMaxEmitLineBytes) {
    fprintf(stderr, "miharchy-webview: dropped oversized event (%lld bytes)\n", static_cast<long long>(line.size()));
    if (obj.value(QStringLiteral("wvEvent")).toString() == QStringLiteral("eval") &&
        obj.contains(QStringLiteral("cb"))) {
      line = QJsonDocument(QJsonObject{
                               {"wvEvent", "eval"},
                               {"view", obj.value(QStringLiteral("view"))},
                               {"cb", obj.value(QStringLiteral("cb"))},
                               {"value", "null"},
                           })
                 .toJson(QJsonDocument::Compact) +
             "\n";
    } else {
      return;
    }
  }
  const char *p = line.constData();
  ssize_t left = line.size();
  while (left > 0) {
    ssize_t n = write(outFd_, p, left);
    if (n <= 0) break;
    p += n;
    left -= n;
  }
}

QString BridgeServer::originOfUrl(const QUrl &url) {
  if (url.scheme() != QStringLiteral("http") && url.scheme() != QStringLiteral("https")) return {};
  QString origin = url.scheme() + QStringLiteral("://") + url.host();
  if (url.port() != -1) origin += QStringLiteral(":") + QString::number(url.port());
  return origin;
}

QString BridgeServer::cookieKey(const QNetworkCookie &c) {
  QString d = c.domain().toLower();
  if (d.startsWith(QLatin1Char('.'))) d.remove(0, 1);
  const QString p = c.path().isEmpty() ? QStringLiteral("/") : c.path();
  return QString::fromUtf8(c.name()) + QLatin1Char('|') + d + QLatin1Char('|') + p;
}

bool BridgeServer::cookiesEqual(const QNetworkCookie &a, const QNetworkCookie &b) {
  if (a.name() != b.name() || a.value() != b.value()) return false;
  QString da = a.domain().toLower();
  QString db = b.domain().toLower();
  if (da.startsWith(QLatin1Char('.'))) da.remove(0, 1);
  if (db.startsWith(QLatin1Char('.'))) db.remove(0, 1);
  if (da != db) return false;
  const QString pa = a.path().isEmpty() ? QStringLiteral("/") : a.path();
  const QString pb = b.path().isEmpty() ? QStringLiteral("/") : b.path();
  if (pa != pb) return false;
  if (a.isSecure() != b.isSecure() || a.isHttpOnly() != b.isHttpOnly()) return false;
  if (a.isSessionCookie() != b.isSessionCookie()) return false;
  if (!a.isSessionCookie()) {
    const qint64 diff = a.expirationDate().toMSecsSinceEpoch() - b.expirationDate().toMSecsSinceEpoch();
    if (std::llabs(diff) > 2000) return false;
  }
  return true;
}

void BridgeServer::onCookieAdded(const QNetworkCookie &cookie) {
  const QString key = cookieKey(cookie);
  for (auto it = pendingFromHost_.find(key); it != pendingFromHost_.end() && it.key() == key; ++it) {
    if (!cookiesEqual(it.value(), cookie)) continue;
    pendingFromHost_.erase(it);
    knownCookies_.insert(key, cookie);
    return;
  }
  auto knownIt = knownCookies_.find(key);
  if (knownIt != knownCookies_.end() && cookiesEqual(knownIt.value(), cookie)) {
    return;
  }
  knownCookies_.insert(key, cookie);
  // Ignore pre-existing profile cookies emitted by loadAllCookies() before any view runs, so old
  // profile cookies cannot resurrect cookies cleared in HostCookieJar while the bridge was stopped.
  if (!createdAnyView_) return;

  const QDateTime now = QDateTime::currentDateTimeUtc();
  if (!cookie.isSessionCookie() && cookie.expirationDate() <= now) return;

  emitEvent({
      {"wvEvent", "cookie"},
      {"action", "add"},
      {"name", QString::fromUtf8(cookie.name())},
      {"value", QString::fromUtf8(cookie.value())},
      {"domain", cookie.domain()},
      {"path", cookie.path().isEmpty() ? QStringLiteral("/") : cookie.path()},
      {"expires", cookie.isSessionCookie() ? QJsonValue() : QJsonValue(double(cookie.expirationDate().toMSecsSinceEpoch()))},
      {"secure", cookie.isSecure()},
      {"httpOnly", cookie.isHttpOnly()},
  });
}

void BridgeServer::onCookieRemoved(const QNetworkCookie &cookie) {
  const QString key = cookieKey(cookie);
  // Always clear local tracking so a subsequent Host re-send is never skipped as "identical",
  // while still not deleting from HostCookieJar (Qt emits cookieRemoved with no add on identical overwrites).
  knownCookies_.remove(key);
}

QString BridgeServer::jsonEncodeString(const QString &s) {
  const QByteArray arr = QJsonDocument(QJsonArray{s}).toJson(QJsonDocument::Compact);
  // Strip surrounding '[' and ']'.
  return QString::fromUtf8(arr.mid(1, arr.size() - 2));
}

QString BridgeServer::variantToJson(const QVariant &v) {
  if (!v.isValid() || v.isNull()) return QStringLiteral("null");
  const QJsonValue jv = QJsonValue::fromVariant(v);
  if (jv.isUndefined() || jv.isNull()) return QStringLiteral("null");
  const QByteArray arr = QJsonDocument(QJsonArray{jv}).toJson(QJsonDocument::Compact);
  return QString::fromUtf8(arr.mid(1, arr.size() - 2));
}

void BridgeServer::installBaseScripts(ViewEntry *entry) {
  if (!qwebchannelJs_.isEmpty()) {
    QWebEngineScript s;
    s.setName(QStringLiteral("__miharchy_qwebchannel"));
    s.setInjectionPoint(QWebEngineScript::DocumentCreation);
    s.setWorldId(QWebEngineScript::MainWorld);
    s.setRunsOnSubFrames(false);
    s.setSourceCode(QStringLiteral("if (typeof QWebChannel === 'undefined') {\n") + qwebchannelJs_ +
                    QStringLiteral("\n}"));
    entry->page->scripts().insert(s);
  }
  QWebEngineScript init;
  init.setName(QStringLiteral("__miharchy_init"));
  init.setInjectionPoint(QWebEngineScript::DocumentCreation);
  init.setWorldId(QWebEngineScript::MainWorld);
  init.setRunsOnSubFrames(false);
  init.setSourceCode(QStringLiteral(R"JS(
(function() {
  if (window.__miharchySend) return;
  const queue = [];
  let target = null;
  window.__miharchySend = function(msg) {
    const s = typeof msg === 'string' ? msg : JSON.stringify(msg);
    if (target) target.post(s);
    else queue.push(s);
  };
  function connect() {
    if (typeof QWebChannel !== 'undefined' && window.qt && window.qt.webChannelTransport) {
      new QWebChannel(window.qt.webChannelTransport, function(ch) {
        target = ch.objects.__miharchy;
        while (queue.length) target.post(queue.shift());
      });
    }
  }
  connect();
})();
)JS"));
  entry->page->scripts().insert(init);
}

void BridgeServer::installUserAgentScript(ViewEntry *entry, const QString &ua) {
  const QString scriptName = QStringLiteral("__miharchy_ua");
  const auto existing = entry->page->scripts().find(scriptName);
  for (const QWebEngineScript &s : existing) entry->page->scripts().remove(s);
  if (ua.isEmpty()) return;

  const QString js = QStringLiteral(
                         "(function(u){try{Object.defineProperty(Navigator.prototype,'userAgent',{get:function(){return "
                         "u;},configurable:true});}catch(e){}})(") +
                     jsonEncodeString(ua) + QStringLiteral(");\n");
  QWebEngineScript s;
  s.setName(scriptName);
  s.setInjectionPoint(QWebEngineScript::DocumentCreation);
  s.setWorldId(QWebEngineScript::MainWorld);
  s.setRunsOnSubFrames(true);
  s.setSourceCode(js);
  entry->page->scripts().insert(s);
}

void BridgeServer::handleJsPost(int viewId, const QString &json) {
  ViewEntry *entry = views_.value(viewId, nullptr);
  if (!entry) return;
  const QByteArray raw = json.toUtf8();
  if (raw.size() > kMaxJsPostBytes) {
    fprintf(stderr, "miharchy-webview: dropped oversized js post on view=%d (%lld bytes)\n", viewId,
            static_cast<long long>(raw.size()));
    return;
  }
  const QJsonDocument doc = QJsonDocument::fromJson(raw);
  if (!doc.isObject()) return;
  const QJsonObject obj = doc.object();
  const QString ev = obj.value(QStringLiteral("wvEvent")).toString();

  // Only allow JS-originated message and call events; reconstruct from whitelisted fields so pages
  // cannot forge cookie, eval, gone, presentClosed, or spoof origin/main.
  if (ev == QStringLiteral("message")) {
    const QString name = obj.value(QStringLiteral("name")).toString();
    const QString data = obj.value(QStringLiteral("data")).toString();
    if (name.isEmpty()) return;
    const QUrl pageUrl = entry->page->url();
    QString origin = originOfUrl(pageUrl.scheme() == QStringLiteral("blob") ? QUrl(pageUrl.path()) : pageUrl);
    if (origin.isEmpty() && pageUrl.scheme() == QStringLiteral("data")) {
      origin = entry->htmlBaseOrigin;
    }
    emitEvent({
        {"wvEvent", "message"},
        {"view", viewId},
        {"name", name},
        {"data", data},
        {"origin", origin},
        {"main", true},
    });
  } else if (ev == QStringLiteral("call")) {
    const QString name = obj.value(QStringLiteral("name")).toString();
    const QString method = obj.value(QStringLiteral("method")).toString();
    if (name.isEmpty() || method.isEmpty()) return;
    const QJsonArray args = obj.value(QStringLiteral("args")).toArray();
    emitEvent({
        {"wvEvent", "call"},
        {"view", viewId},
        {"name", name},
        {"method", method},
        {"args", args},
    });
  } else {
    fprintf(stderr, "miharchy-webview: rejected forged js event '%s' on view=%d\n", ev.toUtf8().constData(), viewId);
  }
}

void BridgeServer::handlePresentClosed(int viewId) {
  ViewEntry *entry = views_.value(viewId, nullptr);
  if (!entry || !entry->presented) return;
  entry->presented = false;
  emitEvent({{"wvEvent", "presentClosed"}, {"view", viewId}});
}

void BridgeServer::handleLine(const QByteArray &line) {
  if (line.trimmed().isEmpty()) return;
  QJsonParseError err;
  const QJsonDocument doc = QJsonDocument::fromJson(line, &err);
  if (err.error != QJsonParseError::NoError || !doc.isObject()) {
    fprintf(stderr, "miharchy-webview: bad json: %s\n", err.errorString().toUtf8().constData());
    return;
  }
  const QJsonObject msg = doc.object();
  const QString op = msg.value(QStringLiteral("wv")).toString();
  const int id = msg.value(QStringLiteral("view")).toInt(-1);

  if (op == QStringLiteral("create")) cmdCreate(id, msg);
  else if (op == QStringLiteral("settings")) cmdSettings(id, msg);
  else if (op == QStringLiteral("load")) cmdLoad(id, msg);
  else if (op == QStringLiteral("loadHtml")) cmdLoadHtml(id, msg);
  else if (op == QStringLiteral("eval")) cmdEval(id, msg);
  else if (op == QStringLiteral("stop")) cmdStop(id);
  else if (op == QStringLiteral("resize")) cmdResize(id, msg);
  else if (op == QStringLiteral("addScript")) cmdAddScript(id, msg);
  else if (op == QStringLiteral("addListener")) cmdAddListener(id, msg);
  else if (op == QStringLiteral("addInterface")) cmdAddInterface(id, msg);
  else if (op == QStringLiteral("present")) cmdPresent(id);
  else if (op == QStringLiteral("unpresent")) cmdUnpresent(id, msg);
  else if (op == QStringLiteral("destroy")) cmdDestroy(id);
  else if (op == QStringLiteral("cookies")) cmdCookies(msg);
  else fprintf(stderr, "miharchy-webview: unhandled op '%s' (view=%d)\n", op.toUtf8().constData(), id);
}

void BridgeServer::cmdCreate(int id, const QJsonObject &msg) {
  if (views_.contains(id)) cmdDestroy(id);
  createdAnyView_ = true;
  auto *entry = new ViewEntry;
  entry->id = id;
  entry->incognito = msg.value(QStringLiteral("incognito")).toBool(false);
  entry->width = qMax(100, msg.value(QStringLiteral("width")).toInt(411));
  entry->height = qMax(100, msg.value(QStringLiteral("height")).toInt(891));

  QWebEngineProfile *viewProfile = profile_;
  if (entry->incognito) {
    // Default QWebEngineProfile() is off-the-record: memory-only, no disk storage, no cookie sync.
    entry->ownedProfile = new QWebEngineProfile(this);
    entry->ownedProfile->setHttpUserAgent(defaultUa_);
    viewProfile = entry->ownedProfile;
  }

  entry->view = new BridgeView(this, id);
  entry->page = new BridgePage(viewProfile, this, id, entry->view);
  entry->view->setPage(entry->page);
  entry->view->resize(entry->width, entry->height);
  entry->page->setLifecycleState(QWebEnginePage::LifecycleState::Active);

  entry->page->settings()->setAttribute(QWebEngineSettings::JavascriptEnabled, true);
  entry->page->settings()->setAttribute(QWebEngineSettings::LocalStorageEnabled, true);

  entry->channel = new QWebChannel(entry->page);
  entry->transport = new JsTransport(this, id, entry->channel);
  entry->channel->registerObject(QStringLiteral("__miharchy"), entry->transport);
  entry->page->setWebChannel(entry->channel, QWebEngineScript::MainWorld);

  entry->interceptor = new BridgeInterceptor(this, id, entry->page);
  entry->page->setUrlRequestInterceptor(entry->interceptor);

  installBaseScripts(entry);

  connect(entry->page, &QWebEnginePage::loadStarted, this, [this, id]() {
    auto *e = views_.value(id, nullptr);
    if (!e) return;
    emitEvent({{"wvEvent", "pageStarted"}, {"view", id}, {"url", e->page->url().toString()}});
  });
  connect(entry->page, &QWebEnginePage::loadFinished, this, [this, id](bool) {
    auto *e = views_.value(id, nullptr);
    if (!e) return;
    const QString url = !e->htmlBaseOrigin.isEmpty() && e->page->url().scheme() == QStringLiteral("data")
                            ? e->htmlBaseOrigin + QStringLiteral("/")
                            : e->page->url().toString();
    emitEvent({{"wvEvent", "pageFinished"}, {"view", id}, {"url", url}});
  });
  connect(entry->page, &QWebEnginePage::renderProcessTerminated, this,
          [this, id](QWebEnginePage::RenderProcessTerminationStatus status, int) {
            const bool crashed = status != QWebEnginePage::NormalTerminationStatus;
            emitEvent({{"wvEvent", "gone"}, {"view", id}, {"crashed", crashed}});
          });

  views_.insert(id, entry);
  fprintf(stderr, "miharchy-webview: create view=%d (%dx%d, incognito=%d)\n", id, entry->width, entry->height,
          entry->incognito ? 1 : 0);
}

void BridgeServer::cmdSettings(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  if (msg.contains(QStringLiteral("images"))) {
    entry->page->settings()->setAttribute(QWebEngineSettings::AutoLoadImages,
                                          msg.value(QStringLiteral("images")).toBool(true));
  }
  const QString ua = msg.value(QStringLiteral("userAgent")).toString();
  entry->interceptor->setUserAgent(ua);
  installUserAgentScript(entry, ua);
  if (entry->ownedProfile) {
    entry->ownedProfile->setHttpUserAgent(ua.isEmpty() ? defaultUa_ : ua);
  }
}

void BridgeServer::cmdLoad(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  entry->htmlBaseOrigin.clear();
  const QUrl url(msg.value(QStringLiteral("url")).toString());
  QWebEngineHttpRequest req(url);
  const QJsonObject headers = msg.value(QStringLiteral("headers")).toObject();
  for (auto it = headers.constBegin(); it != headers.constEnd(); ++it) {
    req.setHeader(it.key().toUtf8(), it.value().toString().toUtf8());
  }
  entry->page->load(req);
}

void BridgeServer::cmdLoadHtml(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  const QUrl baseUrl(msg.value(QStringLiteral("baseUrl")).toString());
  if (baseUrl.scheme() == QStringLiteral("http") || baseUrl.scheme() == QStringLiteral("https")) {
    QString origin = baseUrl.scheme() + QStringLiteral("://") + baseUrl.host();
    if (baseUrl.port() != -1) origin += QStringLiteral(":") + QString::number(baseUrl.port());
    entry->htmlBaseOrigin = origin;
  } else {
    entry->htmlBaseOrigin.clear();
  }
  const QString html = msg.value(QStringLiteral("html")).toString();
  entry->page->setHtml(html, baseUrl);
}

void BridgeServer::cmdEval(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  const QString script = msg.value(QStringLiteral("script")).toString();
  const bool hasCb = msg.contains(QStringLiteral("cb")) && !msg.value(QStringLiteral("cb")).isNull();
  const QJsonValue cbVal = msg.value(QStringLiteral("cb"));
  if (!hasCb) {
    entry->page->runJavaScript(script);
    return;
  }
  entry->page->runJavaScript(script, [this, id, cbVal](const QVariant &res) {
    emitEvent({
        {"wvEvent", "eval"},
        {"view", id},
        {"cb", cbVal},
        {"value", variantToJson(res)},
    });
  });
}

void BridgeServer::cmdStop(int id) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  entry->page->triggerAction(QWebEnginePage::Stop);
}

void BridgeServer::cmdResize(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry || entry->presented) return;
  entry->width = qMax(100, msg.value(QStringLiteral("width")).toInt(entry->width));
  entry->height = qMax(100, msg.value(QStringLiteral("height")).toInt(entry->height));
  entry->view->resize(entry->width, entry->height);
}

void BridgeServer::cmdAddScript(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  const QString source = msg.value(QStringLiteral("script")).toString();
  const QJsonArray rules = msg.value(QStringLiteral("rules")).toArray();
  const QString rulesJson = QString::fromUtf8(QJsonDocument(rules).toJson(QJsonDocument::Compact));
  const QString wrapped = QStringLiteral(R"JS(
if ((function(rules, o) {
  if (!rules || !rules.length) return true;
  return rules.some(function(r) {
    if (r === '*') return true;
    r = r.replace(/\/+$/, '');
    if (r.indexOf('*.') === -1) return r === o;
    const parts = r.split('://');
    const host = (parts[1] || '').replace(/^\*\./, '');
    const op = o.split('://');
    return op.length === 2 && op[0] === parts[0] && (op[1] === host || op[1].endsWith('.' + host));
  });
})()JS") + rulesJson + QStringLiteral(R"JS(, window.location.origin)) {
  (0, eval)()JS") + jsonEncodeString(source) +
                          QStringLiteral(");\n}\n");

  QWebEngineScript s;
  s.setName(QStringLiteral("__miharchy_user_%1").arg(entry->page->scripts().count()));
  s.setInjectionPoint(QWebEngineScript::DocumentCreation);
  s.setWorldId(QWebEngineScript::MainWorld);
  s.setRunsOnSubFrames(true);
  s.setSourceCode(wrapped);
  entry->page->scripts().insert(s);
}

void BridgeServer::cmdAddListener(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  const QString name = msg.value(QStringLiteral("name")).toString();
  if (name.isEmpty()) return;
  const QString js = QStringLiteral(R"JS(
(function(n) {
  if (window[n] && window[n].__miharchyListener) return;
  window[n] = {
    __miharchyListener: true,
    onmessage: null,
    postMessage: function(data) {
      let text;
      if (data instanceof ArrayBuffer) {
        text = new TextDecoder().decode(new Uint8Array(data));
      } else if (ArrayBuffer.isView(data)) {
        text = new TextDecoder().decode(data);
      } else {
        text = String(data);
      }
      window.__miharchySend(JSON.stringify({
        wvEvent: 'message',
        name: n,
        data: text,
        origin: window.location.origin,
        main: window === window.top
      }));
    }
  };
})()JS") + jsonEncodeString(name) +
                     QStringLiteral(");\n");

  QWebEngineScript s;
  s.setName(QStringLiteral("__miharchy_listener_") + name);
  s.setInjectionPoint(QWebEngineScript::DocumentCreation);
  s.setWorldId(QWebEngineScript::MainWorld);
  s.setRunsOnSubFrames(false);
  s.setSourceCode(js);
  entry->page->scripts().insert(s);
  entry->page->runJavaScript(js);
}

void BridgeServer::cmdAddInterface(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  const QString name = msg.value(QStringLiteral("name")).toString();
  if (name.isEmpty()) return;
  const QString js = QStringLiteral(R"JS(
(function(n) {
  window[n] = new Proxy({}, {
    get: function(_, method) {
      if (typeof method !== 'string') return undefined;
      return function() {
        window.__miharchySend(JSON.stringify({
          wvEvent: 'call',
          name: n,
          method: method,
          args: Array.prototype.slice.call(arguments)
        }));
      };
    }
  });
})()JS") + jsonEncodeString(name) +
                     QStringLiteral(");\n");

  QWebEngineScript s;
  s.setName(QStringLiteral("__miharchy_iface_") + name);
  s.setInjectionPoint(QWebEngineScript::DocumentCreation);
  s.setWorldId(QWebEngineScript::MainWorld);
  s.setRunsOnSubFrames(false);
  s.setSourceCode(js);
  entry->page->scripts().insert(s);
  entry->page->runJavaScript(js);
}

void BridgeServer::cmdPresent(int id) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  fprintf(stderr, "miharchy-webview: present requested view=%d (allowPresent=%d, already=%d)\n", id,
          allowPresent_ ? 1 : 0, entry->presented ? 1 : 0);
  if (!allowPresent_) {
    // Cannot show a window (e.g. headless/offscreen): cancel immediately rather than hanging.
    emitEvent({{"wvEvent", "presentClosed"}, {"view", id}});
    return;
  }
  if (!entry->presented) {
    entry->presented = true;
    entry->view->setWindowTitle(QStringLiteral("Miharchy: verify you're human"));
    entry->view->resize(1100, 850);
    entry->view->show();
  }
  entry->view->raise();
  entry->view->activateWindow();
}

void BridgeServer::cmdUnpresent(int id, const QJsonObject &msg) {
  ViewEntry *entry = views_.value(id, nullptr);
  if (!entry) return;
  if (msg.value(QStringLiteral("hide")).toBool(false)) {
    fprintf(stderr, "miharchy-webview: unpresent view=%d\n", id);
    entry->presented = false;
    if (entry->view->isVisible()) entry->view->hide();
    return;
  }
  // Keep a presented view visible and undisturbed until destroy or user close: Turnstile fires
  // after-interactive-callback ('hide' -> Dialog.dismiss -> unpresent) right after the checkbox click,
  // before verification finishes; hiding QWebEngineView flips document.visibilityState to hidden mid-check.
  fprintf(stderr, "miharchy-webview: keeping presented view=%d visible on unpresent\n", id);
}

void BridgeServer::cmdDestroy(int id) {
  ViewEntry *entry = views_.take(id);
  if (!entry) return;
  fprintf(stderr, "miharchy-webview: destroy view=%d\n", id);
  entry->page->setUrlRequestInterceptor(nullptr);
  // Delete the view (and its page) before any owned off-the-record profile.
  delete entry->view;
  delete entry->ownedProfile;
  delete entry;
}

void BridgeServer::cmdCookies(const QJsonObject &msg) {
  const QUrl url(msg.value(QStringLiteral("url")).toString());
  const QJsonArray list = msg.value(QStringLiteral("cookies")).toArray();
  QWebEngineCookieStore *store = profile_->cookieStore();
  const QDateTime now = QDateTime::currentDateTimeUtc();
  for (const QJsonValue &v : list) {
    const auto parsed = QNetworkCookie::parseCookies(v.toString().toUtf8());
    for (const QNetworkCookie &raw : parsed) {
      QNetworkCookie norm = raw;
      if (norm.domain().isEmpty()) norm.setDomain(url.host());
      if (norm.path().isEmpty()) norm.setPath(QStringLiteral("/"));
      const QString key = cookieKey(norm);
      if (!raw.isSessionCookie() && raw.expirationDate() <= now) {
        knownCookies_.remove(key);
        store->deleteCookie(raw, url);
        continue;
      }
      // Skip setting an identical cookie: Qt reports identical overwrites as a removal with no add.
      auto knownIt = knownCookies_.find(key);
      if (knownIt != knownCookies_.end() && cookiesEqual(knownIt.value(), norm)) continue;
      pendingFromHost_.insert(key, norm);
      knownCookies_.insert(key, norm);
      store->setCookie(raw, url);
    }
  }
}

int runBridgeMode(QApplication &app, int outFd, const QString &profileDir, bool allowPresent) {
  app.setQuitOnLastWindowClosed(false);
  BridgeServer server(outFd, profileDir, allowPresent);

  std::thread reader([&server]() {
    std::string line;
    while (std::getline(std::cin, line)) {
      QByteArray bytes(line.data(), int(line.size()));
      QMetaObject::invokeMethod(
          &server, [&server, bytes]() { server.handleLine(bytes); }, Qt::QueuedConnection);
    }
    QMetaObject::invokeMethod(qApp, &QCoreApplication::quit, Qt::QueuedConnection);
  });

  const int rc = app.exec();
  // Reader thread may still be blocked on stdin if quit came from elsewhere; detach on shutdown.
  if (reader.joinable()) reader.detach();
  return rc;
}
