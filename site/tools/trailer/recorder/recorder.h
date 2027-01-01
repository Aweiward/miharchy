#pragma once
#include <QAnimationDriver>
#include <QImage>
#include <QProcess>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickItemGrabResult>
#include <QSharedPointer>
#include <QTimer>
#include <private/qsgrenderloop_p.h>

// The app's animation clock, stepped one video frame at a time: animations and QML timers
// see even 1/fps steps however long a frame takes to draw and save.
class FrameClock : public QAnimationDriver {
public:
    qint64 ms = 0;
    void advance() override { advanceAnimation(); }
    qint64 elapsed() const override { return ms; }
};

// Records an item of the real window offscreen: step the clock, draw the item at the window's scale, pipe the frame to
// ffmpeg. grabToImage, not grabWindow: the offscreen platform's own surface is cut off above scale 1.
class Recorder : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(int frame MEMBER m_frame NOTIFY stepped)
    // While true the app runs on but nothing is written: a cut inside one take.
    Q_PROPERTY(bool paused MEMBER m_paused)
public:
    // Takes over the animation clock. Call once, before the first take.
    Q_INVOKABLE void attach(QQuickItem *item, int fps) {
        m_item = item;
        m_fps = fps;
        if (QAnimationDriver *own = QSGRenderLoop::instance()->animationDriver()) own->uninstall();
        m_clock.install();
        connect(&m_tick, &QTimer::timeout, this, &Recorder::step);
        m_tick.setTimerType(Qt::PreciseTimer);
        // Never faster than real time, so a load on screen takes at least as many frames as it would for a user.
        m_tick.start(1000 / fps);
    }
    Q_INVOKABLE void start(const QString &path) {
        m_frame = 0;
        m_path = path;
    }
    Q_INVOKABLE void stop() {
        m_path.clear();
        m_ffmpeg.closeWriteChannel();
        m_ffmpeg.waitForFinished(-1);
    }
signals:
    void stepped();

private:
    void step() {
        if (m_grab) return;
        m_clock.ms = ++m_steps * 1000 / m_fps;
        m_clock.advance();
        emit stepped();
        if (m_path.isEmpty() || m_paused) return;
        m_grab = m_item->grabToImage();
        if (m_grab) connect(m_grab.data(), &QQuickItemGrabResult::ready, this, &Recorder::write);
    }
    void write() {
        const QImage img = m_grab->image().convertToFormat(QImage::Format_RGBX8888);
        m_grab.reset();
        if (m_ffmpeg.state() == QProcess::NotRunning) {
            m_ffmpeg.setProcessChannelMode(QProcess::ForwardedChannels);
            m_ffmpeg.start("ffmpeg", {"-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb0", "-s",
                QString("%1x%2").arg(img.width()).arg(img.height()), "-r", QString::number(m_fps), "-i", "-",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "12", "-g", "30",
                "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",
                "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-color_range", "tv", m_path});
            m_ffmpeg.waitForStarted();
        }
        m_ffmpeg.write(reinterpret_cast<const char *>(img.constBits()), img.sizeInBytes());
        while (m_ffmpeg.bytesToWrite() > 0) m_ffmpeg.waitForBytesWritten(-1);
        ++m_frame;
    }
    QQuickItem *m_item = nullptr;
    QSharedPointer<QQuickItemGrabResult> m_grab;
    FrameClock m_clock;
    QTimer m_tick;
    QProcess m_ffmpeg;
    QString m_path;
    qint64 m_steps = 0;
    bool m_paused = false;
    int m_fps = 60, m_frame = 0;
};
