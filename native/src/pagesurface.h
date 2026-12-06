#pragma once
#include <QImage>
#include <QMutex>
#include <QQmlEngine>
#include <QQuickItem>
#include <QSet>
#include <QThread>
#include <QThreadPool>
#include <QVector>
#include <atomic>
#include <functional>

class QNetworkAccessManager;
class QRhiTexture;
struct Root;

// What a decode needs to know about the screen. Copied under a lock: jobs read it after the fetch, not at the request.
struct Want { double w = 0, h = 0, dpr = 1, strip = 0; bool webtoon = false; };

// A page's bytes from core, on the IO thread: done(status, bytes, natural size from X-Image-Size).
class Fetcher : public QObject {
    Q_OBJECT
public:
    using Done = std::function<void(int, QByteArray, QSize)>;
    void setCore(const QString &url, const QByteArray &secret);
    void get(int chapter, int index, bool urgent, Done done);
private:
    QNetworkAccessManager *m_nam = nullptr;
    QString m_url;
    QByteArray m_secret;
};

// One tile of a decoded page: a band of rows that is one texture. A paged page is one tile; a webtoon strip is
// cut into slabs so no texture passes the GPU's size limit and only the slabs near the view are resident.
struct Tile {
    quint64 id = 0;          // key of the render-side node
    int y0 = 0, rows = 0;    // rows of the decoded image this tile shows
    int pad = 0;             // extra rows above and below in the texture, so filtering at a seam reads the neighbour
    int texW = 0, texH = 0;
    bool building = false;   // image being cut on a worker
    bool handed = false;     // image given to the render side (texture exists or will at the next sync)
    qint64 bytes() const { return qint64(texW) * texH * 4; }
};

// A page slot. Gui-thread state; the render side only sees tile ids and images.
struct Slot {
    enum State { Idle, Fetching, Decoding, Ready, Failed };
    State state = Idle;
    int epoch = 0;           // bumps on every start and drop: a late result with an old epoch is discarded
    QSize natural;           // the file's own size, once known
    QSize decoded;           // size of the image after the DCT scale
    double scaleKey = 0;     // the want this decode answered, to find a stale one
    QImage src;              // webtoon: the whole decoded strip, while the page is near the view
    QVector<Tile> tiles;
    qint64 bytes() const { qint64 b = src.isNull() ? 0 : src.sizeInBytes(); for (const Tile &t : tiles) if (t.handed || t.building) b += t.bytes(); return b; }
};

// Draws a chapter through the scene graph: fetch (QNAM, IO thread) -> decode (turbojpeg at display scale, worker
// threads) -> QSGTexture created at sync and committed to the GPU in beforeRendering, ahead of need. A turn only
// moves which texture the node shows.
class PageSurface : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(int page READ page NOTIFY pageChanged)
    Q_PROPERTY(int pageCount READ pageCount NOTIFY openChanged)
    Q_PROPERTY(qreal scrollY READ scrollY WRITE setScrollY NOTIFY scrollYChanged)
    Q_PROPERTY(qreal contentHeight READ contentHeight NOTIFY contentHeightChanged)
    Q_PROPERTY(qreal stripWidth READ stripWidth WRITE setStripWidth NOTIFY stripWidthChanged)
    Q_PROPERTY(int budgetMB READ budgetMB WRITE setBudgetMB)   // decoded pixels kept; paged mode prefetches to it
public:
    explicit PageSurface(QQuickItem *parent = nullptr);
    ~PageSurface() override;
    int page() const { return m_current; }
    int pageCount() const { return m_pages; }
    qreal scrollY() const { return m_scrollY; }
    qreal contentHeight() const { return m_contentH; }
    qreal stripWidth() const { return m_stripW; }
    void setScrollY(qreal y);
    void setStripWidth(qreal w);
    int budgetMB() const { return int(m_budget >> 20); }
    void setBudgetMB(int mb) { m_budget = qint64(mb) << 20; if (m_open) plan(); }

    Q_INVOKABLE void setCore(const QString &url, const QString &secret);   // warms the connection
    Q_INVOKABLE void open(int chapter, int pages, bool webtoon, int startPage = 0);
    Q_INVOKABLE void close();
    Q_INVOKABLE void next() { goTo(m_current + 1); }
    Q_INVOKABLE void prev() { goTo(m_current - 1); }
    Q_INVOKABLE void goTo(int page);
    Q_INVOKABLE void scrollBy(qreal dy) { setScrollY(m_scrollY + dy); }
    // webtoon: whether any part of the view has no uploaded page pixels (the contract's blank sample)
    Q_INVOKABLE bool blank() const;
    // bytes held: decoded strips, tiles, and how many tiles are on the GPU
    Q_INVOKABLE QVariantMap stats() const;
signals:
    void pageChanged();
    void openChanged();
    void scrollYChanged();
    void contentHeightChanged();
    void stripWidthChanged();
    void shown(int page, double tMs);       // GUI thread, at the afterAnimating whose sync carries the page
    void presented(int page, double tMs);   // the frameSwapped after that sync
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &n, const QRectF &o) override;
    void itemChange(ItemChange c, const ItemChangeData &d) override;
    void releaseResources() override;
private:
    friend struct Root;
    // gui thread
    void plan();
    void planPaged();
    void planStrip();
    void layout();
    void startSlot(int i, bool urgent);
    void dropSlot(int i);
    void dropTiles(Slot &s);
    void decoded(int i, int epoch, const QImage &img, QSize natural, bool ok);
    void tileBuilt(int i, int epoch, int tile, const QImage &img);
    void buildTiles(int i, const QVector<int> &which);
    void afterAnimating();
    Want want() const;
    void refreshWant();
    bool tileUp(const Tile &t) const;
    bool pageUp(int i) const;
    double scaleKeyFor(const Slot &s) const;
    qreal pageH(int i) const;
    // render thread
    void beforeRendering();
    void swapped();

    int m_chapter = 0, m_pages = 0, m_current = 0, m_epochSeq = 0;
    bool m_open = false, m_webtoon = false;
    qreal m_scrollY = 0, m_contentH = 0, m_stripW = 0;
    QVector<Slot> m_slots;
    QVector<qreal> m_tops;
    quint64 m_nextId = 1;
    qint64 m_budget = 32ll << 20;
    // the first page's timeline, ms from open(): fetched, decoded (worker), decoded (here), texture made at sync, uploaded, shown
    double m_t[9] = {0, 0, 0, 0, 0, 0, 0, 0, 0};
    int m_firstPage = -1;
    std::atomic<bool> m_waiting{false};               // a page is awaited: the render thread asks for a frame when it uploads
    int m_pendingShown = -1, m_presentFor = -1;     // gui: awaiting shown; shown, awaiting the sync that carries it
    int m_dispPage = -1;                            // paged: the page the node shows now
    mutable QMutex m_wantMu;
    Want m_want;

    // gui -> render, drained at sync (the GUI thread is blocked then)
    struct Create { quint64 id; QImage img; int y0, rows, pad; };
    QVector<Create> m_create;
    QVector<quint64> m_drop;
    // render -> gui
    mutable QMutex m_upMu;
    QSet<quint64> m_up;
    // render only
    struct Commit { quint64 id; QImage img; QRhiTexture *tex; };
    QVector<Commit> m_commit;
    Root *m_root = nullptr;
    int m_armedPage = -1;                           // render: the frameSwapped after this sync reports presented(page)

    // where the time goes, for the report: sums in microseconds
    std::atomic<qint64> m_fetchUs{0}, m_fetchN{0}, m_decUs{0}, m_decN{0}, m_upUs{0}, m_upN{0}, m_upMaxUs{0}, m_syncMaxUs{0};

    QThread m_io;
    Fetcher *m_fetch = nullptr;
    QThreadPool m_pool;
    QMetaObject::Connection m_cAnim, m_cBefore, m_cSwap;
};
