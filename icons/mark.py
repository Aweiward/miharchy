#!/usr/bin/env python3
"""mark.py: build the Miharchy mark. Run it from a dev checkout only: it writes the SVGs in icons/.

The mark is an M with a red slash, measured on the approved brand sheet. Units are the
sheet's pixels, with the M's top-left corner at the origin: the M is 270 wide; its
diagonals run 1.3 across per 1 down and are 90 across; each leg is 59 wide; the slash is a
triangle whose top edge runs parallel to the M's right diagonal and whose tip overhangs the
M's right edge; every gap between the slash and the M is 18.

It writes flat polygons (no mask, clipPath or transform), so QtSvg, QML PathSvg and
browsers draw them alike, and it prints the symbolic mark's m and slash paths for the
files that embed them: plugin/MiharchyIcon.qml, window/ReadingCard.qml and the hero in
site/index.html.
"""
import math, os

W, K, T, LEG, GAP = 270, 1.3, 90, 59, 18
H = (W + T) / K  # the M's height
SLASH_C = W + T + GAP * math.hypot(1, K)  # the slash's top edge: x + K*y = SLASH_C
TIP_Y, TAIL_Y, BEND = 80, 259.5, (146, (W + T - LEG) / K)
TIP, TAIL = (SLASH_C - K * TIP_Y, TIP_Y), (SLASH_C - K * TAIL_Y, TAIL_Y)


def right_leg():
    # The leg's top edge runs parallel to the slash's lower edge, GAP below it.
    dx, dy = BEND[0] - TIP[0], BEND[1] - TIP[1]
    n = math.hypot(dx, dy)
    ox, oy = TIP[0] + GAP * dy / n, TIP[1] - GAP * dx / n
    top = lambda x: oy + (x - ox) * dy / dx
    bottom = lambda x: (W + T + W - LEG - x) / K
    return [(W, top(W)), (W, bottom(W)), (W - LEG, bottom(W - LEG)), (W - LEG, top(W - LEG))]


M = [
    [(0, 0), (W / 2, W / 2 / K), (W, 0), (W, T / K), (W / 2, (W / 2 + T) / K),
     (LEG, (LEG + T) / K), (LEG, (W + T - LEG) / K), (0, H)],
    right_leg(),
]
SLASH = [[TIP, BEND, TAIL]]
MARK_W = TIP[0]  # the tip is the mark's right edge

# The wordmark, in the same units: cap height 84, stroke 17.5, outer corners round 22.
R = "A22 22 0 0 1"
LETTERS = [  # (x, path in letter coordinates)
    (0, "M0 0H17.5L46 35.6L74.5 0H92V84H74.5V28L46 63.6L17.5 28V84H0Z"),
    (105, "M0 0H17.5V84H0Z"),
    (135, "M0 0H17.5V36H64.5V0H82V84H64.5V53.5H17.5V84H0Z"),
    (231, f"M0 84V22{R} 22 0H60{R} 82 22V84H64.5V53.5H17.5V84ZM17.5 17.5V36H64.5V17.5Z"),
    (327, f"M0 0H59{R} 81 22V36A17.5 17.5 0 0 1 63.5 53.5H60L85 84H62L37.5 53.5H17.5V84H0ZM17.5 17.5V36H63.5V17.5Z"),
    (421, f"M81 0V17.5H17.5V66.5H81V84H22{R} 0 62V22{R} 22 0Z"),
    (516, "M0 0H17.5V36H64.5V0H82V84H64.5V53.5H17.5V84H0Z"),
    (607, "M0 0H21L45.5 33.6L70 0H91L54.25 50.3V84H36.75V50.3Z"),
]
WORD_W, WORD_H = 698, 84

NIGHT, LIGHT, RED = "#111216", "#F4F4F6", "#E53935"


def d(polys, s, x0, y0):
    return "".join("M" + "L".join(f"{x0 + x * s:.2f} {y0 + y * s:.2f}" for x, y in p) + "Z" for p in polys)


def symbol_fit():
    """The mark alone on the 48 x 48 grid, 1 in from the sides and centered."""
    s = 46 / MARK_W
    return s, 1, (48 - H * s) / 2


def tile_icon():
    # The tile is 448 on the sheet, with a round of 90 and a 7-wide outline; the M sits at its center.
    s = 48 / 448
    x0, y0 = (48 - W * s) / 2, (48 - H * s) / 2
    o = 7 * s
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">\n'
            f'  <rect x="{o / 2:.3f}" y="{o / 2:.3f}" width="{48 - o:.3f}" height="{48 - o:.3f}" '
            f'rx="{(90 - 3.5) * s:.2f}" fill="{NIGHT}" stroke="{LIGHT}" stroke-width="{o:.2f}"/>\n'
            f'  <path id="m" fill="{LIGHT}" d="{d(M, s, x0, y0)}"/>\n'
            f'  <path id="slash" fill="{RED}" d="{d(SLASH, s, x0, y0)}"/>\n</svg>\n')


def symbolic():
    s, x0, y0 = symbol_fit()
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="currentColor">\n'
            f'  <path id="m" d="{d(M, s, x0, y0)}"/>\n'
            f'  <path id="slash" d="{d(SLASH, s, x0, y0)}"/>\n</svg>\n')


def wordmark(fg, slash):
    # The lockup on the sheet: the M at 0.645 of its icon size, the text 235 from the M's
    # left edge, both centered on one line.
    s, h = 0.645, 179
    y0 = (h - H * s) / 2
    word = "".join(f'<path transform="translate({235 + x} {(h - WORD_H) / 2})" d="{p}"/>' for x, p in LETTERS)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {235 + WORD_W} {h}" '
            f'width="{235 + WORD_W}" height="{h}" role="img" aria-label="Miharchy">\n'
            f'  <path fill="{fg}" d="{d(M, s, 0, y0)}"/>\n'
            f'  <path fill="{slash}" d="{d(SLASH, s, 0, y0)}"/>\n'
            f'  <g fill="{fg}">{word}</g>\n</svg>\n')


FILES = {
    "miharchy.svg": tile_icon,
    "miharchy-symbolic.svg": symbolic,
    "miharchy-wordmark-on-dark.svg": lambda: wordmark(LIGHT, RED),
    "miharchy-wordmark-on-light.svg": lambda: wordmark(NIGHT, NIGHT),
}


def inside(p, poly):
    hit = False
    for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
        if (ay > p[1]) != (by > p[1]) and p[0] < ax + (p[1] - ay) * (bx - ax) / (by - ay):
            hit = not hit
    return hit


def crosses(p, q):  # do the edges of two polygons cross?
    side = lambda a, b, c: (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    edges = lambda poly: list(zip(poly, poly[1:] + poly[:1]))
    return any(side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0
               for a, b in edges(p) for c, d in edges(q))


def gap(p, a, b):  # distance from p to the line through a and b
    return abs((b[0] - a[0]) * (a[1] - p[1]) - (a[0] - p[0]) * (b[1] - a[1])) / math.dist(a, b)


if __name__ == "__main__":
    for poly in M:  # the check: the slash never touches the M and sits GAP off its edges
        assert not any(inside(p, poly) for p in SLASH[0]), "the slash overlaps the M"
        assert not any(inside(p, SLASH[0]) for p in poly), "the M overlaps the slash"
        assert not crosses(poly, SLASH[0]), "an edge of the slash crosses the M"
    assert abs(gap(M[0][3], TIP, TAIL) - GAP) < 0.01, "the slash is off the M's right diagonal"
    assert abs(gap(M[1][0], TIP, BEND) - GAP) < 0.01, "the slash is off the right leg"
    assert TIP[0] > W, "the slash tip must overhang the M"
    here = os.path.dirname(os.path.abspath(__file__))
    for name, make in FILES.items():
        with open(os.path.join(here, name), "w") as f:
            f.write(make())
    s, x0, y0 = symbol_fit()
    print(f"m: {d(M, s, x0, y0)}\nslash: {d(SLASH, s, x0, y0)}")
