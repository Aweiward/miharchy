#pragma once
// Crop borders and Auto levels: window/Scan.js, line for line, on the same 256 px picture of the page, so the
// surface crops and levels a page as the QML path does. tests/scan-parity.sh holds the two to the same answers.
#include <cmath>
#include <cstdint>
#include <optional>
#include <vector>

namespace scan {

constexpr double kMaxSide = 0.25, kMinKept = 0.6, kNoise = 0.05, kClip = 0.005;
constexpr int kWhite = 220, kBlack = 35, kNarrow = 204, kFlat = 64;

struct Rect { int x0, y0, x1, y1; };
struct Box { double x, y, width, height; };          // fractions of the page
struct Levels { int black, white; };
struct Part { std::optional<Box> box; std::optional<Levels> levels; };
struct Result { int width, height; Part page, strip; std::optional<Part> halves[2]; };

inline int kind(uint8_t v) { return v >= kWhite ? 1 : v <= kBlack ? 2 : 0; }

inline int depth(const std::vector<uint8_t> &luma, int w, Rect r, bool horizontal, int step) {
    const int lines = horizontal ? r.y1 - r.y0 : r.x1 - r.x0;
    const int across = horizontal ? r.x1 - r.x0 : r.y1 - r.y0;
    const int cap = int(std::floor(lines * kMaxSide));
    int color = -1;
    for (int d = 0; d < cap; d++) {
        const int line = step > 0 ? (horizontal ? r.y0 : r.x0) + d : (horizontal ? r.y1 : r.x1) - 1 - d;
        int count[3] = {0, 0, 0};
        for (int a = 0; a < across; a++) {
            const int x = horizontal ? r.x0 + a : line, y = horizontal ? line : r.y0 + a;
            count[kind(luma[size_t(y) * w + x])]++;
        }
        if (color < 0) color = count[1] >= count[2] ? 1 : 2;
        if (across - count[color] > across * kNoise) return d;
    }
    return cap;
}

inline std::optional<Rect> crop(const std::vector<uint8_t> &luma, int w, Rect r, bool sidesOnly) {
    const int x0 = r.x0 + depth(luma, w, r, false, 1);
    const int x1 = r.x1 - depth(luma, w, r, false, -1);
    const Rect inner{x0, r.y0, x1, r.y1};
    const int y0 = sidesOnly ? r.y0 : r.y0 + depth(luma, w, inner, true, 1);
    const int y1 = sidesOnly ? r.y1 : r.y1 - depth(luma, w, inner, true, -1);
    const double kept = double(x1 - x0) * (y1 - y0) / (double(r.x1 - r.x0) * (r.y1 - r.y0));
    if (kept == 1 || kept < kMinKept) return std::nullopt;
    return Rect{x0, y0, x1, y1};
}

inline std::optional<Levels> levels(const std::vector<uint8_t> &luma, int w, Rect r) {
    uint32_t hist[256] = {};
    for (int y = r.y0; y < r.y1; y++) for (int x = r.x0; x < r.x1; x++) hist[luma[size_t(y) * w + x]]++;
    const double clip = double(r.x1 - r.x0) * (r.y1 - r.y0) * kClip;
    int black = 0, white = 255;
    double s = 0;
    while (s + hist[black] <= clip) s += hist[black++];
    for (s = 0; s + hist[white] <= clip;) s += hist[white--];
    if (white - black > kNarrow || white - black < kFlat) return std::nullopt;
    return Levels{black, white};
}

// rgba: width x height pixels, 4 bytes each, rows bpl bytes apart.
inline Result analyze(const uint8_t *rgba, int width, int height, int bpl) {
    std::vector<uint8_t> luma(size_t(width) * height);
    for (int y = 0; y < height; y++)
        for (int x = 0; x < width; x++) {
            const uint8_t *p = rgba + size_t(y) * bpl + size_t(x) * 4;
            luma[size_t(y) * width + x] = uint8_t((p[0] * 299 + p[1] * 587 + p[2] * 114) / 1000);
        }
    const auto share = [&](std::optional<Rect> c) -> std::optional<Box> {
        if (!c) return std::nullopt;
        return Box{double(c->x0) / width, double(c->y0) / height, double(c->x1 - c->x0) / width, double(c->y1 - c->y0) / height};
    };
    const auto part = [&](Rect r, bool sidesOnly) {
        const std::optional<Rect> c = crop(luma, width, r, sidesOnly);
        return Part{share(c), levels(luma, width, c ? *c : r)};
    };
    const Rect all{0, 0, width, height};
    Result out{width, height, part(all, false), part(all, true), {}};
    if (width > height) {
        const int mid = width / 2;
        out.halves[0] = part(Rect{0, 0, mid, height}, false);
        out.halves[1] = part(Rect{mid, 0, width, height}, false);
    }
    return out;
}

}   // namespace scan
