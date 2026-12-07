// scan_parity <w> <h> < rgba: scan::analyze's answer as JSON, in Scan.analyze's shape.
// scan_parity --jpeg <file>: the page as the scan reads it (turbojpeg at the DCT scale that puts its long side at
// 256), "<w> <h>" on stderr, RGBA on stdout.
#include "scan.h"
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <turbojpeg.h>
#include <vector>

static void box(const std::optional<scan::Box> &b) {
    if (b) printf("{\"x\":%.17g,\"y\":%.17g,\"width\":%.17g,\"height\":%.17g}", b->x, b->y, b->width, b->height); else printf("null");
}
static void lv(const std::optional<scan::Levels> &l) {
    if (l) printf("{\"black\":%d,\"white\":%d}", l->black, l->white); else printf("null");
}

int main(int argc, char **argv) {
    if (argc == 3 && !strcmp(argv[1], "--jpeg")) {
        std::ifstream f(argv[2], std::ios::binary);
        std::vector<unsigned char> b((std::istreambuf_iterator<char>(f)), {});
        tjhandle h = tj3Init(TJINIT_DECOMPRESS);
        if (tj3DecompressHeader(h, b.data(), b.size())) return 1;
        const int w = tj3Get(h, TJPARAM_JPEGWIDTH), ht = tj3Get(h, TJPARAM_JPEGHEIGHT);
        int n = 0; tjscalingfactor *sf = tj3GetScalingFactors(&n), best{1, 1};
        for (int i = 0; i < n; i++) if (sf[i].num * 8 == sf[i].denom) best = sf[i];
        tj3SetScalingFactor(h, best);
        const int sw = TJSCALED(w, best), sh = TJSCALED(ht, best);
        std::vector<unsigned char> px(size_t(sw) * sh * 4);
        if (tj3Decompress8(h, b.data(), b.size(), px.data(), sw * 4, TJPF_RGBA)) return 1;
        fprintf(stderr, "%d %d\n", sw, sh);
        fwrite(px.data(), 1, px.size(), stdout);
        return 0;
    }
    const int w = atoi(argv[1]), h = atoi(argv[2]);
    std::vector<uint8_t> px(size_t(w) * h * 4);
    if (fread(px.data(), 1, px.size(), stdin) != px.size()) return 1;
    const scan::Result r = scan::analyze(px.data(), w, h, w * 4);
    const auto halves = [&](bool levels) {
        if (!r.halves[0]) { printf("null"); return; }
        printf("[");
        for (int i = 0; i < 2; i++) { if (i) printf(","); if (levels) lv(r.halves[i]->levels); else box(r.halves[i]->box); }
        printf("]");
    };
    printf("{\"width\":%d,\"height\":%d,\"page\":", w, h); box(r.page.box);
    printf(",\"strip\":"); box(r.strip.box);
    printf(",\"halves\":"); halves(false);
    printf(",\"levels\":{\"page\":"); lv(r.page.levels);
    printf(",\"strip\":"); lv(r.strip.levels);
    printf(",\"halves\":"); halves(true);
    printf("}}\n");
}
