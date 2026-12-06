#pragma once
#include <QObject>
#include <QQmlEngine>
#include <time.h>

// The bench's clock: CLOCK_MONOTONIC in ms with microsecond digits, the same clock for every reader path.
class Clock : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    Q_INVOKABLE double now() const { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
};
