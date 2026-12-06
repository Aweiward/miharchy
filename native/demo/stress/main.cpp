// stress <stress.qml> <module dir>: runs stress.qml in a QQuickView. SG_NONPERSISTENT=1 drops the scene graph and its
// textures whenever the window hides. The QML reads its settings from the `env` context property.
#include <QGuiApplication>
#include <QProcessEnvironment>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickView>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    QQuickView view;
    const bool persistent = qgetenv("SG_NONPERSISTENT") != "1";
    view.setPersistentSceneGraph(persistent);
    view.setPersistentGraphics(persistent);
    QVariantMap env;
    const QProcessEnvironment pe = QProcessEnvironment::systemEnvironment();
    for (const QString &k : pe.keys()) if (k.startsWith("SG_")) env[k] = pe.value(k);
    view.rootContext()->setContextProperty("env", env);
    view.engine()->addImportPath(QString::fromLocal8Bit(argv[2]));
    QObject::connect(view.engine(), &QQmlEngine::quit, &app, &QCoreApplication::quit, Qt::QueuedConnection);
    view.setResizeMode(QQuickView::SizeRootObjectToView);
    view.resize(1280, 800);
    view.setSource(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
    view.show();
    return app.exec();
}
