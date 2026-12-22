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
    // look.vert's uniform block (std140): matrix, opacity, sat, invert, gain, tint (vec4, at 80), mode.
    bool updateUniformData(RenderState &state, QSGMaterial *m, QSGMaterial *) override {
        char *buf = state.uniformData()->data();
        if (state.isMatrixDirty()) { const QMatrix4x4 mx = state.combinedMatrix(); memcpy(buf, mx.constData(), 64); }
        const Look &l = static_cast<LookMaterial *>(m)->look;
        const float opacity = state.opacity();
        const float head[4] = {opacity, l.sat, l.invert, l.gain}, tail[5] = {l.r, l.g, l.b, l.a, l.mode};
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

// A tile's node: Qt's texture node, with the look and the pager's quarter turn.
struct TileNode : QSGSimpleTextureNode {
    std::unique_ptr<LookMaterial> mat;
    QSGMaterial *plain = nullptr, *opaque = nullptr;
    QRectF at, src;
    int turn = 0;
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

    // rect: where it draws; source: texture pixels; quarter: 90 clockwise, -90 the other way, 0 upright.
    void place(const QRectF &rect, const QRectF &source, int quarter) {
        if (!quarter && !direct) { setRect(rect); setSourceRect(source); return; }
        if (direct && rect == at && source == src && quarter == turn) return;
        direct = true; at = rect; src = source; turn = quarter;
        const QSizeF s = texture()->textureSize();
        const QRectF sub = texture()->normalizedTextureSubRect();
        const QRectF n(sub.x() + source.x() / s.width() * sub.width(), sub.y() + source.y() / s.height() * sub.height(),
                       source.width() / s.width() * sub.width(), source.height() / s.height() * sub.height());
        QSGGeometry::updateTexturedRectGeometry(geometry(), rect, n);
        if (quarter) {
            // The strip's corners: top left, bottom left, top right, bottom right. Each takes the texture corner that
            // lands there when the page turns.
            QSGGeometry::TexturedPoint2D *v = geometry()->vertexDataAsTexturedPoint2D();
            const QPointF tl(v[0].tx, v[0].ty), bl(v[1].tx, v[1].ty), tr(v[2].tx, v[2].ty), br(v[3].tx, v[3].ty);
            const QPointF to[4] = {quarter > 0 ? bl : tr, quarter > 0 ? br : tl, quarter > 0 ? tl : br, quarter > 0 ? tr : bl};
            for (int i = 0; i < 4; ++i) { v[i].tx = float(to[i].x()); v[i].ty = float(to[i].y()); }
        }
        markDirty(DirtyGeometry);
    }
};
