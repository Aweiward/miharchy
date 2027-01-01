// miharchy-webview <url>: opens <url> in a window with a persistent profile. When the user closes the window it prints
// one JSON line on stdout: {"url", "userAgent", "cookies": [{name, value, domain, path, expires, secure, httpOnly}]},
// every unexpired cookie the profile holds. A domain cookie's domain starts with "."; expires is ms since the epoch, null for a
// session cookie. Everything else the process prints goes to stderr, so stdout carries only that line.
#include "bridge.h"

#include <QApplication>
#include <QDateTime>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QNetworkCookie>
#include <QRegularExpression>
#include <QUrl>
#include <QWebEngineCookieStore>
#include <QWebEnginePage>
#include <QWebEngineProfile>
#include <QWebEngineView>
#include <cstdio>
#include <cstring>
#include <unistd.h>

static QJsonObject toJson(const QNetworkCookie &c) {
  return {
      {"name", QString::fromUtf8(c.name())},
      {"value", QString::fromUtf8(c.value())},
      {"domain", c.domain()},
      {"path", c.path().isEmpty() ? QStringLiteral("/") : c.path()},
      {"expires", c.isSessionCookie() ? QJsonValue() : QJsonValue(double(c.expirationDate().toMSecsSinceEpoch()))},
      {"secure", c.isSecure()},
      {"httpOnly", c.isHttpOnly()},
  };
}

int main(int argc, char **argv) {
  // Fast capability check before QApplication/Qt GUI init: old v1.4.0 helpers exit 2 here.
  for (int i = 1; i < argc; ++i) {
    if (std::strcmp(argv[i], "--bridge") == 0) {
      for (int j = 1; j < argc; ++j) {
        if (std::strcmp(argv[j], "--check") == 0) return 0;
      }
      break;
    }
  }

  // Keep fd 1 for the JSON line; Chromium, Qt and anything else that writes to stdout land on stderr.
  int out = dup(STDOUT_FILENO);
  if (out < 0 || dup2(STDERR_FILENO, STDOUT_FILENO) < 0) return 1;

  QApplication app(argc, argv);
  app.setApplicationName("miharchy-webview");
  const QStringList args = app.arguments();
  if (args.size() >= 2 && args[1] == QStringLiteral("--bridge")) {
    QString profileDir = qEnvironmentVariable("MIHARCHY_WEBVIEW_PROFILE",
                                              QDir::homePath() + QStringLiteral("/.local/share/miharchy/webview"));
    bool allowPresent = false;
    for (int i = 2; i < args.size(); ++i) {
      if (args[i] == QStringLiteral("--profile") && i + 1 < args.size()) profileDir = args[++i];
      else if (args[i] == QStringLiteral("--allow-present")) allowPresent = true;
    }
    return runBridgeMode(app, out, profileDir, allowPresent);
  }
  const QUrl start = args.size() == 2 ? QUrl::fromUserInput(args[1]) : QUrl();
  if (!start.isValid() || (start.scheme() != "https" && start.scheme() != "http")) {
    fprintf(stderr, "usage: miharchy-webview <http(s) url> | --bridge [--profile <dir>] [--allow-present]\n");
    return 2;
  }

  const QString dir = QDir::homePath() + "/.local/share/miharchy/webview";
  auto *profile = new QWebEngineProfile("miharchy", &app);
  profile->setPersistentStoragePath(dir);
  profile->setCachePath(dir + "/cache");
  // Sites see the Chromium underneath, not Qt's token.
  profile->setHttpUserAgent(profile->httpUserAgent().remove(QRegularExpression("\\s*QtWebEngine/\\S+")));

  // Keyed as a cookie jar keys them, so a changed cookie replaces the old one and a deleted or expired one leaves.
  // Known gap: Qt reports a site's overwrite of a cookie with an identical one as a removal and no add, so that live
  // cookie is missing from the export and core drops it. loadAllCookies() does not bring it back: after the first call
  // it emits nothing. Following removals fails safe: a signed-out cookie never goes to core. ponytail: lost session
  // cookie after an identical re-set; fix when Qt reports the overwrite as an add.
  QMap<QString, QNetworkCookie> cookies;
  auto key = [](const QNetworkCookie &c) { return QString::fromUtf8(c.name()) + "|" + c.domain() + "|" + c.path(); };
  QWebEngineCookieStore *store = profile->cookieStore();
  QObject::connect(store, &QWebEngineCookieStore::cookieAdded, [&](const QNetworkCookie &c) { cookies.insert(key(c), c); });
  QObject::connect(store, &QWebEngineCookieStore::cookieRemoved, [&](const QNetworkCookie &c) { cookies.remove(key(c)); });
  store->loadAllCookies();

  auto *view = new QWebEngineView;
  view->setAttribute(Qt::WA_DeleteOnClose, false);
  view->setPage(new QWebEnginePage(profile, view));
  QObject::connect(view, &QWebEngineView::titleChanged, [view](const QString &t) { view->setWindowTitle(t + " - Miharchy WebView"); });
  view->setWindowTitle("Miharchy WebView");
  view->resize(1100, 850);
  view->load(start);
  view->show();
  app.exec();

  QJsonArray list;
  const QDateTime now = QDateTime::currentDateTimeUtc();
  for (const QNetworkCookie &c : std::as_const(cookies))
    if (c.isSessionCookie() || c.expirationDate() > now) list.append(toJson(c));
  const QJsonObject result{{"url", view->url().toString()}, {"userAgent", profile->httpUserAgent()}, {"cookies", list}};
  // The page holds the profile: it goes first, or Qt warns the profile is released while in use.
  delete view;
  const QByteArray line = QJsonDocument(result).toJson(QJsonDocument::Compact) + "\n";
  return write(out, line.constData(), line.size()) == line.size() ? 0 : 1;
}
