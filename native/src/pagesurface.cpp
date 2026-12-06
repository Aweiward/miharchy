#include "pagesurface.h"
#include <QBuffer>
#include <QImageReader>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPointer>
#include <QQuickWindow>
#include <QSGRendererInterface>
#include <QSGSimpleTextureNode>
#include <QUrl>
#include <QVariantMap>
#include <cmath>
#include <climits>
#include <rhi/qrhi.h>   // semi-public: needs Qt6::GuiPrivate, no compatibility promise (see the report)
#include <sys/mman.h>
#include <time.h>
#include <turbojpeg.h>
#include <unordered_map>

namespace {
constexpr qint64 kBudget = 64ll << 20;   // decoded pixels kept: textures, strips and slabs
constexpr int kSlab = 1024;              // webtoon: rows per texture
constexpr int kMaxFetch = 4;             // prefetch fetches and decodes in flight; the current page never waits for this

double mono() { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }

// A QImage whose pixels live in their own mapping: the pages come and go at 6 MB a piece, and a freed mapping goes
// back to the kernel at once where a freed heap block stays in the process.
struct Map { void *p; size_t n; };
QImage mapped(int w, int h, QImage::Format f) {
    const int bpl = ((w * (f == QImage::Format_RGB888 ? 3 : f == QImage::Format_Grayscale8 ? 1 : 4)) + 3) & ~3;
    const size_t n = size_t(bpl) * h;
    void *p = mmap(nullptr, n, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (p == MAP_FAILED) return QImage(w, h, f);
    return QImage(static_cast<uchar *>(p), w, h, bpl, f, [](void *m) { auto *k = static_cast<Map *>(m); munmap(k->p, k->n); delete k; }, new Map{p, n});
}

// The size the page is drawn at, in physical pixels.
void drawn(const Want &w, int nw, int nh, double *dw, double *dh) {
    if (w.webtoon) { *dw = w.strip * w.dpr; *dh = *dw * nh / nw; return; }
    double s = std::min(w.w / nw, w.h / nh) * w.dpr;
    *dw = nw * s; *dh = nh * s;
}

// JPEG at the smallest DCT scale that still covers the drawn size; null when turbojpeg cannot (CMYK, 12-bit).
QImage decodeJpeg(const QByteArray &b, const Want &w, QSize *natural) {
    tjhandle h = tj3Init(TJINIT_DECOMPRESS);
    if (!h) return {};
    QImage img;
    auto *p = reinterpret_cast<const unsigned char *>(b.constData());
    if (tj3DecompressHeader(h, p, b.size()) == 0) {
        int nw = tj3Get(h, TJPARAM_JPEGWIDTH), nh = tj3Get(h, TJPARAM_JPEGHEIGHT);
        *natural = QSize(nw, nh);
        double dw, dh; drawn(w, nw, nh, &dw, &dh);
        int n = 0; tjscalingfactor *sf = tj3GetScalingFactors(&n);
        tjscalingfactor best{1, 1}; qint64 area = qint64(nw) * nh;
        for (int i = 0; i < n; ++i) {
            if (sf[i].num > sf[i].denom) continue;   // never up
            int sw = TJSCALED(nw, sf[i]), sh = TJSCALED(nh, sf[i]);
            if (sw >= std::ceil(dw) && sh >= std::ceil(dh) && qint64(sw) * sh < area) { best = sf[i]; area = qint64(sw) * sh; }
        }
        if (tj3SetScalingFactor(h, best) == 0) {
            int sw = TJSCALED(nw, best), sh = TJSCALED(nh, best);
            // A strip is kept as 3 bytes a pixel while it waits to be cut into slabs; a page goes straight to texture format.
            img = mapped(sw, sh, w.webtoon ? QImage::Format_RGB888 : QImage::Format_RGBA8888);
            if (tj3Decompress8(h, p, b.size(), img.bits(), img.bytesPerLine(), w.webtoon ? TJPF_RGB : TJPF_RGBA) != 0) img = QImage();
        }
    }
    tj3Destroy(h);
    return img;
}

// Anything else (PNG, WebP, a JPEG turbojpeg refuses) through Qt's readers, shrunk to the drawn size.
QImage decode(const QByteArray &b, const Want &w, QSize *natural) {
    if (b.size() > 2 && uchar(b[0]) == 0xFF && uchar(b[1]) == 0xD8) {
        QImage i = decodeJpeg(b, w, natural);
        if (!i.isNull()) return i;
    }
    QBuffer buf; buf.setData(b); buf.open(QIODevice::ReadOnly);
    QImageReader r(&buf);
    QImage img = r.read();
    if (img.isNull()) return {};
    *natural = img.size();
    double dw, dh; drawn(w, img.width(), img.height(), &dw, &dh);
    if (img.width() > dw * 1.2) img = img.scaled(std::ceil(dw), std::ceil(dh), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    if (w.webtoon) { if (img.format() != QImage::Format_RGB888 && img.format() != QImage::Format_Grayscale8) img = img.convertToFormat(QImage::Format_RGB888); }
    else if (img.format() != QImage::Format_RGBA8888) img = img.convertToFormat(QImage::Format_RGBA8888);
    return img;
}

// How many physical pixels wide a page of this natural size is drawn.
double drawnWidth(const Want &w, QSize nat) { double dw, dh; drawn(w, nat.width(), nat.height(), &dw, &dh); return dw; }

QVector<int> order(int c, int n) {   // the current page, then two forward to one back
    QVector<int> o{c};
    for (int f = 1, b = 1; o.size() < 48 && (c + f < n || c - b >= 0);) {
        for (int k = 0; k < 2 && c + f < n; ++k, ++f) o.append(c + f);
        if (c - b >= 0) o.append(c - b++);
    }
    return o;
}
}   // namespace

struct Root : QSGNode {
    std::unordered_map<quint64, QSGSimpleTextureNode *> nodes;   // every tile's node, attached or not
    std::vector<QSGSimpleTextureNode *> spare;                    // evicted nodes keep their GPU texture for the next page of that size
    // The pages share one size, so an eviction's texture takes the next upload as it is: no allocation, no freed VRAM
    // sitting in the driver's buffer cache.
    QSGSimpleTextureNode *take(QQuickWindow *w, QRhi *rhi, QSize s) {
        for (size_t i = 0; i < spare.size(); ++i)
            if (spare[i]->texture()->textureSize() == s) { auto *n = spare[i]; spare.erase(spare.begin() + i); return n; }
        QRhiTexture *rt = rhi->newTexture(QRhiTexture::RGBA8, s);
        if (!rt->create()) { delete rt; return nullptr; }
        auto *n = new QSGSimpleTextureNode;
        n->setFlag(QSGNode::OwnedByParent, false);
        n->setTexture(w->createTextureFromRhiTexture(rt, QQuickWindow::TextureIsOpaque | QQuickWindow::TextureOwnsGLTexture));
        n->setOwnsTexture(true);
        n->setFiltering(QSGTexture::Linear);
        return n;
    }
    void give(QSGSimpleTextureNode *n, bool keep) {
        if (n->parent()) removeChildNode(n);
        if (!keep) { delete n; return; }
        spare.push_back(n);
        while (spare.size() > 1) { delete spare.front(); spare.erase(spare.begin()); }
    }
    ~Root() override {
        for (auto &kv : nodes) { if (kv.second->parent()) kv.second->parent()->removeChildNode(kv.second); delete kv.second; }
        for (auto *n : spare) delete n;
    }
};

// ---- Fetcher (IO thread) ----

void Fetcher::setCore(const QString &url, const QByteArray &secret) {
    m_url = url; m_secret = secret;
    if (!m_nam) m_nam = new QNetworkAccessManager(this);
    QUrl u(url);
    m_nam->connectToHost(u.host(), quint16(u.port(80)));
}

void Fetcher::get(int chapter, int index, bool urgent, Done done) {
    if (!m_nam) { done(0, {}, {}); return; }
    QNetworkRequest rq(QUrl(QStringLiteral("%1/api/page/%2/%3").arg(m_url).arg(chapter).arg(index)));
    rq.setRawHeader("Authorization", "Bearer " + m_secret);
    rq.setPriority(urgent ? QNetworkRequest::HighPriority : QNetworkRequest::NormalPriority);
    QNetworkReply *r = m_nam->get(rq);
    connect(r, &QNetworkReply::finished, this, [r, done] {
        int st = r->error() == QNetworkReply::NoError ? r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() : 0;
        QByteArray bytes = r->readAll();
        QSize nat;
        const QList<QByteArray> sz = r->rawHeader("X-Image-Size").split('x');
        if (sz.size() == 2) nat = QSize(sz[0].toInt(), sz[1].toInt());
        r->deleteLater();
        done(st, bytes, nat);
    });
}

// ---- PageSurface ----

PageSurface::PageSurface(QQuickItem *parent) : QQuickItem(parent) {
    setFlag(ItemHasContents);
    m_pool.setMaxThreadCount(3);
    m_fetch = new Fetcher;
    m_fetch->moveToThread(&m_io);
    connect(&m_io, &QThread::finished, m_fetch, &QObject::deleteLater);
    m_io.start();
}

PageSurface::~PageSurface() {
    m_io.quit(); m_io.wait();
    m_pool.waitForDone();
}

void PageSurface::setCore(const QString &url, const QString &secret) {
    QMetaObject::invokeMethod(m_fetch, [f = m_fetch, url, s = secret.toUtf8()] { f->setCore(url, s); }, Qt::QueuedConnection);
}

Want PageSurface::want() const { QMutexLocker l(&m_wantMu); return m_want; }

void PageSurface::refreshWant() {
    Want w{width(), height(), window() ? window()->effectiveDevicePixelRatio() : 1.0, m_stripW, m_webtoon};
    QMutexLocker l(&m_wantMu);
    m_want = w;
}

void PageSurface::open(int chapter, int pages, bool webtoon, int startPage) {
    close();
    m_chapter = chapter; m_pages = pages; m_webtoon = webtoon;
    m_current = qBound(0, startPage, qMax(0, pages - 1));
    m_slots.resize(pages);
    m_open = true; m_scrollY = 0; m_dispPage = -1;
    m_pendingShown = m_current;
    refreshWant(); layout();
    if (webtoon) { m_scrollY = m_tops.value(m_current); emit scrollYChanged(); }
    emit openChanged(); emit pageChanged();
    plan(); update();
}

void PageSurface::close() {
    for (int i = 0; i < m_slots.size(); ++i) dropSlot(i);
    m_slots.clear(); m_tops.clear(); m_open = false; m_pages = 0; m_contentH = 0;
    m_pendingShown = m_presentFor = -1;
    update();
}

void PageSurface::goTo(int page) {
    if (!m_open || page < 0 || page >= m_pages || page == m_current) return;
    if (m_webtoon) { setScrollY(m_tops.value(page)); return; }
    m_current = page;
    if (m_slots[page].state == Slot::Failed) m_slots[page].state = Slot::Idle;
    m_pendingShown = page;
    emit pageChanged();
    update();
    plan();
}

void PageSurface::setStripWidth(qreal w) {
    if (qFuzzyCompare(w, m_stripW)) return;
    m_stripW = w; emit stripWidthChanged();
    if (!m_open || !m_webtoon) return;
    refreshWant(); layout(); plan(); update();
}

void PageSurface::setScrollY(qreal y) {
    y = qBound<qreal>(0, y, qMax<qreal>(0, m_contentH - height()));
    if (qFuzzyCompare(y + 1, m_scrollY + 1)) return;
    m_scrollY = y; emit scrollYChanged();
    if (m_open && m_webtoon) {
        int cur = 0;
        while (cur + 1 < m_tops.size() && m_tops[cur + 1] <= y + height() / 2) ++cur;
        if (cur != m_current) { m_current = cur; emit pageChanged(); }
        plan(); update();
    }
}

void PageSurface::geometryChange(const QRectF &n, const QRectF &o) {
    QQuickItem::geometryChange(n, o);
    if (!m_open || n.size() == o.size()) return;
    refreshWant(); plan(); update();
}

void PageSurface::itemChange(ItemChange c, const ItemChangeData &d) {
    QQuickItem::itemChange(c, d);
    if (c == ItemSceneChange) {
        disconnect(m_cAnim); disconnect(m_cBefore); disconnect(m_cSwap);
        if (d.window) {
            m_cAnim = connect(d.window, &QQuickWindow::afterAnimating, this, &PageSurface::afterAnimating);
            m_cBefore = connect(d.window, &QQuickWindow::beforeRendering, this, &PageSurface::beforeRendering, Qt::DirectConnection);
            m_cSwap = connect(d.window, &QQuickWindow::frameSwapped, this, &PageSurface::swapped, Qt::DirectConnection);
        }
    } else if (c == ItemDevicePixelRatioHasChanged && m_open) {
        refreshWant(); plan(); update();
    }
}

void PageSurface::releaseResources() { m_root = nullptr; }   // the scene graph deletes Root, which deletes every node and texture

// ---- planning (GUI thread) ----

qreal PageSurface::pageH(int i) const {
    const QSize n = m_slots[i].natural;
    return n.isValid() && n.width() > 0 ? m_stripW * n.height() / n.width() : m_stripW * 1.4;
}

void PageSurface::layout() {
    if (!m_webtoon) return;
    m_tops.resize(m_pages);
    qreal y = 0;
    for (int i = 0; i < m_pages; ++i) { m_tops[i] = y; y += pageH(i); }
    if (y != m_contentH) { m_contentH = y; emit contentHeightChanged(); }
}

bool PageSurface::tileUp(const Tile &t) const {
    if (!t.handed) return false;
    QMutexLocker l(&m_upMu);
    return m_up.contains(t.id);
}

bool PageSurface::pageUp(int i) const {
    if (i < 0 || i >= m_slots.size()) return false;
    const Slot &s = m_slots[i];
    return !s.tiles.isEmpty() && tileUp(s.tiles[0]);
}

// The decode no longer answers the want (the DPR or the window changed).
static bool stale(const Slot &s, const Want &w) {
    if (s.state != Slot::Ready || !s.natural.isValid() || w.w <= 0) return false;
    double dw = drawnWidth(w, s.natural), d = s.decoded.width();
    return (d < dw * 0.99 && d < s.natural.width() * 0.99) || d > dw * 1.3;
}

void PageSurface::plan() {
    if (!m_open || !window() || width() <= 0 || height() <= 0) return;
    if (m_webtoon && m_stripW <= 0) return;
    m_webtoon ? planStrip() : planPaged();
}

void PageSurface::planPaged() {
    const Want w = want();
    QVector<char> keep(m_pages, 0);
    QVector<int> ord;
    qint64 sum = 0;
    const qint64 est = m_estBytes ? m_estBytes : qint64(w.h * w.dpr) * qint64(w.h * w.dpr * 0.72) * 4;
    for (int p : order(m_current, m_pages)) {
        qint64 cost = m_slots[p].tiles.isEmpty() ? est : m_slots[p].bytes();
        if (p != m_current && sum + cost > kBudget) break;
        sum += cost; keep[p] = 1; ord.append(p);
    }
    int inflight = 0;
    for (int i = 0; i < m_pages; ++i) {
        Slot &s = m_slots[i];
        if (!keep[i] && (s.state != Slot::Idle || !s.tiles.isEmpty())) dropSlot(i);
        else if (s.state == Slot::Fetching || s.state == Slot::Decoding) ++inflight;
    }
    const Slot::State cs = m_slots[m_current].state;
    for (int p : ord) {
        Slot &s = m_slots[p];
        const bool idle = s.state == Slot::Idle, redo = stale(s, w);
        if (!idle && !redo) continue;
        if (p != m_current) {
            if (cs == Slot::Idle || cs == Slot::Fetching) continue;   // the page asked for goes first
            if (inflight >= kMaxFetch) continue;
        }
        startSlot(p, p == m_current);
        ++inflight;
    }
}

void PageSurface::planStrip() {
    const Want w = want();
    const qreal H = height(), z0 = m_scrollY - 1.5 * H, z1 = m_scrollY + 4 * H;   // the view, a viewport and a half back, three ahead
    int inflight = 0;
    for (int i = 0; i < m_pages; ++i) if (m_slots[i].state == Slot::Fetching || m_slots[i].state == Slot::Decoding) ++inflight;
    for (int i = 0; i < m_pages; ++i) {
        Slot &s = m_slots[i];
        const qreal top = m_tops[i], bot = top + pageH(i);
        if (bot <= z0 - H || top >= z1 + H) {   // out of range with a viewport of hysteresis
            if (s.state != Slot::Idle || !s.tiles.isEmpty() || !s.src.isNull()) dropSlot(i);
            continue;
        }
        const bool need = bot > z0 && top < z1;
        if (need && (s.state == Slot::Idle || stale(s, w))) {
            const bool inView = bot > m_scrollY && top < m_scrollY + H;
            if (inView || inflight < kMaxFetch) { startSlot(i, inView); ++inflight; }
        }
        if (s.state != Slot::Ready) continue;
        const qreal f = m_stripW / s.decoded.width();
        QVector<int> which;
        for (int k = 0; k < s.tiles.size(); ++k) {
            Tile &t = s.tiles[k];
            const qreal tt = top + t.y0 * f, tb = tt + t.rows * f;
            if (tb > z0 && tt < z1) { if (!t.handed && !t.building) which.append(k); }
            else if (t.handed && (tb <= z0 - H || tt >= z1 + H)) { m_drop.append(t.id); t.handed = false; t.id = 0; }
        }
        if (!which.isEmpty()) buildTiles(i, which);
    }
}

void PageSurface::startSlot(int i, bool urgent) {
    Slot &s = m_slots[i];
    s.state = Slot::Fetching;
    const int ep = s.epoch = ++m_epochSeq;
    QPointer<PageSurface> self(this);
    const int chapter = m_chapter;
    const Want w = want();
    QThreadPool *pool = &m_pool;
    // Fetcher thread -> worker -> back here. The want is read when the bytes land, not now.
    Fetcher *f = m_fetch;
    QMetaObject::invokeMethod(f, [=] {
        const double t0 = mono();
        f->get(chapter, i, urgent, [=](int st, QByteArray bytes, QSize nat) {
            const double t1 = mono();
            pool->start([=] {
                QSize natural = nat; QImage img;
                if (st == 200) {
                    Want now = w;
                    if (self) now = self->want();
                    const double t2 = mono();
                    img = decode(bytes, now, &natural);
                    if (self) { self->m_fetchUs += qint64((t1 - t0) * 1000); ++self->m_fetchN; self->m_decUs += qint64((mono() - t2) * 1000); ++self->m_decN; }
                }
                QMetaObject::invokeMethod(self.data(), [=] { if (self) self->decoded(i, ep, img, natural, !img.isNull()); }, Qt::QueuedConnection);
            });
        });
    }, Qt::QueuedConnection);
}

void PageSurface::dropTiles(Slot &s) {
    for (Tile &t : s.tiles) if (t.handed) m_drop.append(t.id);
    s.tiles.clear();
    s.src = QImage();
}

void PageSurface::dropSlot(int i) {
    Slot &s = m_slots[i];
    dropTiles(s);
    s.state = Slot::Idle; s.epoch = ++m_epochSeq;
    update();
}

void PageSurface::decoded(int i, int epoch, const QImage &img, QSize natural, bool ok) {
    if (i >= m_slots.size()) return;
    Slot &s = m_slots[i];
    if (epoch != s.epoch) return;
    if (!ok) { s.state = Slot::Failed; qWarning("PageSurface: page %d failed", i); return; }
    dropTiles(s);   // a re-decode replaces the old tiles
    if (m_webtoon) {
        const qreal oldH = pageH(i);
        s.natural = natural; s.decoded = img.size(); s.src = img; s.state = Slot::Ready;
        const qreal delta = pageH(i) - oldH;
        layout();
        // A page above the view that changes size would push the view: carry the scroll with it.
        if (delta != 0 && i + 1 < m_tops.size() && m_tops[i + 1] - delta <= m_scrollY) { m_scrollY += delta; emit scrollYChanged(); }
        for (int y = 0; y < img.height(); y += kSlab) {
            Tile t; t.y0 = y; t.rows = qMin(kSlab, img.height() - y);
            t.pad = qMin(1, y); t.texW = img.width(); t.texH = t.rows + t.pad + (y + t.rows < img.height() ? 1 : 0);
            s.tiles.append(t);
        }
    } else {
        s.natural = natural; s.decoded = img.size(); s.state = Slot::Ready;
        Tile t; t.id = m_nextId++; t.rows = img.height(); t.texW = img.width(); t.texH = img.height(); t.handed = true;
        s.tiles.append(t);
        m_create.append({t.id, img, 0, t.rows, 0});
        m_estBytes = t.bytes();
        update();
    }
    plan();
    update();
}

void PageSurface::buildTiles(int i, const QVector<int> &which) {
    Slot &s = m_slots[i];
    for (int k : which) {
        Tile &t = s.tiles[k];
        t.building = true;
        QPointer<PageSurface> self(this);
        const QImage src = s.src;
        const int ep = s.epoch, y = t.y0 - t.pad, h = t.texH;
        m_pool.start([=] {
            QImage slab = mapped(src.width(), h, QImage::Format_RGBA8888);
            for (int r = 0; r < h; ++r) {
                const uchar *in = src.constScanLine(y + r);
                uchar *out = slab.scanLine(r);
                if (src.format() == QImage::Format_RGB888) for (int x = 0; x < src.width(); ++x, in += 3, out += 4) { out[0] = in[0]; out[1] = in[1]; out[2] = in[2]; out[3] = 255; }
                else for (int x = 0; x < src.width(); ++x, ++in, out += 4) { out[0] = out[1] = out[2] = *in; out[3] = 255; }   // Grayscale8
            }
            QMetaObject::invokeMethod(self.data(), [=] { if (self) self->tileBuilt(i, ep, k, slab); }, Qt::QueuedConnection);
        });
    }
}

void PageSurface::tileBuilt(int i, int epoch, int k, const QImage &img) {
    if (i >= m_slots.size()) return;
    Slot &s = m_slots[i];
    if (epoch != s.epoch || k >= s.tiles.size() || !s.tiles[k].building) return;
    Tile &t = s.tiles[k];
    t.building = false; t.handed = true; t.id = m_nextId++;
    m_create.append({t.id, img, t.y0, t.rows, t.pad});
    update();
}

QVariantMap PageSurface::stats() const {
    qint64 src = 0, tiles = 0; int n = 0, up = 0;
    for (const Slot &s : m_slots) {
        if (!s.src.isNull()) src += s.src.sizeInBytes();
        for (const Tile &t : s.tiles) if (t.handed) { tiles += t.bytes(); ++n; if (tileUp(t)) ++up; }
    }
    QVariantMap m{{"srcBytes", src}, {"tileBytes", tiles}, {"tiles", n}, {"tilesUp", up}, {"dpr", window() ? window()->effectiveDevicePixelRatio() : 0},
                  {"fetchMsAvg", m_fetchN ? m_fetchUs / 1000.0 / m_fetchN : 0}, {"decodeMsAvg", m_decN ? m_decUs / 1000.0 / m_decN : 0}, {"pages", qint64(m_decN)},
                  {"uploadMsAvg", m_upN ? m_upUs / 1000.0 / m_upN : 0}, {"uploadMsMax", m_upMaxUs / 1000.0}, {"syncMsMax", m_syncMaxUs / 1000.0}};
    if (m_current < m_slots.size()) m["current"] = QString("%1x%2 of %3x%4").arg(m_slots[m_current].decoded.width()).arg(m_slots[m_current].decoded.height()).arg(m_slots[m_current].natural.width()).arg(m_slots[m_current].natural.height());
    return m;
}

bool PageSurface::blank() const {
    if (!m_open) return true;
    const qreal H = height();
    for (int i = 0; i < m_pages; ++i) {
        const qreal top = m_tops[i], bot = top + pageH(i);
        if (bot <= m_scrollY || top >= m_scrollY + H) continue;
        const Slot &s = m_slots[i];
        if (s.state != Slot::Ready) return true;
        const qreal f = m_stripW / s.decoded.width();
        for (const Tile &t : s.tiles) {
            const qreal tt = top + t.y0 * f, tb = tt + t.rows * f;
            if (tb > m_scrollY && tt < m_scrollY + H && !tileUp(t)) return true;
        }
    }
    return false;
}

void PageSurface::afterAnimating() {
    if (m_pendingShown < 0) return;
    if (m_webtoon ? blank() : !(m_current == m_pendingShown && pageUp(m_current))) return;
    const double t = mono();
    const int p = m_pendingShown;
    m_pendingShown = -1; m_presentFor = p;
    emit shown(p, t);
}

// ---- render thread ----

QSGNode *PageSurface::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    const double tSync = mono();
    auto *root = static_cast<Root *>(old);
    if (!root) root = new Root;
    m_root = root;
    QRhi *rhi = static_cast<QRhi *>(window()->rendererInterface()->getResource(window(), QSGRendererInterface::RhiResource));
    QSet<quint64> dropped;
    for (quint64 id : std::as_const(m_drop)) {
        dropped.insert(id);
        auto it = root->nodes.find(id);
        if (it != root->nodes.end()) { root->give(it->second, rhi != nullptr); root->nodes.erase(it); }
        m_commit.removeIf([id](const Commit &c) { return c.id == id; });
        QMutexLocker l(&m_upMu);
        m_up.remove(id);
    }
    m_drop.clear();
    for (const Create &c : std::as_const(m_create)) {
        if (dropped.contains(c.id)) continue;   // made and evicted before this sync
        QSGSimpleTextureNode *n = rhi ? root->take(window(), rhi, c.img.size()) : nullptr;
        if (!n) {   // no QRhi (software adaptation): Qt makes and uploads the texture itself
            n = new QSGSimpleTextureNode;
            n->setFlag(QSGNode::OwnedByParent, false);
            n->setTexture(window()->createTextureFromImage(c.img, QQuickWindow::TextureIsOpaque));
            n->setOwnsTexture(true);
            n->setFiltering(QSGTexture::Linear);
        }
        n->setSourceRect(0, c.pad, c.img.width(), c.rows);   // pixels; the padding rows stay out of the picture
        root->nodes[c.id] = n;
        m_commit.append({c.id, c.img, rhi ? n->texture()->rhiTexture() : nullptr});
    }
    m_create.clear();

    QVector<QPair<quint64, QRectF>> show;
    if (!m_webtoon) {
        if (pageUp(m_current)) m_dispPage = m_current;
        else if (m_dispPage >= 0 && !pageUp(m_dispPage)) m_dispPage = -1;
        if (m_dispPage >= 0) {
            const Slot &s = m_slots[m_dispPage];
            const double k = std::min(width() / s.decoded.width(), height() / s.decoded.height());
            const double w = s.decoded.width() * k, h = s.decoded.height() * k;
            show.append({s.tiles[0].id, QRectF((width() - w) / 2, (height() - h) / 2, w, h)});
        }
    } else {
        for (int i = 0; i < m_slots.size() && i < m_tops.size(); ++i) {
            const Slot &s = m_slots[i];
            const qreal top = m_tops[i];
            if (s.state != Slot::Ready || top >= m_scrollY + height() || top + pageH(i) <= m_scrollY) continue;
            const qreal f = m_stripW / s.decoded.width();
            for (const Tile &t : s.tiles) {
                const qreal y = top + t.y0 * f - m_scrollY, h = t.rows * f;
                if (t.handed && y < height() && y + h > 0 && tileUp(t)) show.append({t.id, QRectF((width() - m_stripW) / 2, y, m_stripW, h)});
            }
        }
    }
    QSet<quint64> shownIds;
    for (const auto &s : std::as_const(show)) shownIds.insert(s.first);
    for (auto &kv : root->nodes) if (kv.second->parent() && !shownIds.contains(kv.first)) root->removeChildNode(kv.second);
    for (const auto &s : std::as_const(show)) {
        QSGSimpleTextureNode *n = root->nodes[s.first];
        if (!n->parent()) root->appendChildNode(n);
        n->setRect(s.second);
    }
    if (m_presentFor >= 0) { m_armedPage = m_presentFor; m_presentFor = -1; }
    const qint64 us = qint64((mono() - tSync) * 1000);
    if (us > m_syncMaxUs) m_syncMaxUs = us;
    return root;
}

void PageSurface::beforeRendering() {
    if (m_commit.isEmpty() || !m_root) return;
    const double t0 = mono();
    QSGRendererInterface *ri = window()->rendererInterface();
    auto *rhi = static_cast<QRhi *>(ri->getResource(window(), QSGRendererInterface::RhiResource));
    auto *sc = static_cast<QRhiSwapChain *>(ri->getResource(window(), QSGRendererInterface::RhiSwapchainResource));
    QRhiCommandBuffer *cb = sc ? sc->currentFrameCommandBuffer() : nullptr;   // CommandListResource is the native list, null on OpenGL
    if (rhi && cb) {
        QRhiResourceUpdateBatch *u = rhi->nextResourceUpdateBatch();
        for (const Commit &c : std::as_const(m_commit))
            if (c.tex) u->uploadTexture(c.tex, QRhiTextureUploadDescription({QRhiTextureUploadEntry(0, 0, QRhiTextureSubresourceUploadDescription(c.img))}));
        cb->resourceUpdate(u);
    }
    {
        QMutexLocker l(&m_upMu);
        for (const Commit &c : std::as_const(m_commit)) m_up.insert(c.id);
    }
    const qint64 us = qint64((mono() - t0) * 1000);
    m_upUs += us; m_upN += m_commit.size();
    if (us > m_upMaxUs) m_upMaxUs = us;
    m_commit.clear();
    QMetaObject::invokeMethod(this, [this] { update(); }, Qt::QueuedConnection);   // the page may now be showable
}

void PageSurface::swapped() {
    if (m_armedPage < 0) return;
    const double t = mono();
    const int p = m_armedPage;
    m_armedPage = -1;
    QMetaObject::invokeMethod(this, [=] { emit presented(p, t); }, Qt::QueuedConnection);
}
