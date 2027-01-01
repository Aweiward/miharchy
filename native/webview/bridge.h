#pragma once
#include <QMultiHash>

#include <QApplication>
#include <QByteArray>
#include <QHash>
#include <QJsonObject>
#include <QNetworkCookie>
#include <QObject>
#include <QString>
#include <QWebChannel>
#include <QWebEnginePage>
#include <QWebEngineProfile>
#include <QWebEngineUrlRequestInterceptor>
#include <QWebEngineView>
#include <mutex>

class BridgeServer;

// Exposed to JS via QWebChannel as `ch.objects.__miharchy`.
class JsTransport : public QObject {
  Q_OBJECT
 public:
  JsTransport(BridgeServer *server, int viewId, QObject *parent = nullptr);
  Q_INVOKABLE void post(const QString &json);

 private:
  BridgeServer *server_;
  int viewId_;
};

class BridgePage : public QWebEnginePage {
  Q_OBJECT
 public:
  BridgePage(QWebEngineProfile *profile, BridgeServer *server, int viewId, QObject *parent = nullptr);

 protected:
  void javaScriptConsoleMessage(JavaScriptConsoleMessageLevel level, const QString &message, int lineNumber,
                                const QString &sourceID) override;
  void javaScriptAlert(const QUrl &securityOrigin, const QString &msg) override;
  bool javaScriptConfirm(const QUrl &securityOrigin, const QString &msg) override;
  bool javaScriptPrompt(const QUrl &securityOrigin, const QString &msg, const QString &defaultValue,
                        QString *result) override;

 private:
  BridgeServer *server_;
  int viewId_;
};

class BridgeInterceptor : public QWebEngineUrlRequestInterceptor {
  Q_OBJECT
 public:
  BridgeInterceptor(BridgeServer *server, int viewId, QObject *parent = nullptr);
  void setUserAgent(const QString &ua);
  void interceptRequest(QWebEngineUrlRequestInfo &info) override;

 private:
  BridgeServer *server_;
  int viewId_;
  std::mutex uaMu_;
  QByteArray customUa_;
};

class BridgeView : public QWebEngineView {
  Q_OBJECT
 public:
  BridgeView(BridgeServer *server, int viewId, QWidget *parent = nullptr);

 protected:
  void closeEvent(QCloseEvent *event) override;

 private:
  BridgeServer *server_;
  int viewId_;
};

class BridgeServer : public QObject {
  Q_OBJECT
 public:
  BridgeServer(int outFd, const QString &profileDir, bool allowPresent, QObject *parent = nullptr);
  ~BridgeServer() override;

  void handleLine(const QByteArray &line);
  void emitEvent(const QJsonObject &obj);
  void handleJsPost(int viewId, const QString &json);
  void handlePresentClosed(int viewId);

 private:
  struct ViewEntry {
    int id = 0;
    bool incognito = false;
    QWebEngineProfile *ownedProfile = nullptr;  // Non-null only for incognito (off-the-record) views.
    BridgeView *view = nullptr;
    BridgePage *page = nullptr;
    QWebChannel *channel = nullptr;
    JsTransport *transport = nullptr;
    BridgeInterceptor *interceptor = nullptr;
    QString htmlBaseOrigin;
    int width = 411;
    int height = 891;
    bool presented = false;
  };

  void cmdCreate(int id, const QJsonObject &msg);
  void cmdSettings(int id, const QJsonObject &msg);
  void cmdLoad(int id, const QJsonObject &msg);
  void cmdLoadHtml(int id, const QJsonObject &msg);
  void cmdEval(int id, const QJsonObject &msg);
  void cmdStop(int id);
  void cmdResize(int id, const QJsonObject &msg);
  void cmdAddScript(int id, const QJsonObject &msg);
  void cmdAddListener(int id, const QJsonObject &msg);
  void cmdAddInterface(int id, const QJsonObject &msg);
  void cmdPresent(int id);
  void cmdUnpresent(int id, const QJsonObject &msg);
  void cmdDestroy(int id);
  void cmdCookies(const QJsonObject &msg);

  void onCookieAdded(const QNetworkCookie &cookie);
  void onCookieRemoved(const QNetworkCookie &cookie);
  void installBaseScripts(ViewEntry *entry);
  void installUserAgentScript(ViewEntry *entry, const QString &ua);

  static QString originOfUrl(const QUrl &url);
  static QString cookieKey(const QNetworkCookie &c);
  static bool cookiesEqual(const QNetworkCookie &a, const QNetworkCookie &b);
  static QString jsonEncodeString(const QString &s);
  static QString variantToJson(const QVariant &v);

  int outFd_;
  bool allowPresent_;
  bool createdAnyView_ = false;
  QString defaultUa_;
  QString qwebchannelJs_;
  QWebEngineProfile *profile_ = nullptr;
  QHash<int, ViewEntry *> views_;
  QHash<QString, QNetworkCookie> knownCookies_;
  QMultiHash<QString, QNetworkCookie> pendingFromHost_;
};

int runBridgeMode(QApplication &app, int outFd, const QString &profileDir, bool allowPresent);
