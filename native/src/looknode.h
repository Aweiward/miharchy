#pragma once
#include <QMatrix4x4>
#include <QSGMaterial>
#include <QSGMaterialShader>
#include <QSGSimpleTextureNode>
#include <QSGTexture>
#include <cstring>
#include <memory>
#include <utility>

// The reader's color look on the surface's pages: look.frag, the file the QML page view runs, as the tile's material,
// so it costs no extra texture. Off, a node keeps Qt's own texture materials.
struct Look {
    float sat = 1, invert = 0, gain = 1, r = 0, g = 0, b = 0, a = 0, mode = 0;
    bool on = false;
    QString vert, frag;   // the compiled shader files
    bool operator==(const Look &o) const { return on == o.on && sat == o.sat && invert == o.invert && gain == o.gain && r == o.r && g == o.g && b == o.b && a == o.a && mode == o.mode; }
};

struct LookMaterial : QSGMaterial {
    Look look;
    QSGTexture *tex = nullptr;
    QSGMaterialType *type() const override { static QSGMaterialType t; return &t; }
    QSGMaterialShader *createShader(QSGRendererInterface::RenderMode) const override;
    // Each node samples its own page: never merge two into one draw.
    int compare(const QSGMaterial *o) const override { return this == o ? 0 : this < o ? -1 : 1; }
};

struct LookShader : QSGMaterialShader {
    LookShader(const QString &vert, const QString &frag) {
        setShaderFileName(VertexStage, vert);
        setShaderFileName(FragmentStage, frag);
    }
    // look.vert's uniform block (std140): matrix, opacity, sat, invert, gain, tint (vec4, at 80), mode, then the wide
    // operation and the levels, which the decode has done already: none.
    bool updateUniformData(RenderState &state, QSGMaterial *m, QSGMaterial *) override {
        char *buf = state.uniformData()->data();
        if (state.isMatrixDirty()) { const QMatrix4x4 mx = state.combinedMatrix(); memcpy(buf, mx.constData(), 64); }
        const Look &l = static_cast<LookMaterial *>(m)->look;
        const float opacity = state.opacity();
        const float head[4] = {opacity, l.sat, l.invert, l.gain}, tail[8] = {l.r, l.g, l.b, l.a, l.mode, 0, 1, 0};
        memcpy(buf + 64, head, sizeof head);
        memcpy(buf + 80, tail, sizeof tail);
        return true;
    }
    void updateSampledImage(RenderState &state, int, QSGTexture **texture, QSGMaterial *m, QSGMaterial *) override {
        QSGTexture *t = static_cast<LookMaterial *>(m)->tex;
        t->setFiltering(QSGTexture::Linear);
        t->commitTextureOperations(state.rhi(), state.resourceUpdateBatch());
        *texture = t;
    }
};

inline QSGMaterialShader *LookMaterial::createShader(QSGRendererInterface::RenderMode) const { return new LookShader(look.vert, look.frag); }

// One rectangle a tile draws. rect: where; src: texture pixels; turn: 90 clockwise, -90 the other way, 180, 0 upright.
struct Quad {
    QRectF rect, src;
    int turn = 0;
    bool operator==(const Quad &o) const { return rect == o.rect && src == o.src && turn == o.turn; }
};

// A tile's node: Qt's texture node, with the look, the pager's quarter turn, and more than one rectangle.
struct TileNode : QSGSimpleTextureNode {
    std::unique_ptr<LookMaterial> mat;
    QSGMaterial *plain = nullptr, *opaque = nullptr;
    QVector<Quad> at;
    bool direct = false;   // the geometry was written here: Qt's cached rect no longer says what it holds

    ~TileNode() override { setLook(Look{}); }

    void setLook(const Look &l) {
        if (!l.on) {
            if (plain) { setMaterial(plain); setOpaqueMaterial(opaque); plain = opaque = nullptr; }
            return;
        }
        if (!mat) mat = std::make_unique<LookMaterial>();
        const bool changed = !(mat->look == l) || mat->tex != texture();
        mat->look = l;
        mat->tex = texture();
        mat->setFlag(QSGMaterial::Blending, texture()->hasAlphaChannel());
        if (!plain) {
            plain = material(); opaque = opaqueMaterial();
            setOpaqueMaterial(nullptr);
            setMaterial(mat.get());
        } else if (changed) markDirty(DirtyMaterial);
    }

    void place(const QVector<Quad> &quads) {
        if (quads.size() == 1 && !quads[0].turn && !direct) { setRect(quads[0].rect); setSourceRect(quads[0].src); return; }
        if (direct && quads == at) return;
        direct = true; at = quads;
        const QSizeF s = texture()->textureSize();
        const QRectF sub = texture()->normalizedTextureSubRect();
        const int n = int(quads.size());
        geometry()->allocate(6 * n - 2);   // one triangle strip: two repeated corners join a rectangle to the next
        QSGGeometry::TexturedPoint2D *v = geometry()->vertexDataAsTexturedPoint2D();
        for (int k = 0; k < n; ++k, v += 6) {
            const Quad &q = quads[k];
            const QPointF uv(sub.x() + q.src.x() / s.width() * sub.width(), sub.y() + q.src.y() / s.height() * sub.height());
            const QPointF wh(q.src.width() / s.width() * sub.width(), q.src.height() / s.height() * sub.height());
            // The strip's corners: top left, bottom left, top right, bottom right. Each takes the texture corner that
            // lands there when the page turns.
            static const int corner[4][4] = {{0, 1, 2, 3}, {1, 3, 0, 2}, {3, 2, 1, 0}, {2, 0, 3, 1}};
            const int *c = corner[((q.turn / 90) % 4 + 4) % 4];
            for (int i = 0; i < 4; ++i)
                v[i].set(float(i & 2 ? q.rect.right() : q.rect.left()), float(i & 1 ? q.rect.bottom() : q.rect.top()),
                         float(uv.x() + (c[i] & 2 ? wh.x() : 0)), float(uv.y() + (c[i] & 1 ? wh.y() : 0)));
            if (k) { v[-2] = v[-3]; v[-1] = v[0]; }
        }
        markDirty(DirtyGeometry);
    }
};
