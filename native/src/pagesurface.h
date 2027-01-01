#pragma once
#include <QImage>
#include <QHash>
#include <QMutex>
#include <QQmlEngine>
#include <QQuickItem>
#include <QSet>
#include <QThread>
#include <QThreadPool>
#include <QVector>
#include <atomic>
#include <functional>
#include <memory>

#include "looknode.h"

class QNetworkAccessManager;
class QRhiTexture;
class QQuickWindow;
class PageSurface;
struct Root;

// Auto levels' black and white points, or none (black < 0).
struct Lv {
    int black = -1, white = -1;
    bool operator==(const Lv &o) const { return black == o.black && white == o.white; }
    bool operator!=(const Lv &o) const { return !(*this == o); }
};

// A page's Crop borders and Auto levels (scan.h) as the surface keeps it: it outlives a drop, as the page's size does.
struct Scanned {
    bool done = false;
    QRectF box;              // the paged crop, fractions of the page; null: none
    Lv levels;               // the paged levels
    QRectF strip;            // the strip's crop (left and right only), fractions; null: none
    Lv stripLevels;          // the strip's levels
    QVariantMap qml;         // Scan.analyze's shape, for ReaderView.scans
};

// What a decode needs to know about the screen. Copied under a lock: jobs read it after the fetch, not at the request.
// Paged: a page the reader lays out (setLayout) decodes for the size it is drawn at; any other page for the size it
// would show alone, as Reader.alone fits it: fit ("screen", "width", "height", "original") into box, times zoom.
struct Want {
    double dpr = 1;
    QString fit = QStringLiteral("screen");
    double boxW = 0, boxH = 0, zoom = 1;
    QHash<int, QSizeF> need;     // laid-out pages: the whole page's drawn size, physical pixels
    bool crop = false, levels = false;   // paged: Crop borders, Auto levels
    int turn = 0;                // paged: a wide page shows turned (ReaderView's rotate wide pages)
    QString wide;                // strip: what a wide page's pixels become (Reader.WIDE_OPS)
    bool reshapes(QSize natural) const { return webtoon && !wide.isEmpty() && natural.width() > natural.height(); }
    QSize shaped(QSize raw, QSize natural) const;   // a raw decode's size once reshaped
    QHash<int, Lv> lv;           // laid-out pages: the levels the reader shows them with
    double strip = 0; bool webtoon = false;   // strip: its width, logical pixels; crop and levels are the page's own scan
    QSizeF drawn(int page, QSize natural) const;   // physical pixels
    QSizeF alone(QSizeF size) const;               // size fit alone into the box, physical pixels
    // A page that was just scanned (known false) is not laid out with its crop yet: it decodes for the crop it will
    // show, and with its own levels. Else the layout says.
    QSizeF drawnFor(int page, QSize natural, const Scanned &sc, bool known) const;
    Lv levelsFor(int page, const Scanned &sc, bool known) const;
};

// A page part as the reader lays it out: where it draws, in the item's logical pixels, and which part of the page
// (fractions; all of it, or a crop or a split half).
struct Placed {
    int page = 0;
    QRectF rect, part{0, 0, 1, 1};
    Lv levels;
    int turn = 0;   // 90 or -90: the page turned sideways into rect
    bool operator==(const Placed &o) const { return page == o.page && rect == o.rect && part == o.part && levels == o.levels && turn == o.turn; }
};

// Which Qt the module was built against and which Qt runs it. The loader compares the two before it creates a
// PageSurface: the surface records QRhi calls, and QRhi has no binary compatibility promise across Qt versions.
class NativeInfo : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString builtQt READ builtQt CONSTANT)
    Q_PROPERTY(QString runtimeQt READ runtimeQt CONSTANT)
public:
    QString builtQt() const;
    QString runtimeQt() const;
};

// A page's bytes from core, on the IO thread: done(HTTP status or 0 with no reply, bytes, natural size from X-Image-Size).
class Fetcher : public QObject {
    Q_OBJECT
public:
    using Done = std::function<void(int, QByteArray, QSize)>;
    void setCore(const QString &url, const QByteArray &secret);
    void get(int chapter, int index, bool incognito, bool urgent, Done done, bool background = false);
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

// A page slot. GUI-thread state; the render side only sees tile ids and images.
struct Slot {
    enum State { Idle, Fetching, Decoding, Ready, Failed };
    State state = Idle;
    int epoch = 0;           // bumps on every start and drop: a late result with an old epoch is discarded
    // natural and jpeg survive a drop: with them the planner prices the page at its real decoded size
    QSize natural;           // the file's own size: X-Image-Size when the bytes land, then the decoder's
    bool jpeg = true;        // turbojpeg decodes it (DCT scale steps); false: the drawn-width rule
    QSize decoded;
    Scanned scan;
    Lv baked;                // the levels in the decoded pixels
    QString wide;            // strip: the Reader.WIDE_OPS operation in the decoded pixels
    QString error;           // Failed: why
    // The running fetch, decode and slab cuts: false once the slot is dropped or restarted, and the workers skip them.
    // Without it a fast reader's dropped pages queue up whole files and strips behind the pool.
    std::shared_ptr<std::atomic<bool>> live;
    QImage src;              // webtoon: the whole decoded strip, while the page is near the view
    QVector<Tile> tiles;
    // The decode before this one, drawn where the page now sits until this one's tiles in view are up.
    struct Old { QSize decoded; QString wide; QVector<Tile> tiles; } old;
    // A tall strip page, whole and small, in one tile: drawn under the page while a slab in view is not up, so a jump
    // to slabs that were dropped shows the page soft, never blank. softWas is the decode before, until soft is up.
    Old soft, softWas;
    qint64 bytes() const {
        qint64 b = src.isNull() ? 0 : src.sizeInBytes();
        for (const QVector<Tile> *ts : {&tiles, &old.tiles, &soft.tiles, &softWas.tiles}) for (const Tile &t : *ts) if (t.handed || t.building) b += t.bytes();
        return b;
    }
};

// What the item and the render thread share. Held by both, so it outlives either: the render thread can be inside
// beforeRendering while the GUI thread destroys the item.
struct RenderSide {
    QMutex mu;
    PageSurface *owner = nullptr;      // under mu; null once the item is gone
    QSet<quint64> up;                  // under mu: tiles whose upload is recorded; its root's ids leave when that root dies
    std::atomic<bool> waiting{false};  // a page is awaited: an upload asks the item for a frame
    // render thread only: textures made at sync, uploaded in that frame's beforeRendering; its root's ids leave when that root dies
    struct Commit { quint64 id; QImage img; QRhiTexture *tex; };
    QVector<Commit> commit;
    void beforeRendering(QQuickWindow *w);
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
    // Paged: Crop borders and Auto levels, as ReaderView.cropping and .leveling. Either one scans each page on its
    // decode worker (pageScanned); Auto levels is in the pixels before upload.
    Q_PROPERTY(bool cropping READ cropping WRITE setCropping NOTIFY lookChanged)
    Q_PROPERTY(bool leveling READ leveling WRITE setLeveling NOTIFY lookChanged)
    // The color look (Reader.look: sat, invert, gain, r, g, b, a, mode; empty for none) as each tile's material, and
    // its compiled shaders [vertex, fragment], the files the window holds. Wide pages: the pager's turn, the strip's op.
    Q_PROPERTY(QVariantMap look READ lookMap WRITE setLookMap NOTIFY lookChanged)
    Q_PROPERTY(QVariantList shaders READ shaders WRITE setShaders NOTIFY lookChanged)
    Q_PROPERTY(int turn READ turn WRITE setTurn NOTIFY lookChanged)
    Q_PROPERTY(QString wide READ wide WRITE setWide NOTIFY lookChanged)
    // Incognito mode: page requests say so, and core keeps none of them on disk. Set before open().
    Q_PROPERTY(bool incognito MEMBER m_incognito)
    // Counts the opens: a strip delegate places its page for the open it was made in (placeStrip), not a later one.
    Q_PROPERTY(int session READ session NOTIFY openChanged)
public:
    explicit PageSurface(QQuickItem *parent = nullptr);
    ~PageSurface() override;
    int page() const { return m_current; }
    int pageCount() const { return m_pages; }
    int session() const { return m_session; }
    qreal scrollY() const { return m_scrollY; }
    qreal contentHeight() const { return m_contentH; }
    qreal stripWidth() const { return m_stripW; }
    bool cropping() const { return m_crop; }
    bool leveling() const { return m_levels; }
    void setCropping(bool on) { if (on != m_crop) { m_crop = on; look(); } }
    void setLeveling(bool on) { if (on != m_levels) { m_levels = on; look(); } }
    QVariantMap lookMap() const { return m_lookMap; }
    void setLookMap(const QVariantMap &m);
    QVariantList shaders() const { return m_shaders; }
    void setShaders(const QVariantList &urls);
    int turn() const { return m_turn; }
    void setTurn(int t) { if (t != m_turn) { m_turn = t; look(); } }
    QString wide() const { return m_wide; }
    void setWide(const QString &w) { if (w != m_wide) { m_wide = w; look(); } }
    void setScrollY(qreal y);
    void setStripWidth(qreal w);

    Q_INVOKABLE void setCore(const QString &url, const QString &secret);   // warms the connection
    Q_INVOKABLE void open(int chapter, int pages, bool webtoon, int startPage = 0);
    Q_INVOKABLE void close();
    Q_INVOKABLE void next() { goTo(m_current + 1); }
    Q_INVOKABLE void prev() { goTo(m_current - 1); }
    Q_INVOKABLE void goTo(int page);   // paged without a layout: the page alone, fit to the item
    // Paged: the pages to draw, as Reader.spread lays them out ([{ page, x, y, width, height, part }], part null for
    // the whole page), and how a page not among them fits alone (fit, the view's width and height, zoom). Replaces
    // goTo; the first page is the current one.
    Q_INVOKABLE void setLayout(const QVariantList &items, const QString &fit, qreal boxW, qreal boxH, qreal zoom);
    Q_INVOKABLE void scrollBy(qreal dy) { setScrollY(m_scrollY + dy); }
    // Strip, inside a Flickable (the reader's strip ListView): the reader lays the pages out and scrolls, and the surface
    // draws each page where its delegate sits: y and height in the Flickable's content, height < 0 for a delegate gone.
    // The surface follows the Flickable's contentY. Outside a Flickable it lays the strip out itself (scrollY, scrollBy).
    Q_INVOKABLE void placeStrip(int session, int page, qreal y, qreal height);
    Q_INVOKABLE void retry(int page);                 // a failed page fetches again
    // The page the next chapter opens on, fetched, scanned and decoded ahead and held until open() asks for it;
    // chapter -1 lets go. preloaded() hands the reader its size and scan first, so its layout is ready for the turn.
    Q_INVOKABLE void preload(int chapter, int page);
    Q_INVOKABLE QString pageError(int page) const;    // why the page failed, or empty

    // The bench contract, asked at each QQuickWindow::afterAnimating (GUI thread, before that frame's sync).
    // Page n's part in view has uploaded textures, and this frame's sync shows them. False for a failed page.
    Q_INVOKABLE bool pageShown(int n) const;
    // Tiles in view with no uploaded pixels; a page in view with no tiles yet (loading or failed) counts one.
    Q_INVOKABLE int blankInView() const;
    // decodes and fetches since open, bytes of decoded pixels held, textures handed to the render side
    Q_INVOKABLE QVariantMap stats() const;
signals:
    void pageChanged();
    void openChanged();
    void scrollYChanged();
    void contentHeightChanged();
    void stripWidthChanged();
    void pageFailed(int page, const QString &reason);
    void pageSized(int page, int width, int height);   // the page's own size, once known
    void pageScanned(int page, const QVariantMap &scan); // Scan.analyze's answer for the page, before it shows
    void lookChanged();
    void preloaded(int chapter, int page, int width, int height, const QVariantMap &scan);
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &n, const QRectF &o) override;
    void updatePolish() override;
    void itemChange(ItemChange c, const ItemChangeData &d) override;
private slots:
    void follow();
private:
    void take(Slot &s, const QImage &img);
    void plan();
    void planPaged();
    void planStrip();
    void layout();
    void startSlot(int i, bool urgent);
    void dropSlot(int i);
    void dropTiles(Slot &s);
    void letGo(QVector<Tile> &tiles);
    void retireOld();
    void cancel(Slot &s);
    void fail(int i, const QString &reason);
    void sized(int i, int epoch, QSize natural);
    void decoded(int i, int epoch, const QImage &img, QSize natural, bool jpeg, const QString &err, const Scanned &sc, Lv baked, const QString &shaped);
    void look();
    void aheadIn(int epoch, const QImage &img, QSize natural, bool jpeg, bool webtoon, const Scanned &sc, Lv baked, const QString &shaped);
    void tileBuilt(int i, int epoch, qint64 of, int tile, const QImage &img);   // of: the decode it was cut from
    void buildTiles(int i, const QVector<int> &which);
    void buildSoft(int i);
    void softBuilt(int i, int epoch, qint64 of, const QImage &img);
    void texturesLost();
    Want want() const;
    void refreshWant();
    bool tileUp(const Tile &t) const;
    bool inView(int i) const;
    QVector<Placed> placed() const;   // paged: the layout, or the current page fit to the item
    qreal pageH(int i) const;
    qreal stripW() const { return m_handed ? width() : m_stripW; }
    QRectF partOf(int i) const;                 // strip: the part of page i drawn, fractions
    QRectF tileAt(int i, const Tile &t) const;  // strip: where tile t of page i draws, in the strip's content
    bool tilesUp(int i) const;                  // strip: every tile of page i's newest decode in view is up
    bool covered(int i) const;                  // strip: the tiles page i draws now cover all of its place in view
    const Slot::Old *softOf(int i) const;       // strip: page i's small whole picture that is up, or null
    // Strip: a tile of a decode that made "wide" of the page, in the view as the page is laid out now.
    QVector<Quad> quadsOf(int i, QSize decoded, const QString &wide, const Tile &t) const;

    int m_chapter = 0, m_pages = 0, m_current = 0, m_epochSeq = 0;
    bool m_open = false, m_webtoon = false;
    qreal m_scrollY = 0, m_contentH = 0, m_stripW = 0;
    QVector<Slot> m_slots;
    // Strip: each page's place in the content; h < 0 while the reader has no delegate for it.
    struct Spot { qreal y = 0, h = -1; };
    QVector<Spot> m_spots;
    bool m_handed = false;                          // strip in a Flickable: placeStrip lays out, contentY scrolls
    QMetaObject::Connection m_cFollow;
    int m_session = 0;
    QVector<Placed> m_layout;                       // paged, by page; empty: goTo's page fit to the item
    QString m_fit = QStringLiteral("screen");
    qreal m_boxW = 0, m_boxH = 0, m_zoom = 1;
    bool m_crop = false, m_levels = false, m_incognito = false;
    int m_turn = 0;
    QString m_wide;
    QVariantMap m_lookMap;
    QVariantList m_shaders;
    Look m_lookNow;
    // preload()'s page: another chapter's, kept across close() for the open() of that chapter
    struct Ahead { int chapter = -1, page = -1, epoch = 0; std::shared_ptr<std::atomic<bool>> live; QImage img; QSize natural; bool jpeg = true, webtoon = false; Scanned scan; Lv baked; QString wide; };
    Ahead m_ahead;
    quint64 m_nextId = 1;
    int m_fetches = 0, m_decodes = 0, m_viewDecodes = 0;   // since open; viewDecodes: of a page in view
    int m_softShown = 0;                            // pages drawn with their small picture under them, last sync
    // Since open: decodes that finished for a page no longer wanted, and decodes stopped because their page was dropped.
    int m_decodesStale = 0;
    std::shared_ptr<std::atomic<int>> m_decodesCancelled = std::make_shared<std::atomic<int>>(0);
    bool m_adopted = false;                         // open() took the preloaded page
    mutable QMutex m_wantMu;
    Want m_want;

    // gui -> render, drained at sync (the GUI thread is blocked then)
    struct Create { quint64 id; QImage img; int y0, rows, pad; };
    QVector<Create> m_create;
    QVector<quint64> m_drop;
    std::shared_ptr<RenderSide> m_render;

    QThread m_io;
    Fetcher *m_fetch = nullptr;
    QThreadPool m_pool;
    // Strip: the slab cuts of a page in view, on a thread of their own. On m_pool they queued behind two 16,000-row
    // decodes, and the first page showed 170 ms late.
    QThreadPool m_cut;
    QMetaObject::Connection m_cBefore;
};
