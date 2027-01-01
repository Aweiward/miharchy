#include "pagesurface.h"
#include "scan.h"
#include <QBuffer>
#include <QElapsedTimer>
#include <algorithm>
#include <QImageReader>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPointer>
#include <QQuickWindow>
#include <QSGRendererInterface>
#include <QTransform>
#include <QUrl>
#include <QVariantMap>
#include <cmath>
#include <csetjmp>
#include <cstring>
#include <png.h>
#include <rhi/qrhi.h>   // semi-public: needs Qt6::GuiPrivate, no compatibility promise (NativeInfo lets the loader check)
#include <sys/mman.h>
#include <turbojpeg.h>
#include <unordered_map>

namespace {
constexpr int kSlab = 1024;              // webtoon: rows per texture
constexpr int kSoft = 1 << 18;           // webtoon: pixels of a tall page's small whole picture (1 MiB)
constexpr int kMaxFetch = 4;             // prefetch fetches and decodes in flight; the current page never waits for this
// Decoded pixels kept in paged mode: the current page, then three next to one previous until it is full. 48 MB gave no
// better sweep tail than 32 (p99 0.23-0.53 vs 0.22-0.45 ms) for 17 MB more VRAM.
constexpr qint64 kBudget = 32ll << 20;

// A QImage whose pixels live in their own mapping: the pages come and go at 6 MB a piece, and a freed mapping goes
// back to the kernel at once where a freed heap block stays in the process.
struct Map { void *p; size_t n; };
void unmap(void *m) { auto *k = static_cast<Map *>(m); munmap(k->p, k->n); delete k; }
QImage mapped(int w, int h, QImage::Format f) {
    const int bpl = ((w * (f == QImage::Format_RGB888 ? 3 : f == QImage::Format_Grayscale8 ? 1 : 4)) + 3) & ~3;
    const size_t n = size_t(bpl) * h;
    void *p = mmap(nullptr, n, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (p == MAP_FAILED) return QImage(w, h, f);
    return QImage(static_cast<uchar *>(p), w, h, bpl, f, unmap, new Map{p, n});
}

// A PNG straight into its own mapping: Qt's reader decodes to its own format, then converts, and a 16000 px strip
// pays for both. Opaque: 3 bytes a pixel (strips) or 4 (pages). With alpha or tRNS: 4, premultiplied, as the scene
// graph blends. Plain C inside: it longjmps on a bad file.
struct PngJob { const uchar *p; size_t n, pos; bool filler; int w, h, bpl; bool alpha; uchar *buf; size_t len; const std::atomic<bool> *live; };
void pngRead(png_structp png, png_bytep out, png_size_t len) {
    auto *j = static_cast<PngJob *>(png_get_io_ptr(png));
    if (j->pos + len > j->n) png_error(png, "short file");
    if (j->live && !*j->live) png_error(png, "page dropped");
    memcpy(out, j->p + j->pos, len); j->pos += len;
}
void pngWarn(png_structp, png_const_charp) {}   // a stray profile warning is not worth a line on stderr
bool pngRun(PngJob *j) {
    png_structp png = png_create_read_struct(PNG_LIBPNG_VER_STRING, nullptr, nullptr, pngWarn);
    png_infop info = png ? png_create_info_struct(png) : nullptr;
    png_bytep *volatile rows = nullptr;   // volatile: read after a longjmp
    if (!info) { png_destroy_read_struct(&png, nullptr, nullptr); return false; }
    if (setjmp(png_jmpbuf(png))) { png_destroy_read_struct(&png, &info, nullptr); free(rows); if (j->buf) munmap(j->buf, j->len); j->buf = nullptr; return false; }
    png_set_read_fn(png, j, pngRead);
    png_read_info(png, info);
    png_uint_32 w, h; int depth, color;
    png_get_IHDR(png, info, &w, &h, &depth, &color, nullptr, nullptr, nullptr);
    j->alpha = (color & PNG_COLOR_MASK_ALPHA) || png_get_valid(png, info, PNG_INFO_tRNS);
    if (depth == 16) png_set_strip_16(png);
    if (color == PNG_COLOR_TYPE_PALETTE) png_set_palette_to_rgb(png);
    if (color == PNG_COLOR_TYPE_GRAY && depth < 8) png_set_expand_gray_1_2_4_to_8(png);
    if (png_get_valid(png, info, PNG_INFO_tRNS)) png_set_tRNS_to_alpha(png);
    if (color == PNG_COLOR_TYPE_GRAY || color == PNG_COLOR_TYPE_GRAY_ALPHA) png_set_gray_to_rgb(png);
    if (!j->alpha && j->filler) png_set_filler(png, 0xFF, PNG_FILLER_AFTER);
    png_set_interlace_handling(png);
    png_read_update_info(png, info);
    const size_t row = png_get_rowbytes(png, info);
    j->w = int(w); j->h = int(h); j->bpl = int((row + 3) & ~size_t(3)); j->len = size_t(j->bpl) * h;
    j->buf = static_cast<uchar *>(mmap(nullptr, j->len, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0));
    if (j->buf == MAP_FAILED) { j->buf = nullptr; png_error(png, "no memory"); }
    rows = static_cast<png_bytep *>(malloc(sizeof(png_bytep) * h));
    for (png_uint_32 y = 0; y < h; ++y) rows[y] = j->buf + size_t(y) * j->bpl;
    png_read_image(png, rows);
    png_read_end(png, nullptr);
    free(rows);
    png_destroy_read_struct(&png, &info, nullptr);
    if (j->alpha)
        for (int y = 0; y < j->h; ++y)
            for (uchar *p = j->buf + size_t(y) * j->bpl, *e = p + size_t(j->w) * 4; p < e; p += 4)
                if (p[3] != 255) { p[0] = p[0] * p[3] / 255; p[1] = p[1] * p[3] / 255; p[2] = p[2] * p[3] / 255; }
    return true;
}
// Null when the bytes are not a PNG; *bad when they are a PNG and libpng cannot read them.
QImage decodePng(const QByteArray &b, bool filler, bool *bad, const std::atomic<bool> *live) {
    PngJob j{reinterpret_cast<const uchar *>(b.constData()), size_t(b.size()), 0, filler, 0, 0, 0, false, nullptr, 0, live};
    if (b.size() < 8 || png_sig_cmp(j.p, 0, 8) != 0) return {};
    if (!pngRun(&j)) { *bad = true; return {}; }
    const QImage::Format f = j.alpha ? QImage::Format_RGBA8888_Premultiplied : filler ? QImage::Format_RGBA8888 : QImage::Format_RGB888;
    return QImage(j.buf, j.w, j.h, j.bpl, f, unmap, new Map{j.buf, j.len});
}

// The DCT scale for a JPEG: the smallest that still covers the drawn size, never up.
tjscalingfactor dctScale(QSizeF d, QSize nat) {
    int n = 0; tjscalingfactor *sf = tj3GetScalingFactors(&n);
    tjscalingfactor best{1, 1}; qint64 area = qint64(nat.width()) * nat.height();
    for (int i = 0; i < n; ++i) {
        if (sf[i].num > sf[i].denom) continue;
        int sw = TJSCALED(nat.width(), sf[i]), sh = TJSCALED(nat.height(), sf[i]);
        if (sw >= std::ceil(d.width()) && sh >= std::ceil(d.height()) && qint64(sw) * sh < area) { best = sf[i]; area = qint64(sw) * sh; }
    }
    return best;
}

// The size a page decodes to for the want. One rule for the decoder, the planner's price and the stale test: when the
// price is not what the decode costs, pages at the budget's edge decode, evict and fetch again without end.
QSize fitTo(QSizeF d, QSize nat, bool jpeg) {
    if (jpeg) { const tjscalingfactor s = dctScale(d, nat); return QSize(TJSCALED(nat.width(), s), TJSCALED(nat.height(), s)); }
    return nat.width() > d.width() * 1.2 ? QSize(int(std::ceil(d.width())), int(std::ceil(d.height()))) : nat;
}
bool hasBox(const Want &w) { return w.webtoon ? w.strip > 0 : w.boxW > 0 && w.boxH > 0; }
QSize fitFor(const Want &w, int page, QSize nat, bool jpeg, const Scanned &sc) {
    return nat.isEmpty() || !hasBox(w) ? nat : fitTo(w.drawnFor(page, nat, sc, true), nat, jpeg);
}

QVariant boxV(const std::optional<scan::Box> &b) {
    if (!b) return QVariant::fromValue(nullptr);
    return QVariantMap{{QStringLiteral("x"), b->x}, {QStringLiteral("y"), b->y}, {QStringLiteral("width"), b->width}, {QStringLiteral("height"), b->height}};
}
QVariant lvV(const std::optional<scan::Levels> &l) {
    if (!l) return QVariant::fromValue(nullptr);
    return QVariantMap{{QStringLiteral("black"), l->black}, {QStringLiteral("white"), l->white}};
}

// The scan's picture of the page: its long side 256 px, as ReaderView's scanner Canvas loads it. RGBA8888.
QSize scanSize(QSize nat) {
    const double r = std::min(256.0 / nat.width(), 256.0 / nat.height());
    return QSize(qRound(nat.width() * r), qRound(nat.height() * r));
}

Scanned scanOf(QImage small, QElapsedTimer t) {
    if (small.format() != QImage::Format_RGBA8888) small = small.convertToFormat(QImage::Format_RGBA8888);
    const scan::Result r = scan::analyze(small.constBits(), small.width(), small.height(), small.bytesPerLine());
    Scanned sc;
    sc.done = true;
    if (r.page.box) sc.box = QRectF(r.page.box->x, r.page.box->y, r.page.box->width, r.page.box->height);
    if (r.page.levels) sc.levels = Lv{r.page.levels->black, r.page.levels->white};
    if (r.strip.box) sc.strip = QRectF(r.strip.box->x, r.strip.box->y, r.strip.box->width, r.strip.box->height);
    if (r.strip.levels) sc.stripLevels = Lv{r.strip.levels->black, r.strip.levels->white};
    QVariant halves = QVariant::fromValue(nullptr), halvesLv = QVariant::fromValue(nullptr);
    if (r.halves[0]) {
        halves = QVariantList{boxV(r.halves[0]->box), boxV(r.halves[1]->box)};
        halvesLv = QVariantList{lvV(r.halves[0]->levels), lvV(r.halves[1]->levels)};
    }
    sc.qml = {{QStringLiteral("width"), r.width}, {QStringLiteral("height"), r.height}, {QStringLiteral("page"), boxV(r.page.box)},
              {QStringLiteral("strip"), boxV(r.strip.box)}, {QStringLiteral("halves"), halves},
              {QStringLiteral("levels"), QVariantMap{{QStringLiteral("page"), lvV(r.page.levels)}, {QStringLiteral("strip"), lvV(r.strip.levels)}, {QStringLiteral("halves"), halvesLv}}},
              {QStringLiteral("ms"), t.nsecsElapsed() / 1e6}};
    return sc;
}

// Auto levels in the pixels: Scan.effect's stretch, black to 0 and white to 255 on each colour channel, as
// look.frag draws it on the QML path. RGBA (pages), RGB (strips) or gray.
void bake(QImage &img, Lv l) {
    uchar lut[256];
    for (int c = 0; c < 256; ++c) lut[c] = uchar(qBound(0L, std::lround((c - l.black) * 255.0 / (l.white - l.black)), 255L));
    const int px = img.depth() / 8, ch = qMin(px, 3);
    for (int y = 0; y < img.height(); ++y)
        for (uchar *p = img.scanLine(y), *e = p + size_t(img.width()) * px; p < e; p += px)
            for (int c = 0; c < ch; ++c) p[c] = lut[p[c]];
}

// A JPEG at its DCT scale. *refused: turbojpeg cannot read this kind (CMYK, 12-bit); Qt's reader may.
// A damaged file (bad data, or cut short) is null and not refused. Other warnings are taken, as Qt's reader takes them.
// With *sc to fill, the page is first read at the scale nearest the scan's picture, and the crop it finds sets the
// decode size: one full decode, at the size the page shows.
QImage decodeJpeg(const QByteArray &b, const Want &w, int page, Scanned *sc, bool scanNow, QSize *natural, bool *refused, const std::atomic<bool> *live) {
    tjhandle h = tj3Init(TJINIT_DECOMPRESS);
    if (!h) { *refused = true; return {}; }
    QImage img;
    auto *p = reinterpret_cast<const unsigned char *>(b.constData());
    if (tj3DecompressHeader(h, p, b.size()) != 0) { tj3Destroy(h); return {}; }
    const int cs = tj3Get(h, TJPARAM_COLORSPACE);
    if (cs == TJCS_CMYK || cs == TJCS_YCCK || tj3Get(h, TJPARAM_PRECISION) != 8) { *refused = true; tj3Destroy(h); return {}; }
    *natural = QSize(tj3Get(h, TJPARAM_JPEGWIDTH), tj3Get(h, TJPARAM_JPEGHEIGHT));
    const bool known = sc->done;
    if (scanNow) {
        QElapsedTimer t; t.start();
        const QSize target = scanSize(*natural);
        const tjscalingfactor ss = dctScale(QSizeF(target), *natural);
        QImage small(TJSCALED(natural->width(), ss), TJSCALED(natural->height(), ss), QImage::Format_RGBA8888);
        if (tj3SetScalingFactor(h, ss) != 0 || tj3Decompress8(h, p, b.size(), small.bits(), small.bytesPerLine(), TJPF_RGBA) != 0) { tj3Destroy(h); return {}; }
        if (small.size() != target) small = small.scaled(target, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        *sc = scanOf(small, t);
    }
    if (live && !*live) { tj3Destroy(h); return {}; }   // dropped during the scan: skip the full decode
    const tjscalingfactor s = hasBox(w) ? dctScale(w.drawnFor(page, *natural, *sc, known), *natural) : tjscalingfactor{1, 1};
    if (tj3SetScalingFactor(h, s) == 0) {
        // A strip is kept as 3 bytes a pixel while it waits to be cut into slabs; a page goes straight to texture format.
        img = mapped(TJSCALED(natural->width(), s), TJSCALED(natural->height(), s), w.webtoon ? QImage::Format_RGB888 : QImage::Format_RGBA8888);
        if (tj3Decompress8(h, p, b.size(), img.bits(), img.bytesPerLine(), w.webtoon ? TJPF_RGB : TJPF_RGBA) != 0
            && (tj3GetErrorCode(h) == TJERR_FATAL || strstr(tj3GetErrorStr(h), "Premature end")))
            img = QImage();
    }
    tj3Destroy(h);
    return img;
}

// The page's pixels at fitFor's size: JPEG through turbojpeg, PNG through libpng, the rest (WebP, a JPEG turbojpeg
// refuses) through Qt's readers. *jpeg: turbojpeg decoded it. Null with *err on a bad file. Paged with Crop borders
// or Auto levels on: *sc is the page's scan (made here if not done yet) and *baked the levels in the pixels.
// live: the slot's flag; once false the decode stops at its next check and returns null.
// A wide page in the strip as its pixels: turned a quarter, or cut in halves and stacked (Mihon's rotate and
// splitAndMerge, the right half on top unless inverted).
QImage reshape(const QImage &img, const QString &op) {
    if (op.startsWith(QLatin1String("rotate"))) return img.transformed(QTransform().rotate(op == QLatin1String("rotate") ? 90 : -90));
    const int half = img.width() / 2, px = img.depth() / 8;
    QImage out = mapped(half, img.height() * 2, img.format());
    const int left = op == QLatin1String("splitLeft") ? 0 : img.height(), right = img.height() - left;
    for (int y = 0; y < img.height(); ++y) {
        memcpy(out.scanLine(left + y), img.constScanLine(y), size_t(half) * px);
        memcpy(out.scanLine(right + y), img.constScanLine(y) + size_t(half) * px, size_t(half) * px);
    }
    return out;
}

QImage decode(const QByteArray &b, const Want &w, int page, Scanned *sc, QSize *natural, bool *jpeg, Lv *baked, QString *shaped, QString *err, const std::atomic<bool> *live) {
    *jpeg = false;
    bool bad = false;
    QImage img;
    const bool known = sc->done, scanNow = (w.crop || w.levels) && !known;
    const auto finish = [&](QImage im) {
        if (live && !*live) return QImage();
        *baked = w.levelsFor(page, *sc, known);
        if (baked->black >= 0) bake(im, *baked);
        if (!w.reshapes(*natural)) return im;
        *shaped = w.wide;   // never in the image: a page file carries its own text keys
        return reshape(im, w.wide);
    };
    if (b.size() > 2 && uchar(b[0]) == 0xFF && uchar(b[1]) == 0xD8) {
        bool refused = false;
        img = decodeJpeg(b, w, page, sc, scanNow, natural, &refused, live);
        if (!img.isNull()) { *jpeg = true; return finish(img); }
        bad = !refused;
    } else {
        img = decodePng(b, !w.webtoon, &bad, live);
    }
    if (img.isNull() && !bad) {
        QBuffer buf; buf.setData(b); buf.open(QIODevice::ReadOnly);
        QImageReader r(&buf);
        img = r.read();
    }
    if (img.isNull() || (live && !*live)) { *err = QStringLiteral("damaged or unreadable image"); return {}; }
    *natural = img.size();
    if (scanNow) { QElapsedTimer t; t.start(); *sc = scanOf(img.scaled(scanSize(img.size()), Qt::IgnoreAspectRatio, Qt::SmoothTransformation), t); }
    const QSize fit = hasBox(w) ? fitTo(w.drawnFor(page, img.size(), *sc, known), img.size(), false) : img.size();
    if (live && !*live) return {};
    if (fit != img.size()) img = img.scaled(fit, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    const QImage::Format f = img.format();
    if (f == QImage::Format_RGBA8888_Premultiplied || (w.webtoon && (f == QImage::Format_RGB888 || f == QImage::Format_Grayscale8)) || (!w.webtoon && f == QImage::Format_RGBA8888)) return finish(img);
    if (img.hasAlphaChannel()) img = img.convertToFormat(QImage::Format_RGBA8888_Premultiplied);
    else img = img.convertToFormat(w.webtoon ? QImage::Format_RGB888 : QImage::Format_RGBA8888);
    return finish(img);
}

QVector<int> order(int c, int n) {   // the current page, then three forward to one back
    QVector<int> o{c};
    for (int f = 1, b = 1; o.size() < 48 && (c + f < n || c - b >= 0);) {
        for (int k = 0; k < 3 && c + f < n; ++k, ++f) o.append(c + f);
        if (c - b >= 0) o.append(c - b++);
    }
    return o;
}
}   // namespace

QSize Want::shaped(QSize raw, QSize natural) const {
    if (!reshapes(natural)) return raw;
    return wide.startsWith(QLatin1String("rotate")) ? raw.transposed() : QSize(raw.width() / 2, raw.height() * 2);
}

QSizeF Want::alone(QSizeF size) const {
    if (turn && !webtoon && size.width() > size.height()) {   // fit sideways, then back to the page's own shape
        Want upright = *this;
        upright.turn = 0;
        return upright.alone(size.transposed()).transposed();
    }
    const double bw = boxW / size.width(), bh = boxH / size.height();
    const double s = (fit == QLatin1String("width") ? bw : fit == QLatin1String("height") ? bh : fit == QLatin1String("original") ? 1.0 : std::min(bw, bh)) * zoom * dpr;
    return size * s;
}

QSizeF Want::drawn(int page, QSize nat) const {
    if (webtoon) {
        const double dw = strip * dpr;
        // A wide page reshaped: its turned height, or each half, fills the strip.
        const double k = !reshapes(nat) ? dw / nat.width() : dw / (wide.startsWith(QLatin1String("rotate")) ? nat.height() : nat.width() / 2.0);
        return {nat.width() * k, nat.height() * k};
    }
    const auto it = need.constFind(page);
    return it != need.cend() ? *it : alone(QSizeF(nat));
}

QSizeF Want::drawnFor(int page, QSize nat, const Scanned &sc, bool known) const {
    if (reshapes(nat)) return drawn(page, nat);   // no crop on a reshaped page
    if (webtoon) {   // the whole page as wide as its crop fills the strip
        const double dw = strip * dpr / (crop && sc.done && !sc.strip.isNull() ? sc.strip.width() : 1.0);
        return {dw, dw * nat.height() / nat.width()};
    }
    if (!crop || !sc.done || sc.box.isNull()) return drawn(page, nat);
    const auto it = need.constFind(page);
    if (known && it != need.cend()) return *it;
    // Reader.alone: the crop fit alone, and the whole page drawn so its crop fills that.
    const QSizeF c = alone(QSizeF(nat.width() * sc.box.width(), nat.height() * sc.box.height()));
    return {c.width() / sc.box.width(), c.height() / sc.box.height()};
}

Lv Want::levelsFor(int page, const Scanned &sc, bool known) const {
    if (webtoon) return levels && sc.done ? sc.stripLevels : Lv{};
    const auto it = lv.constFind(page);
    if (known && it != lv.cend()) return *it;
    return levels && sc.done ? sc.levels : Lv{};
}

QString NativeInfo::builtQt() const { return QStringLiteral(MIHARCHY_BUILT_QT); }
QString NativeInfo::runtimeQt() const { return QString::fromLatin1(qVersion()); }

struct Root : QSGNode {
    explicit Root(std::shared_ptr<RenderSide> r) : render(std::move(r)) {}
    std::shared_ptr<RenderSide> render;
    std::unordered_map<quint64, TileNode *> nodes;   // every tile's node, attached or not
    std::vector<TileNode *> spare;                    // evicted nodes keep their GPU texture for the next page of that size
    // The pages share one size, so an eviction's texture takes the next upload as it is: no allocation, no freed VRAM
    // sitting in the driver's buffer cache.
    TileNode *take(QQuickWindow *w, QRhi *rhi, QSize s, bool alpha) {
        for (size_t i = 0; i < spare.size(); ++i)
            if (spare[i]->texture()->textureSize() == s && spare[i]->texture()->hasAlphaChannel() == alpha) { auto *n = spare[i]; spare.erase(spare.begin() + i); return n; }
        QRhiTexture *rt = rhi->newTexture(QRhiTexture::RGBA8, s);
        if (!rt->create()) { delete rt; return nullptr; }
        auto *n = new TileNode;
        n->setFlag(QSGNode::OwnedByParent, false);
        n->setTexture(w->createTextureFromRhiTexture(rt, QQuickWindow::CreateTextureOptions(alpha ? QQuickWindow::TextureHasAlphaChannel : QQuickWindow::TextureIsOpaque) | QQuickWindow::TextureOwnsGLTexture));
        n->setOwnsTexture(true);
        n->setFiltering(QSGTexture::Linear);
        return n;
    }
    void give(TileNode *n, bool keep) {
        if (n->parent()) removeChildNode(n);
        if (!keep) { delete n; return; }
        spare.push_back(n);
        while (spare.size() > 2) { delete spare.front(); spare.erase(spare.begin()); }
    }
    // The scene graph deletes the root with the window's graphics (a non-persistent scene graph hidden) or after the
    // item leaves the window. Its textures go with it: nothing queued may upload into them, none of its tiles is up.
    ~Root() override {
        render->commit.removeIf([this](const RenderSide::Commit &c) { return nodes.count(c.id) != 0; });
        {
            QMutexLocker l(&render->mu);
            for (auto &kv : nodes) render->up.remove(kv.first);
        }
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

void Fetcher::get(int chapter, int index, bool incognito, bool urgent, Done done, bool background) {
    if (!m_nam) { done(0, {}, {}); return; }
    QNetworkRequest rq(QUrl(QStringLiteral("%1/api/page/%2/%3%4").arg(m_url).arg(chapter).arg(index).arg(incognito ? QStringLiteral("/private") : QString())));
    rq.setRawHeader("Authorization", "Bearer " + m_secret);
    if (background) rq.setRawHeader("X-Miharchy-Background", "1");
    rq.setPriority(urgent ? QNetworkRequest::HighPriority : QNetworkRequest::NormalPriority);
    QNetworkReply *r = m_nam->get(rq);
    connect(r, &QNetworkReply::finished, this, [r, done] {
        const int st = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool ok = r->error() == QNetworkReply::NoError;
        QByteArray bytes = ok ? r->readAll() : QByteArray();
        QSize nat;
        const QList<QByteArray> sz = r->rawHeader("X-Image-Size").split('x');
        if (sz.size() == 2) nat = QSize(sz[0].toInt(), sz[1].toInt());
        r->deleteLater();
        done(ok || st ? st : 0, bytes, nat);
    });
}

// ---- render thread ----

void RenderSide::beforeRendering(QQuickWindow *w) {
    if (commit.isEmpty()) return;
    QSGRendererInterface *ri = w->rendererInterface();
    auto *rhi = static_cast<QRhi *>(ri->getResource(w, QSGRendererInterface::RhiResource));
    auto *sc = static_cast<QRhiSwapChain *>(ri->getResource(w, QSGRendererInterface::RhiSwapchainResource));
    QRhiCommandBuffer *cb = sc ? sc->currentFrameCommandBuffer() : nullptr;   // CommandListResource is the native list, null on OpenGL
    // A tile is up only once its upload is recorded. Without a command buffer, a texture of ours keeps its commit for
    // the next frame; a commit with no texture is the software path's, which Qt made and uploads itself.
    QRhiResourceUpdateBatch *u = rhi && cb ? rhi->nextResourceUpdateBatch() : nullptr;
    QVector<quint64> ids;
    QVector<Commit> kept;
    for (const Commit &c : std::as_const(commit)) {
        if (c.tex && !u) { kept.append(c); continue; }
        if (c.tex) u->uploadTexture(c.tex, QRhiTextureUploadDescription({QRhiTextureUploadEntry(0, 0, QRhiTextureSubresourceUploadDescription(c.img))}));
        ids.append(c.id);
    }
    if (u) cb->resourceUpdate(u);
    commit = kept;
    QMutexLocker l(&mu);
    for (quint64 id : std::as_const(ids)) up.insert(id);
    if (!owner) return;
    // A kept commit needs a frame to upload in. The page that is waited for may be showable now. Nothing else needs a
    // frame here: the upload itself rode one.
    if (!kept.isEmpty() || (!ids.isEmpty() && waiting.load())) QMetaObject::invokeMethod(owner, [o = owner] { o->update(); }, Qt::QueuedConnection);
}

// ---- PageSurface ----

PageSurface::PageSurface(QQuickItem *parent) : QQuickItem(parent), m_render(std::make_shared<RenderSide>()) {
    setFlag(ItemHasContents);
    setObjectName(QStringLiteral("pageSurface"));
    m_render->owner = this;
    m_pool.setMaxThreadCount(2);
    m_cut.setMaxThreadCount(1);
    m_fetch = new Fetcher;
    m_fetch->moveToThread(&m_io);
    connect(&m_io, &QThread::finished, m_fetch, &QObject::deleteLater);
    m_io.start();
}

PageSurface::~PageSurface() {
    { QMutexLocker l(&m_render->mu); m_render->owner = nullptr; }
    disconnect(m_cBefore);
    m_io.quit(); m_io.wait();
    m_pool.waitForDone();
    m_cut.waitForDone();
}

void PageSurface::setCore(const QString &url, const QString &secret) {
    QMetaObject::invokeMethod(m_fetch, [f = m_fetch, url, s = secret.toUtf8()] { f->setCore(url, s); }, Qt::QueuedConnection);
}

Want PageSurface::want() const { QMutexLocker l(&m_wantMu); return m_want; }

void PageSurface::refreshWant() {
    Want w;
    w.dpr = window() ? window()->effectiveDevicePixelRatio() : 1.0;
    w.strip = stripW(); w.webtoon = m_webtoon;
    if (m_layout.isEmpty()) { w.boxW = width(); w.boxH = height(); }
    else { w.fit = m_fit; w.boxW = m_boxW; w.boxH = m_boxH; w.zoom = m_zoom; }
    w.crop = m_crop; w.levels = m_levels; w.turn = m_turn; w.wide = m_wide;
    for (const Placed &p : std::as_const(m_layout)) {
        const QSizeF box = p.turn ? p.rect.size().transposed() : p.rect.size();
        if (p.part.width() > 0 && p.part.height() > 0) w.need.insert(p.page, QSizeF(box.width() / p.part.width() * w.dpr, box.height() / p.part.height() * w.dpr));
        w.lv.insert(p.page, p.levels);
    }
    QMutexLocker l(&m_wantMu);
    m_want = w;
}

void PageSurface::open(int chapter, int pages, bool webtoon, int startPage) {
    close();
    ++m_session;
    m_chapter = chapter; m_pages = pages; m_webtoon = webtoon;
    m_current = qBound(0, startPage, qMax(0, pages - 1));
    m_slots.resize(pages);
    m_spots.fill(Spot{}, webtoon ? pages : 0);
    m_adopted = false;
    if (m_ahead.chapter == chapter && m_ahead.page == m_current && m_ahead.webtoon == webtoon && !m_ahead.img.isNull()) {
        Slot &s = m_slots[m_current];
        s.natural = m_ahead.natural; s.jpeg = m_ahead.jpeg; s.scan = m_ahead.scan; s.baked = m_ahead.baked; s.wide = m_ahead.wide;
        s.epoch = ++m_epochSeq;
        take(s, m_ahead.img);
        m_adopted = true;
    }
    if (m_ahead.chapter == chapter) preload(-1, -1);
    m_open = true; m_scrollY = 0; m_fetches = m_decodes = m_viewDecodes = m_decodesStale = 0; *m_decodesCancelled = 0;
    QQuickItem *flick = parentItem();
    m_handed = webtoon && flick && flick->metaObject()->indexOfProperty("contentY") >= 0;
    if (m_handed) {
        m_cFollow = connect(flick, SIGNAL(contentYChanged()), this, SLOT(follow()));
        m_scrollY = flick->property("contentY").toReal();
    }
    m_render->waiting = true;
    refreshWant(); layout();
    if (webtoon && !m_handed) { m_scrollY = m_spots.value(m_current).y; emit scrollYChanged(); }
    emit openChanged(); emit pageChanged();
    plan(); update();
}

void PageSurface::close() {
    for (int i = 0; i < m_slots.size(); ++i) dropSlot(i);
    disconnect(m_cFollow);
    m_slots.clear(); m_spots.clear(); m_layout.clear(); m_open = false; m_handed = false; m_pages = 0; m_contentH = 0;
    update();
}

void PageSurface::follow() {
    if (m_handed && parentItem()) setScrollY(parentItem()->property("contentY").toReal());
}

void PageSurface::placeStrip(int session, int page, qreal y, qreal height) {
    if (!m_open || !m_handed || session != m_session || page < 0 || page >= m_pages) return;
    Spot &sp = m_spots[page];
    if (sp.y == y && sp.h == height) return;
    sp.y = y; sp.h = height;
    // A new delegate places itself at y 0 before the strip moves it, so every page it makes at once read as in view and
    // started urgent. The plan waits for the polish pass: the strip's own polish places its delegates, and this one runs
    // after it in the same pass, before the frame syncs, so the fetch starts no later than before.
    polish();
}

void PageSurface::updatePolish() {
    plan(); update();
}

void PageSurface::goTo(int page) {
    if (!m_open || page < 0 || page >= m_pages || page == m_current) return;
    if (m_webtoon) { if (!m_handed) setScrollY(m_spots.value(page).y); return; }
    m_current = page;
    if (!m_layout.isEmpty()) { m_layout.clear(); refreshWant(); }
    if (m_slots[page].state == Slot::Failed) m_slots[page].state = Slot::Idle;
    m_render->waiting = true;
    emit pageChanged();
    update();
    plan();
}

void PageSurface::setLayout(const QVariantList &items, const QString &fit, qreal boxW, qreal boxH, qreal zoom) {
    if (!m_open || m_webtoon) return;
    QVector<Placed> next;
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        Placed p;
        p.page = m.value(QStringLiteral("page")).toInt();
        if (p.page < 0 || p.page >= m_pages) continue;
        p.rect = QRectF(m.value(QStringLiteral("x")).toDouble(), m.value(QStringLiteral("y")).toDouble(), m.value(QStringLiteral("width")).toDouble(), m.value(QStringLiteral("height")).toDouble());
        const QVariantMap part = m.value(QStringLiteral("part")).toMap();
        if (!part.isEmpty()) p.part = QRectF(part.value(QStringLiteral("x")).toDouble(), part.value(QStringLiteral("y")).toDouble(), part.value(QStringLiteral("width")).toDouble(), part.value(QStringLiteral("height")).toDouble());
        p.turn = m.value(QStringLiteral("turn")).toInt();
        const QVariantMap lv = m.value(QStringLiteral("levels")).toMap();
        if (!lv.isEmpty()) p.levels = Lv{lv.value(QStringLiteral("black")).toInt(), lv.value(QStringLiteral("white")).toInt()};
        next.append(p);
    }
    std::sort(next.begin(), next.end(), [](const Placed &a, const Placed &b) { return a.page < b.page; });
    if (next == m_layout && fit == m_fit && boxW == m_boxW && boxH == m_boxH && zoom == m_zoom) return;
    m_layout = next; m_fit = fit; m_boxW = boxW; m_boxH = boxH; m_zoom = zoom;
    if (!m_layout.isEmpty() && m_layout.first().page != m_current) {
        m_current = m_layout.first().page;
        for (const Placed &p : std::as_const(m_layout)) if (m_slots[p.page].state == Slot::Failed) m_slots[p.page].state = Slot::Idle;
        emit pageChanged();
    }
    m_render->waiting = true;
    refreshWant(); plan(); update();
}

void PageSurface::preload(int chapter, int page) {
    if (m_ahead.chapter == chapter && m_ahead.page == page) return;
    if (m_ahead.live) *m_ahead.live = false;
    m_ahead = Ahead{};
    m_ahead.chapter = chapter; m_ahead.page = page;
    if (chapter < 0 || page < 0) return;
    const int ep = m_ahead.epoch = ++m_epochSeq;
    auto live = m_ahead.live = std::make_shared<std::atomic<bool>>(true);
    QPointer<PageSurface> self(this);
    QThreadPool *pool = &m_pool;
    Fetcher *f = m_fetch;
    const bool incognito = m_incognito;
    QMetaObject::invokeMethod(f, [=] {
        if (!*live) return;
        f->get(chapter, page, incognito, false, [=](int st, QByteArray bytes, QSize nat) {
            if (!*live || st != 200 || bytes.isEmpty()) return;   // the turn fetches it, and says if it fails
            pool->start([=] {
                if (!*live) return;
                Want w = self ? self->want() : Want{};
                w.need.clear(); w.lv.clear();   // those are this chapter's pages
                QSize natural = nat; bool jpeg = false; QString err; Scanned sc; Lv baked; QString shaped;
                const QImage img = decode(bytes, w, page, &sc, &natural, &jpeg, &baked, &shaped, &err, live.get());
                if (!*live) return;
                QMetaObject::invokeMethod(self.data(), [=] { if (self) self->aheadIn(ep, img, natural, jpeg, w.webtoon, sc, baked, shaped); }, Qt::QueuedConnection);
            });
        }, true);
    }, Qt::QueuedConnection);
}

void PageSurface::aheadIn(int epoch, const QImage &img, QSize natural, bool jpeg, bool webtoon, const Scanned &sc, Lv baked, const QString &shaped) {
    if (epoch != m_ahead.epoch || img.isNull()) return;
    m_ahead.img = img; m_ahead.natural = natural; m_ahead.jpeg = jpeg; m_ahead.webtoon = webtoon; m_ahead.scan = sc; m_ahead.baked = baked; m_ahead.wide = shaped;
    m_ahead.live.reset();
    emit preloaded(m_ahead.chapter, m_ahead.page, natural.width(), natural.height(), sc.qml);
}

void PageSurface::retry(int page) {
    if (!m_open || page < 0 || page >= m_pages || m_slots[page].state != Slot::Failed) return;
    m_slots[page].state = Slot::Idle;
    plan();
}

QString PageSurface::pageError(int page) const {
    return page >= 0 && page < m_slots.size() && m_slots[page].state == Slot::Failed ? m_slots[page].error : QString();
}

void PageSurface::setStripWidth(qreal w) {
    if (qFuzzyCompare(w, m_stripW)) return;
    m_stripW = w; emit stripWidthChanged();
    if (!m_open || !m_webtoon) return;
    refreshWant(); layout(); plan(); update();
}

void PageSurface::setScrollY(qreal y) {
    if (!m_handed) y = qBound<qreal>(0, y, qMax<qreal>(0, m_contentH - height()));
    if (y == m_scrollY) return;
    m_scrollY = y; emit scrollYChanged();
    if (m_open && m_webtoon) {
        if (!m_handed) {   // the reader tracks the page of a strip it lays out
            int cur = 0;
            while (cur + 1 < m_spots.size() && m_spots[cur + 1].y <= y + height() / 2) ++cur;
            if (cur != m_current) { m_current = cur; emit pageChanged(); }
        }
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
        disconnect(m_cBefore);
        // The render thread runs this; it touches only the shared side, never the item, which may be gone by then.
        if (QQuickWindow *w = d.window)
            m_cBefore = connect(w, &QQuickWindow::beforeRendering, w, [r = m_render, w] { r->beforeRendering(w); }, Qt::DirectConnection);
    } else if (c == ItemDevicePixelRatioHasChanged && m_open) {
        refreshWant(); plan(); update();
    }
}

// ---- planning (GUI thread) ----

qreal PageSurface::pageH(int i) const {
    if (m_handed) return m_spots[i].h;
    const QSize n = m_slots[i].natural;
    const QRectF p = partOf(i);
    return n.isValid() && n.width() > 0 ? m_stripW * n.height() * p.height() / (n.width() * p.width()) : m_stripW * 1.4;
}

QRectF PageSurface::partOf(int i) const {
    const Scanned &sc = m_slots[i].scan;
    const QSize n = m_slots[i].natural;
    if (!m_wide.isEmpty() && n.width() > n.height()) return QRectF(0, 0, 1, 1);   // a reshaped page is not cropped
    return m_crop && sc.done && !sc.strip.isNull() ? sc.strip : QRectF(0, 0, 1, 1);
}

QRectF PageSurface::tileAt(int i, const Tile &t) const {
    const Slot &s = m_slots[i];
    const QRectF p = partOf(i);
    const qreal f = pageH(i) / (s.decoded.height() * p.height());
    return QRectF((width() - stripW()) / 2, m_spots[i].y + (t.y0 - p.y() * s.decoded.height()) * f, stripW(), t.rows * f);
}

void PageSurface::layout() {
    if (!m_webtoon || m_handed) return;
    qreal y = 0;
    for (int i = 0; i < m_pages; ++i) { m_spots[i] = Spot{y, pageH(i)}; y += m_spots[i].h; }
    if (y != m_contentH) { m_contentH = y; emit contentHeightChanged(); }
}

// A page's natural unit square as an operation (Want::wide) lays it out: each part of it, where that part sits in the
// shape it makes, and its quarter turn (90 clockwise).
struct Piece { QRectF from, at; int turn; };
static QVector<Piece> piecesOf(const QString &op, const QRectF &crop = QRectF(0, 0, 1, 1)) {
    const QRectF whole(0, 0, 1, 1), top(0, 0, 1, 0.5), bottom(0, 0.5, 1, 0.5), left(0, 0, 0.5, 1), right(0.5, 0, 0.5, 1);
    if (op.isEmpty()) return {{crop, whole, 0}};
    if (op.startsWith(QLatin1String("rotate"))) return {{whole, whole, op == QLatin1String("rotate") ? 90 : -90}};
    const bool leftFirst = op == QLatin1String("splitLeft");
    return {{right, leftFirst ? bottom : top, 0}, {left, leftFirst ? top : bottom, 0}};
}
static QRectF turned(const QRectF &r, int q) {   // in the unit square
    if (q == 90) return {1 - r.y() - r.height(), r.x(), r.height(), r.width()};
    if (q == -90) return {r.y(), 1 - r.x() - r.width(), r.height(), r.width()};
    return r;
}
// r, inside from, carried to the same spot of to, a quarter turn q on the way.
static QRectF carried(const QRectF &r, const QRectF &from, const QRectF &to, int q) {
    const QRectF u = turned({(r.x() - from.x()) / from.width(), (r.y() - from.y()) / from.height(), r.width() / from.width(), r.height() / from.height()}, q);
    return {to.x() + u.x() * to.width(), to.y() + u.y() * to.height(), u.width() * to.width(), u.height() * to.height()};
}

QVector<Quad> PageSurface::quadsOf(int i, QSize decoded, const QString &wide, const Tile &t) const {
    const QSize n = m_slots[i].natural;
    const QString op = n.width() > n.height() ? m_wide : QString();
    const QRectF slot((width() - stripW()) / 2, m_spots[i].y - m_scrollY, stripW(), pageH(i));
    if (wide == op) {
        const QRectF p = partOf(i);
        const qreal f = slot.height() / (decoded.height() * p.height());
        return {{QRectF(slot.x(), slot.y() + (t.y0 - p.y() * decoded.height()) * f, slot.width(), t.rows * f), QRectF(p.x() * t.texW, t.pad, p.width() * t.texW, t.rows)}};
    }
    const QRectF rows(0, double(t.y0) / decoded.height(), 1, double(t.rows) / decoded.height());
    QVector<Quad> out;
    for (const Piece &was : piecesOf(wide)) {
        const QRectF had = rows & was.at;
        if (had.isEmpty()) continue;
        const QRectF page = carried(had, was.at, was.from, -was.turn);
        for (const Piece &now : piecesOf(op, partOf(i))) {
            const QRectF both = page & now.from;
            if (both.isEmpty()) continue;
            const QRectF at = carried(both, now.from, now.at, now.turn), src = carried(both, was.from, was.at, was.turn);
            out.append({QRectF(slot.x() + at.x() * slot.width(), slot.y() + at.y() * slot.height(), at.width() * slot.width(), at.height() * slot.height()),
                        QRectF(src.x() * t.texW, src.y() * decoded.height() - t.y0 + t.pad, src.width() * t.texW, src.height() * decoded.height()), now.turn - was.turn});
        }
    }
    return out;
}

bool PageSurface::tileUp(const Tile &t) const {
    if (!t.handed) return false;
    QMutexLocker l(&m_render->mu);
    return m_render->up.contains(t.id);
}

QVector<Placed> PageSurface::placed() const {
    if (!m_layout.isEmpty() || !m_open) return m_layout;
    Placed p; p.page = m_current;
    const Slot &s = m_slots[m_current];
    if (!s.decoded.isEmpty()) {
        const double k = std::min(width() / s.decoded.width(), height() / s.decoded.height());
        const double w = s.decoded.width() * k, h = s.decoded.height() * k;
        p.rect = QRectF((width() - w) / 2, (height() - h) / 2, w, h);
    }
    return {p};
}

bool PageSurface::inView(int i) const {
    if (!m_webtoon) {
        if (m_layout.isEmpty()) return i == m_current;
        for (const Placed &p : m_layout) if (p.page == i) return true;
        return false;
    }
    return i < m_spots.size() && m_spots[i].h >= 0 && m_spots[i].y < m_scrollY + height() && m_spots[i].y + m_spots[i].h > m_scrollY;
}

// The decode no longer answers the want (the DPR, the window, the fit or the zoom changed). Paged: a decode that
// covers the page and is not far larger stays, so a page decoded ahead for the size it shows alone also serves a spread.
static bool stale(const Slot &s, const Want &w, int page) {
    if (s.state != Slot::Ready) return false;
    const QSize f = fitFor(w, page, s.natural, s.jpeg, s.scan), d = s.decoded;
    if ((w.crop || w.levels) && !s.scan.done) return true;
    if (w.levelsFor(page, s.scan, true) != s.baked) return true;
    // A split, an inverted split and both turns share one shape: the operation in the pixels has to match too.
    if (w.webtoon) return d != w.shaped(f, s.natural) || s.wide != (w.reshapes(s.natural) ? w.wide : QString());
    return d.width() < f.width() - 1 || d.height() < f.height() - 1 || qint64(d.width()) * d.height() * 4 > qint64(f.width()) * f.height() * 9;
}

void PageSurface::plan() {
    if (!m_open || !window() || width() <= 0 || height() <= 0) return;
    if (m_webtoon && stripW() <= 0) return;
    m_webtoon ? planStrip() : planPaged();
}

void PageSurface::planPaged() {
    const Want w = want();
    QVector<char> keep(m_pages, 0);
    QVector<int> ord;
    qint64 sum = 0;
    // A page is priced at what its decode for this want costs, also while an old decode is still held or a new one runs.
    // A page never fetched takes the current page's size: a chapter's pages mostly share one. Its own size, once the
    // bytes land, replaces that and stays.
    // The pages laid out come first and are kept whatever they cost.
    const Slot &cur = m_slots[m_current];
    const QSize guess = cur.natural.isValid() ? cur.natural : QSize(int(w.boxW * w.dpr), int(w.boxH * w.dpr));
    QVector<int> shown;
    if (m_layout.isEmpty()) shown.append(m_current);
    for (const Placed &p : std::as_const(m_layout)) shown.append(p.page);
    for (int p : shown + order(m_current, m_pages)) {
        if (keep[p]) continue;
        const Slot &s = m_slots[p];
        const QSize fit = s.natural.isValid() ? fitFor(w, p, s.natural, s.jpeg, s.scan) : fitFor(w, p, guess, cur.natural.isValid() && cur.jpeg, cur.scan);
        // A page held at the want's size costs exactly this; a larger decode that still serves costs what it holds.
        const QSize held = s.state == Slot::Ready && !stale(s, w, p) ? s.decoded : fit;
        const qint64 cost = qint64(held.width()) * held.height() * 4;
        const bool must = shown.contains(p);
        if (!must && sum + cost > kBudget) break;
        sum += cost; keep[p] = 1; ord.append(p);
    }
    int inflight = 0;
    for (int i = 0; i < m_pages; ++i) {
        Slot &s = m_slots[i];
        if (!keep[i] && ((s.state != Slot::Idle && s.state != Slot::Failed) || !s.tiles.isEmpty())) dropSlot(i);
        else if (s.state == Slot::Fetching || s.state == Slot::Decoding) ++inflight;
    }
    for (int p : ord) {
        Slot &s = m_slots[p];
        const bool idle = s.state == Slot::Idle, redo = stale(s, w, p);
        if (!idle && !redo) continue;
        const bool must = shown.contains(p);
        if (!must) {
            // the pages asked for go first
            bool waiting = false;
            for (int q : std::as_const(shown)) waiting |= m_slots[q].state == Slot::Idle || m_slots[q].state == Slot::Fetching;
            if (waiting || inflight >= kMaxFetch) continue;
        }
        startSlot(p, must);
        ++inflight;
    }
}

void PageSurface::planStrip() {
    const Want w = want();
    const qreal H = height(), z0 = m_scrollY - 1.5 * H, z1 = m_scrollY + 4 * H;   // the view, a viewport and a half back, three ahead
    int inflight = 0;
    bool viewReady = true;   // what is in view loads before anything ahead of it, as the current page does when paged
    for (int i = 0; i < m_pages; ++i) {
        const Slot &s = m_slots[i];
        if (s.state == Slot::Fetching || s.state == Slot::Decoding) ++inflight;
        if (inView(i) && s.state != Slot::Ready && s.state != Slot::Failed) viewReady = false;
    }
    for (int i = 0; i < m_pages; ++i) {
        Slot &s = m_slots[i];
        const qreal top = m_spots[i].y, bot = top + pageH(i);
        if (m_spots[i].h < 0 || bot <= z0 - H || top >= z1 + H) {   // no place, or out of range with a viewport of hysteresis
            if ((s.state != Slot::Idle && s.state != Slot::Failed) || !s.tiles.isEmpty() || !s.src.isNull()) dropSlot(i);
            continue;
        }
        const bool need = bot > z0 && top < z1;
        if (need && (s.state == Slot::Idle || stale(s, w, i))) {
            const bool vis = bot > m_scrollY && top < m_scrollY + H;
            if (vis || (viewReady && inflight < kMaxFetch)) { startSlot(i, vis); ++inflight; }
        }
        // A page decoding again still has its last decode, and a scroll meanwhile needs slabs of it as before.
        if (s.state != Slot::Ready && s.src.isNull()) continue;
        QVector<int> which;
        for (int k = 0; k < s.tiles.size(); ++k) {
            Tile &t = s.tiles[k];
            QRectF at;
            if (s.state == Slot::Ready) at = tileAt(i, t);
            else {   // its shape may not be the page's shape now
                for (const Quad &q : quadsOf(i, s.decoded, s.wide, t)) at |= q.rect;
                at.translate(0, m_scrollY);
            }
            const qreal tt = at.top(), tb = at.bottom();
            if (tb > z0 && tt < z1) { if (!t.handed && !t.building) which.append(k); }
            else if (t.handed && (tb <= z0 - H || tt >= z1 + H)) { m_drop.append(t.id); t.handed = false; t.id = 0; }
        }
        if (!which.isEmpty()) buildTiles(i, which);
        // A page of one or two slabs stays whole near the view; a taller one has slabs a jump can miss.
        if (s.state == Slot::Ready && s.tiles.size() > 2 && s.soft.tiles.isEmpty()) buildSoft(i);
    }
}

void PageSurface::startSlot(int i, bool urgent) {
    Slot &s = m_slots[i];
    cancel(s);
    for (Tile &t : s.tiles) t.building = false;   // cancel() stopped those cuts: planStrip asks for them again
    if (!s.soft.tiles.isEmpty() && s.soft.tiles[0].building) s.soft = {};
    s.state = Slot::Fetching;
    ++m_fetches;
    const int ep = s.epoch;
    auto live = s.live = std::make_shared<std::atomic<bool>>(true);
    QPointer<PageSurface> self(this);
    const int chapter = m_chapter;
    const bool incognito = m_incognito;
    const Scanned scan0 = s.scan;
    QThreadPool *pool = &m_pool;
    const auto cancelled = m_decodesCancelled;
    // Fetcher thread -> worker -> back here. The want is read when the bytes land, not now.
    Fetcher *f = m_fetch;
    QMetaObject::invokeMethod(f, [=] {
        if (!*live) return;
        f->get(chapter, i, incognito, urgent, [=](int st, QByteArray bytes, QSize nat) {
            if (!*live) return;
            if (st != 200 || bytes.isEmpty()) {
                const QString why = st ? QStringLiteral("HTTP %1").arg(st) : QStringLiteral("no reply from core");
                QMetaObject::invokeMethod(self.data(), [=] { if (self && i < self->m_slots.size() && self->m_slots[i].epoch == ep) self->fail(i, why); }, Qt::QueuedConnection);
                return;
            }
            QMetaObject::invokeMethod(self.data(), [=] { if (self) self->sized(i, ep, nat); }, Qt::QueuedConnection);
            pool->start([=] {
                if (!*live) { ++*cancelled; return; }
                QSize natural = nat; bool jpeg = false; QString err; Scanned sc = scan0; Lv baked; QString shaped;
                const QImage img = decode(bytes, self ? self->want() : Want{}, i, &sc, &natural, &jpeg, &baked, &shaped, &err, live.get());
                if (!*live) { ++*cancelled; return; }   // a dropped page posts nothing, so it can never reach fail()
                QMetaObject::invokeMethod(self.data(), [=] { if (self) self->decoded(i, ep, img, natural, jpeg, err, sc, baked, shaped); }, Qt::QueuedConnection);
            });
        });
    }, Qt::QueuedConnection);
}

void PageSurface::letGo(QVector<Tile> &tiles) {
    QSet<quint64> ids;
    for (const Tile &t : std::as_const(tiles)) if (t.handed) { m_drop.append(t.id); ids.insert(t.id); }
    // Not yet at a sync (a hidden window has none): the image goes now, not when the window draws again.
    if (!ids.isEmpty()) m_create.removeIf([&ids](const Create &c) { return ids.contains(c.id); });
    tiles.clear();
}

void PageSurface::dropTiles(Slot &s) {
    letGo(s.old.tiles);
    letGo(s.tiles);
    letGo(s.soft.tiles);
    letGo(s.softWas.tiles);
    s.src = QImage();
}

// At a sync: a page whose new tiles in view are up, or that left the view, lets its old ones go. This same sync draws
// the new ones, so the swap shows in one frame.
void PageSurface::retireOld() {
    for (int i = 0; i < m_slots.size(); ++i) {
        Slot &s = m_slots[i];
        if (!s.old.tiles.isEmpty() && (!inView(i) || tilesUp(i))) letGo(s.old.tiles);
        if (!s.softWas.tiles.isEmpty() && !s.soft.tiles.isEmpty() && tileUp(s.soft.tiles[0])) letGo(s.softWas.tiles);
    }
}

void PageSurface::cancel(Slot &s) {
    if (s.live) *s.live = false;
    s.live.reset();
    s.epoch = ++m_epochSeq;
}

void PageSurface::dropSlot(int i) {
    Slot &s = m_slots[i];
    dropTiles(s);
    cancel(s);
    s.state = Slot::Idle;
    update();
}

void PageSurface::fail(int i, const QString &reason) {
    Slot &s = m_slots[i];
    dropTiles(s);
    cancel(s);
    s.state = Slot::Failed; s.error = reason;
    qWarning("PageSurface: page %d failed: %s", i, qPrintable(reason));
    emit pageFailed(i, reason);
    plan(); update();
}

// The bytes landed. With X-Image-Size the strip lays out at the page's real height before the decode ends.
void PageSurface::sized(int i, int epoch, QSize natural) {
    if (i >= m_slots.size() || m_slots[i].epoch != epoch) return;
    Slot &s = m_slots[i];
    if (s.state == Slot::Fetching) s.state = Slot::Decoding;
    if (!natural.isValid() || s.natural == natural) return;
    const qreal oldH = m_webtoon ? pageH(i) : 0;
    s.natural = natural;
    // The reader lays the page out at its real size: the layout that comes back is in place before the decode lands.
    emit pageSized(i, natural.width(), natural.height());
    if (!m_webtoon || m_handed) return;   // the reader sizes the page's delegate, and the strip moves it
    const qreal delta = pageH(i) - oldH;
    layout();
    // A page above the view that changes size would push the view: carry the scroll with it.
    if (delta != 0 && i + 1 < m_spots.size() && m_spots[i + 1].y - delta <= m_scrollY) { m_scrollY += delta; emit scrollYChanged(); }
    plan(); update();
}

void PageSurface::decoded(int i, int epoch, const QImage &img, QSize natural, bool jpeg, const QString &err, const Scanned &sc, Lv baked, const QString &shaped) {
    ++m_decodes;
    if (i >= m_slots.size() || m_slots[i].epoch != epoch) { ++m_decodesStale; return; }
    if (inView(i)) ++m_viewDecodes;
    if (img.isNull()) { fail(i, err); return; }
    sized(i, epoch, natural);
    if (i >= m_slots.size() || m_slots[i].epoch != epoch) return;   // the new layout put it out of range
    Slot &s = m_slots[i];
    // A re-decode replaces the old tiles. The new ones show only after a worker cuts them (the strip) and a frame uploads
    // them, so a page in view keeps the last tiles that covered it until then.
    if (inView(i) && !s.tiles.isEmpty() && (s.old.tiles.isEmpty() || tilesUp(i))) {
        letGo(s.old.tiles);
        s.tiles.removeIf([](const Tile &t) { return !t.handed; });
        s.old = {s.decoded, s.wide, s.tiles};
        s.tiles.clear();
    }
    letGo(s.tiles);
    // The new decode's small picture is made after its slabs: the last one that is up stays until then.
    if (!s.soft.tiles.isEmpty() && tileUp(s.soft.tiles[0])) { letGo(s.softWas.tiles); s.softWas = s.soft; }
    else letGo(s.soft.tiles);
    s.soft = {};
    const bool scanned = sc.done && !s.scan.done;
    s.jpeg = jpeg; s.scan = sc; s.baked = baked; s.wide = shaped;
    take(s, img);
    // A page on screen decoded again draws its old tile until a paint places the new one after the upload: the page is
    // awaited again, so the upload asks for that paint.
    if (!m_webtoon && inView(i)) m_render->waiting = true;
    // ReaderView lays the page out with its crop now, inside this call: the frame that first draws it has both.
    if (scanned) emit pageScanned(i, sc.qml);
    plan();
    update();
}

// The slot holds img: a page is one texture now; a strip is cut into slabs as they near the view.
void PageSurface::take(Slot &s, const QImage &img) {
    s.decoded = img.size(); s.state = Slot::Ready;
    if (m_webtoon) {
        s.src = img;
        for (int y = 0; y < img.height(); y += kSlab) {
            Tile t; t.y0 = y; t.rows = qMin(kSlab, img.height() - y);
            t.pad = qMin(1, y); t.texW = img.width(); t.texH = t.rows + t.pad + (y + t.rows < img.height() ? 1 : 0);
            s.tiles.append(t);
        }
    } else {
        Tile t; t.id = m_nextId++; t.rows = img.height(); t.texW = img.width(); t.texH = img.height(); t.handed = true;
        s.tiles.append(t);
        m_create.append({t.id, img, 0, t.rows, 0});
    }
}

void PageSurface::setLookMap(const QVariantMap &m) {
    if (m == m_lookMap) return;
    m_lookMap = m;
    const auto f = [&m](const char *k, double d) { return float(m.value(QLatin1String(k), d).toDouble()); };
    Look l = m_lookNow;
    l.on = !m.isEmpty();
    l.sat = f("sat", 1); l.invert = f("invert", 0); l.gain = f("gain", 1);
    l.r = f("r", 0); l.g = f("g", 0); l.b = f("b", 0); l.a = f("a", 0); l.mode = f("mode", 0);
    m_lookNow = l;
    emit lookChanged();
    update();   // drawing only: nothing decodes again
}

void PageSurface::setShaders(const QVariantList &urls) {
    m_shaders = urls;
    if (urls.size() == 2) { m_lookNow.vert = urls.at(0).toUrl().toLocalFile(); m_lookNow.frag = urls.at(1).toUrl().toLocalFile(); }
    emit lookChanged();
}

void PageSurface::look() {
    emit lookChanged();
    if (!m_open) return;
    refreshWant(); plan(); update();
}

void PageSurface::buildTiles(int i, const QVector<int> &which) {
    Slot &s = m_slots[i];
    QThreadPool *pool = inView(i) ? &m_cut : &m_pool;   // a page in view never waits behind a decode
    for (int k : which) {
        Tile &t = s.tiles[k];
        t.building = true;
        QPointer<PageSurface> self(this);
        const QImage src = s.src;
        const int ep = s.epoch, y = t.y0 - t.pad, h = t.texH;
        const qint64 of = src.cacheKey();
        const auto live = s.live;
        pool->start([=] {
            if (live && !*live) return;
            const QImage::Format f = src.format();
            QImage slab = mapped(src.width(), h, f == QImage::Format_RGBA8888_Premultiplied ? f : QImage::Format_RGBA8888);
            for (int r = 0; r < h; ++r) {
                const uchar *in = src.constScanLine(y + r);
                uchar *out = slab.scanLine(r);
                if (f == QImage::Format_RGBA8888_Premultiplied) memcpy(out, in, size_t(src.width()) * 4);
                else if (f == QImage::Format_RGB888) for (int x = 0; x < src.width(); ++x, in += 3, out += 4) { out[0] = in[0]; out[1] = in[1]; out[2] = in[2]; out[3] = 255; }
                else for (int x = 0; x < src.width(); ++x, ++in, out += 4) { out[0] = out[1] = out[2] = *in; out[3] = 255; }   // Grayscale8
            }
            QMetaObject::invokeMethod(self.data(), [=] { if (self) self->tileBuilt(i, ep, of, k, slab); }, Qt::QueuedConnection);
        });
    }
}

void PageSurface::tileBuilt(int i, int epoch, qint64 of, int k, const QImage &img) {
    if (i >= m_slots.size()) return;
    Slot &s = m_slots[i];
    // A slab of the last decode can land after the new one did, under the same epoch.
    if (epoch != s.epoch || of != s.src.cacheKey() || k >= s.tiles.size() || !s.tiles[k].building) return;
    Tile &t = s.tiles[k];
    t.building = false; t.handed = true; t.id = m_nextId++;
    m_create.append({t.id, img, t.y0, t.rows, t.pad});
    update();
}

void PageSurface::buildSoft(int i) {
    Slot &s = m_slots[i];
    const double k = std::min(1.0, std::sqrt(double(kSoft) / (double(s.src.width()) * s.src.height())));
    const QSize size(qMax(1, qRound(s.src.width() * k)), qMax(1, qRound(s.src.height() * k)));
    Tile t; t.texW = size.width(); t.rows = t.texH = size.height(); t.building = true;
    s.soft = {size, s.wide, {t}};
    QPointer<PageSurface> self(this);
    const QImage src = s.src;
    const int ep = s.epoch;
    const qint64 of = src.cacheKey();
    const auto live = s.live;
    // After this page's slabs on the same thread: a page in view shows sharp no later for it.
    (inView(i) ? &m_cut : &m_pool)->start([=] {
        if (live && !*live) return;
        const QImage::Format f = src.format() == QImage::Format_RGBA8888_Premultiplied ? src.format() : QImage::Format_RGBA8888;
        const QImage small = src.scaled(size * 2, Qt::IgnoreAspectRatio, Qt::FastTransformation)
                                 .scaled(size, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(f);
        QMetaObject::invokeMethod(self.data(), [=] { if (self) self->softBuilt(i, ep, of, small); }, Qt::QueuedConnection);
    });
}

void PageSurface::softBuilt(int i, int epoch, qint64 of, const QImage &img) {
    if (i >= m_slots.size()) return;
    Slot &s = m_slots[i];
    if (epoch != s.epoch || of != s.src.cacheKey() || s.soft.tiles.isEmpty() || !s.soft.tiles[0].building) return;
    Tile &t = s.soft.tiles[0];
    t.building = false; t.handed = true; t.id = m_nextId++;
    m_create.append({t.id, img, 0, t.rows, 0});
    update();
}

const Slot::Old *PageSurface::softOf(int i) const {
    const Slot &s = m_slots[i];
    for (const Slot::Old *o : {&s.soft, &s.softWas}) if (!o->tiles.isEmpty() && tileUp(o->tiles[0])) return o;
    return nullptr;
}

bool PageSurface::covered(int i) const {
    const Slot &s = m_slots[i];
    if (s.state == Slot::Ready && s.old.tiles.isEmpty()) return tilesUp(i);
    // Decoding again: what it draws has to cover its place as the page is laid out now.
    const QRectF place = QRectF((width() - stripW()) / 2, m_spots[i].y - m_scrollY, stripW(), pageH(i)) & QRectF(0, 0, width(), height());
    const bool old = !s.old.tiles.isEmpty();
    qreal drawn = 0;
    for (const Tile &t : old ? s.old.tiles : s.tiles) {
        if (!tileUp(t)) continue;
        for (const Quad &q : quadsOf(i, old ? s.old.decoded : s.decoded, old ? s.old.wide : s.wide, t)) { const QRectF r = q.rect & place; drawn += r.width() * r.height(); }
    }
    return drawn >= 0.998 * place.width() * place.height();
}

// ---- the bench contract ----

bool PageSurface::pageShown(int n) const {
    if (!m_open || n < 0 || n >= m_slots.size() || !inView(n)) return false;
    const Slot &s = m_slots[n];
    // Paged: a page decoding again for a new size still shows its old texture.
    if (!m_webtoon) return tilesUp(n) || (!s.old.tiles.isEmpty() && tileUp(s.old.tiles[0]));
    return s.state == Slot::Ready && tilesUp(n);
}

bool PageSurface::tilesUp(int i) const {
    const Slot &s = m_slots[i];
    if (!m_webtoon) return !s.tiles.isEmpty() && tileUp(s.tiles[0]);
    for (const Tile &t : s.tiles) {
        const QRectF at = tileAt(i, t);
        if (at.bottom() > m_scrollY && at.top() < m_scrollY + height() && !tileUp(t)) return false;
    }
    return !s.tiles.isEmpty();
}

int PageSurface::blankInView() const {
    if (!m_open) return 1;
    int blank = 0;
    for (int i = 0; i < m_pages; ++i) {
        if (!inView(i)) continue;
        const Slot &s = m_slots[i];
        if (!m_webtoon) { blank += !pageShown(i); continue; }
        if (softOf(i)) continue;   // the whole page, small, is under whatever is missing
        if (s.state != Slot::Ready || !s.old.tiles.isEmpty()) { blank += !covered(i); continue; }
        if (s.tiles.isEmpty()) { ++blank; continue; }
        for (const Tile &t : s.tiles) {
            const QRectF at = tileAt(i, t);
            if (at.bottom() > m_scrollY && at.top() < m_scrollY + height() && !tileUp(t)) ++blank;
        }
    }
    return blank;
}

QVariantMap PageSurface::stats() const {
    qint64 bytes = 0; int textures = 0;
    for (const Slot &s : m_slots) {
        bytes += s.bytes();
        for (const Tile &t : s.old.tiles + s.tiles + s.soft.tiles + s.softWas.tiles) if (t.handed) ++textures;
    }
    return {{"decodes", m_decodes}, {"viewDecodes", m_viewDecodes}, {"fetches", m_fetches}, {"bytes", bytes}, {"textures", textures}, {"preloaded", m_adopted ? 1 : 0},
            {"soft", m_softShown}, {"decodesStale", m_decodesStale}, {"decodesCancelled", int(*m_decodesCancelled)}};
}

// ---- sync (render thread, GUI thread blocked) ----

// A new root means the scene graph dropped the old one and every texture with it. A tile handed over earlier is gone
// unless it still waits in m_create. A page's pixels were freed after upload, so it decodes again; a strip slab is cut
// again from the strip.
void PageSurface::texturesLost() {
    QSet<quint64> pending;
    for (const Create &c : std::as_const(m_create)) pending.insert(c.id);
    m_drop.clear();
    bool any = false;
    for (Slot &s : m_slots) {
        bool lost = false;
        letGo(s.old.tiles);
        letGo(s.softWas.tiles);
        if (!s.soft.tiles.isEmpty() && s.soft.tiles[0].handed && !pending.contains(s.soft.tiles[0].id)) { s.soft = {}; any = true; }
        for (Tile &t : s.tiles) {
            if (!t.handed || pending.contains(t.id)) continue;
            lost = true;
            t.handed = false; t.id = 0;
        }
        if (lost && !m_webtoon) { s.tiles.clear(); cancel(s); s.state = Slot::Idle; }
        any |= lost;
    }
    if (!any) return;
    m_render->waiting = true;
    QMetaObject::invokeMethod(this, [this] { plan(); update(); }, Qt::QueuedConnection);
}

QSGNode *PageSurface::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *root = static_cast<Root *>(old);
    if (!root) { texturesLost(); root = new Root(m_render); }
    QRhi *rhi = static_cast<QRhi *>(window()->rendererInterface()->getResource(window(), QSGRendererInterface::RhiResource));
    retireOld();
    QSet<quint64> dropped;
    for (quint64 id : std::as_const(m_drop)) {
        dropped.insert(id);
        auto it = root->nodes.find(id);
        // A small picture's texture is not one a slab can take.
        if (it != root->nodes.end()) { const QSize sz = it->second->texture()->textureSize(); root->give(it->second, rhi != nullptr && qint64(sz.width()) * sz.height() > kSoft * 5 / 4); root->nodes.erase(it); }
        m_render->commit.removeIf([id](const RenderSide::Commit &c) { return c.id == id; });
        QMutexLocker l(&m_render->mu);
        m_render->up.remove(id);
    }
    m_drop.clear();
    for (const Create &c : std::as_const(m_create)) {
        if (dropped.contains(c.id)) continue;   // made and evicted before this sync
        const bool alpha = c.img.format() == QImage::Format_RGBA8888_Premultiplied;
        TileNode *n = rhi ? root->take(window(), rhi, c.img.size(), alpha) : nullptr;
        if (!n) {   // no QRhi (software adaptation): Qt makes and uploads the texture itself
            n = new TileNode;
            n->setFlag(QSGNode::OwnedByParent, false);
            n->setTexture(window()->createTextureFromImage(c.img, alpha ? QQuickWindow::CreateTextureOptions() : QQuickWindow::TextureIsOpaque));
            n->setOwnsTexture(true);
            n->setFiltering(QSGTexture::Linear);
        }
        n->setSourceRect(0, c.pad, c.img.width(), c.rows);   // pixels; the padding rows stay out of the picture
        n->at.clear();   // a reused node's geometry is written again
        root->nodes[c.id] = n;
        m_render->commit.append({c.id, c.img, rhi ? n->texture()->rhiTexture() : nullptr});
    }
    m_create.clear();

    struct Show { quint64 id; QVector<Quad> quads; bool under = false; };
    QVector<Show> show;
    m_softShown = 0;
    if (!m_webtoon) {
        // Only the pages laid out: one still loading or failed shows nothing, never the page before it.
        bool all = true;
        for (const Placed &p : placed()) {
            if (!tilesUp(p.page)) all = false;
            if (!pageShown(p.page)) continue;
            const Slot &s = m_slots[p.page];
            const Tile &t = s.old.tiles.isEmpty() ? s.tiles[0] : s.old.tiles[0];
            show.append({t.id, {{p.rect, QRectF(p.part.x() * t.texW, p.part.y() * t.texH, p.part.width() * t.texW, p.part.height() * t.texH), p.turn}}});
        }
        if (all) m_render->waiting = false;
    } else {
        for (int i = 0; i < m_slots.size() && i < m_spots.size(); ++i) {
            const Slot &s = m_slots[i];
            if (!inView(i)) continue;
            if (const Slot::Old *soft = softOf(i); soft && !covered(i)) {
                show.append({soft->tiles[0].id, quadsOf(i, soft->decoded, soft->wide, soft->tiles[0]), true});
                ++m_softShown;
            }
            // A page decoding again draws what it has, laid out as the page is now.
            const bool old = !s.old.tiles.isEmpty();
            for (const Tile &t : old ? s.old.tiles : s.tiles) {
                if (!tileUp(t)) continue;
                QVector<Quad> quads = quadsOf(i, old ? s.old.decoded : s.decoded, old ? s.old.wide : s.wide, t);
                quads.removeIf([this](const Quad &q) { return q.rect.top() >= height() || q.rect.bottom() <= 0; });
                if (!quads.isEmpty()) show.append({t.id, quads});
            }
        }
    }
    QSet<quint64> shownIds;
    for (const Show &s : std::as_const(show)) shownIds.insert(s.id);
    for (auto &kv : root->nodes) if (kv.second->parent() && !shownIds.contains(kv.first)) root->removeChildNode(kv.second);
    for (const Show &s : std::as_const(show)) {
        auto it = root->nodes.find(s.id);
        if (it == root->nodes.end()) continue;
        if (!it->second->parent()) s.under ? root->prependChildNode(it->second) : root->appendChildNode(it->second);
        it->second->place(s.quads);
        it->second->setLook(rhi && !m_lookNow.vert.isEmpty() ? m_lookNow : Look{});   // no QRhi: no materials of our own
    }
    return root;
}
