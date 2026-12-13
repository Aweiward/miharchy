// miharchy-webview <url>: opens <url> in a window with a persistent profile. When the user closes the window it prints
// one JSON line on stdout: {"url", "userAgent", "cookies": [{name, value, domain, path, expires, secure, httpOnly}]},
// every unexpired cookie the profile holds. A domain cookie's domain starts with "."; expires is ms since the epoch, null for a
// session cookie. Everything else the process prints goes to stderr, so stdout carries only that line.
#include <QApplication>
#include <QDateTime>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QNetworkCookie>
#include <QRegularExpression>
#include <QTimer>
#include <QUrl>
#include <QWebEngineCookieStore>
#include <QWebEnginePage>
#include <QWebEngineProfile>
#include <QWebEngineView>
#include <cstdio>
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
  // Keep fd 1 for the JSON line; Chromium, Qt and anything else that writes to stdout land on stderr.
  int out = dup(STDOUT_FILENO);
  if (out < 0 || dup2(STDERR_FILENO, STDOUT_FILENO) < 0) return 1;

  QApplication app(argc, argv);
  app.setApplicationName("miharchy-webview");
  const QStringList args = app.arguments();
  const QUrl start = args.size() == 2 ? QUrl::fromUserInput(args[1]) : QUrl();
  if (!start.isValid() || (start.scheme() != "https" && start.scheme() != "http")) {
    fprintf(stderr, "usage: miharchy-webview <http(s) url>\n");
    return 2;
  }

  const QString dir = QDir::homePath() + "/.local/share/miharchy/webview";
  auto *profile = new QWebEngineProfile("miharchy", &app);
  profile->setPersistentStoragePath(dir);
  profile->setCachePath(dir + "/cache");
  // Sites see the Chromium underneath, not Qt's token.
  profile->setHttpUserAgent(profile->httpUserAgent().remove(QRegularExpression("\\s*QtWebEngine/\\S+")));

  // Keyed as a cookie jar keys them, so a changed cookie replaces the old one and a deleted one leaves.
  QMap<QString, QNetworkCookie> cookies;
  auto key = [](const QNetworkCookie &c) { return QString::fromUtf8(c.name()) + "|" + c.domain() + "|" + c.path(); };
  QWebEngineCookieStore *store = profile->cookieStore();
  QObject::connect(store, &QWebEngineCookieStore::cookieAdded, [&](const QNetworkCookie &c) { cookies.insert(key(c), c); });
  QObject::connect(store, &QWebEngineCookieStore::cookieRemoved, [&](const QNetworkCookie &c) { cookies.remove(key(c)); });
  store->loadAllCookies();

  // Qt reports Chromium's overwrite of a cookie with an identical one as a removal with no add after it. So on close the
  // store is read again, which puts such a live cookie back. Qt hands over the whole store in one call, so the first add
  // ends the wait; an empty store sends none, hence the cap. Without the reread the export only lacks live cookies.
  app.setQuitOnLastWindowClosed(false);
  QObject::connect(&app, &QGuiApplication::lastWindowClosed, [&] {
    QObject::connect(store, &QWebEngineCookieStore::cookieAdded, &app, &QCoreApplication::quit, Qt::QueuedConnection);
    QTimer::singleShot(2000, &app, &QCoreApplication::quit);
    store->loadAllCookies();
  });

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
