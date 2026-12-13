"""Draws Reagent Run Forever's logo as 40x40 pixel art, in the same style as Windup's and Vendor Sniper's.

  python make_logo.py concepts   -> media/concepts.png, every concept side by side to choose from
  python make_logo.py <A|B|C|D>  -> media/logo.png (400x400, for CurseForge) and
                                    ReagentRunForever/Media/logo.tga (128x128, the AddOns list icon)

Concepts:
  A  a big rune stone with a gold top-up arrow circling it
  B  a rune stone with a dotted route up to a gold map pin
  C  a little pile of reagents (rune stone, candle, seed) with a gold up arrow
  D  a round badge: a rune stone inside a gold compass ring, with a map pin
"""
import math
import os
import sys

from PIL import Image, ImageDraw

G = 40
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

OUTLINE = "#14100c"
STONE = ["#2c2f45", "#474c6b", "#6c7396", "#9aa2c4"]
RUNE = ["#6a34cc", "#a66cff", "#f3e6ff"]
GOLD = ["#8a5a0c", "#d99a17", "#ffc93a", "#fff0a6"]
PIN_HOLE = "#3a2408"
WAX = ["#b8a88a", "#e8dcc0", "#fffaf0"]
FLAME = ["#e0601a", "#ffb02e", "#fff2a0"]
SEED = ["#4a2a12", "#7a4a22", "#a8703a"]
LEAF = ["#2f6a2a", "#5aa84a"]
NIGHT = ["#141a2c", "#1f2840", "#2b3756"]


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


class Canvas:
    def __init__(self):
        self.px = {}

    def put(self, shape, color_of, outline=OUTLINE):
        """shape: set of (x, y). A 1px outline goes round it, then the shape itself on top."""
        if outline:
            for x, y in shape:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    p = (x + dx, y + dy)
                    if p not in shape:
                        self.px[p] = rgb(outline)
        for x, y in shape:
            c = color_of(x, y) if callable(color_of) else color_of
            self.px[(x, y)] = rgb(c)

    def image(self):
        img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            if 0 <= x < G and 0 <= y < G:
                img.putpixel((x, y), c)
        return img


def cells():
    return ((x, y) for x in range(-2, G + 2) for y in range(-2, G + 2))


def seg_dist(x, y, a, b):
    px, py = x + 0.5, y + 0.5
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def stroke(a, b, width):
    return {(x, y) for x, y in cells() if seg_dist(x, y, a, b) <= width / 2}


def disc(cx, cy, r):
    return {(x, y) for x, y in cells() if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= r}


def ellipse(cx, cy, rx, ry):
    return {(x, y) for x, y in cells() if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1}


def ring(cx, cy, r_out, r_in, start=None, end=None):
    """A ring; with start/end (degrees, clockwise from 12 o'clock) only that part of it."""
    out = set()
    for x, y in cells():
        d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
        if r_in <= d <= r_out:
            if start is not None:
                ang = math.degrees(math.atan2(x + 0.5 - cx, -(y + 0.5 - cy))) % 360
                if not (start <= ang <= end):
                    continue
            out.add((x, y))
    return out


def rect(x0, y0, x1, y1):
    return {(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)}


def rounded(x0, y0, x1, y1, cut=2):
    """A rectangle with its corners cut off diagonally."""
    return {(x, y) for x, y in rect(x0, y0, x1, y1)
            if min(x - x0, x1 - x) + min(y - y0, y1 - y) >= cut}


def lit(cx, cy, scale, tones):
    """Shade by position: lighter toward the top left, darker toward the bottom right."""
    def tone(x, y):
        v = ((x + 0.5 - cx) + (y + 0.5 - cy)) / scale
        i = int(round((1 - v) / 2 * (len(tones) - 1)))
        return tones[max(0, min(len(tones) - 1, i))]
    return tone


# Pieces ------------------------------------------------------------------------------------------------

def rune_stone(c, x0, y0, x1, y1, cut=3, thick=1.0):
    """A rounded slate stone with a glowing violet rune on it: an arrow up over a short base, the
    teleport rune. `thick` scales the rune's strokes for bigger stones."""
    stone = rounded(x0, y0, x1, y1, cut=cut)
    c.put(stone, lit((x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) * 0.8, STONE))
    w, h = x1 - x0, y1 - y0
    mx = x0 + w / 2 + 0.5
    top, bottom = y0 + h * 0.22, y1 - h * 0.2
    head = h * 0.2
    glyph = stroke((mx, top), (mx, bottom), thick)
    glyph |= stroke((mx, top), (mx - head, top + head), thick)
    glyph |= stroke((mx, top), (mx + head, top + head), thick)
    glyph |= stroke((mx - head * 0.8, bottom), (mx + head * 0.8, bottom), thick)
    glyph &= stone
    glow = {(x + dx, y + dy) for x, y in glyph for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))} & stone
    for p in glow - glyph:
        c.px[p] = rgb(RUNE[0])
    for x, y in glyph:
        c.px[(x, y)] = rgb(RUNE[2] if y < top + head + 1 else RUNE[1])


def pin(c, cx, cy, r, length):
    """A gold map pin: a round head with a point `length` below its centre."""
    head = disc(cx, cy, r)
    point = {(x, y) for x, y in cells()
             if cy <= y + 0.5 <= cy + length and abs(x + 0.5 - cx) <= (cy + length - (y + 0.5)) * r / length * 1.1}
    shape = head | point
    c.put(shape, lit(cx, cy + 2, r * 1.6, GOLD))
    for x, y in shape:
        if math.hypot(x + 0.5 - (cx - r * 0.4), y + 0.5 - (cy - r * 0.4)) < 1.2:
            c.px[(x, y)] = rgb(GOLD[3])
    hx, hy = int(cx - 0.5), int(cy - 0.5)
    for p in rect(hx, hy, hx + 1, hy + 1):
        c.px[p] = rgb(PIN_HOLE)


def dots(c, points):
    """A dotted route: 2x2 gold dots at each point."""
    for x, y in points:
        c.put(rect(x, y, x + 1, y + 1), lambda px, py, x=x, y=y: GOLD[3] if (px, py) == (x, y) else GOLD[2])


def curve(a, ctrl, b, n):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        x = (1 - t) ** 2 * a[0] + 2 * (1 - t) * t * ctrl[0] + t ** 2 * b[0]
        y = (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * ctrl[1] + t ** 2 * b[1]
        pts.append((int(x), int(y)))
    return pts


def circle_arrow(c, cx, cy, r, width, start, end):
    """A gold arc from `start` to `end` degrees (clockwise from 12 o'clock) with an arrowhead at
    the end, pointing clockwise: the top-up arrow."""
    arc = ring(cx, cy, r + width / 2, r - width / 2, start, end)
    c.put(arc, lit(cx, cy, r * 1.4, GOLD[1:]))
    a = math.radians(end)
    ex, ey = cx + r * math.sin(a), cy - r * math.cos(a)        # the arc's end
    tx, ty = math.cos(a), math.sin(a)                           # the way the arc is going there
    nx, ny = math.sin(a), -math.cos(a)                          # outward
    size = width * 1.6
    tip = (ex + tx * size * 1.2, ey + ty * size * 1.2)
    left = (ex + nx * size, ey + ny * size)
    right = (ex - nx * size, ey - ny * size)

    def inside(px, py):
        def side(p, q):
            return (q[0] - p[0]) * (py - p[1]) - (q[1] - p[1]) * (px - p[0])
        s1, s2, s3 = side(left, tip), side(tip, right), side(right, left)
        return (s1 >= 0 and s2 >= 0 and s3 >= 0) or (s1 <= 0 and s2 <= 0 and s3 <= 0)
    head = {(x, y) for x, y in cells() if inside(x + 0.5, y + 0.5)}
    c.put(head, lit(ex, ey, size * 1.5, GOLD[1:]))


def candle(c, x0, y0, x1, y1):
    body = rect(x0, y0, x1, y1)
    c.put(body, lambda x, y: WAX[2] if x == x0 else (WAX[0] if x == x1 else WAX[1]))
    mx = (x0 + x1) // 2
    c.put({(mx, y0 - 1)}, OUTLINE, outline=None)  # wick
    flame = {(mx, y0 - 2), (mx, y0 - 3), (mx, y0 - 4), (mx - 1, y0 - 3), (mx + 1, y0 - 3), (mx, y0 - 5)}
    c.put(flame, lambda x, y: FLAME[2] if y >= y0 - 3 and x == mx else (FLAME[1] if y >= y0 - 4 else FLAME[0]))


def seed(c, cx, cy):
    body = ellipse(cx, cy, 3.6, 4.6)
    c.put(body, lit(cx, cy, 5, SEED))
    leaf = {(int(cx), int(cy - 5)), (int(cx) + 1, int(cy - 6)), (int(cx) + 2, int(cy - 6)), (int(cx) + 1, int(cy - 5))}
    c.put(leaf, lambda x, y: LEAF[1] if y == int(cy - 6) else LEAF[0])


def up_arrow(c, cx, top, bottom, width):
    shaft = stroke((cx, top + width * 1.6), (cx, bottom), width)
    head = {(x, y) for x, y in cells()
            if top <= y + 0.5 <= top + width * 2.2 and abs(x + 0.5 - cx) <= (y + 0.5 - top) * 1.0}
    c.put(shaft | head, lit(cx, (top + bottom) / 2, (bottom - top) * 0.6, GOLD[1:]))


# Concepts ----------------------------------------------------------------------------------------------

def concept_a():
    """A big rune stone with a gold top-up arrow circling it."""
    c = Canvas()
    circle_arrow(c, 20, 20, 15.5, 3.0, 40, 310)
    rune_stone(c, 10, 9, 29, 30, cut=4, thick=2.0)
    return c.image()


def concept_b():
    """A rune stone with a dotted route up to a gold map pin."""
    c = Canvas()
    dots(c, curve((19, 30), (31, 33), (30, 20), 4))
    rune_stone(c, 2, 13, 19, 37, cut=4, thick=1.8)
    pin(c, 30.0, 9.0, 6.0, 11)
    return c.image()


def concept_c():
    """A little pile of reagents with a gold up arrow: topping up."""
    c = Canvas()
    candle(c, 22, 18, 26, 32)
    seed(c, 31.5, 31.5)
    rune_stone(c, 3, 16, 20, 36, cut=4, thick=1.8)
    up_arrow(c, 32.5, 2, 18, 3.0)
    return c.image()


def concept_d():
    """A round badge: a rune stone inside a gold compass ring, with a map pin over the edge."""
    c = Canvas()
    c.put(disc(20, 20, 17.5), lit(20, 20, 24, NIGHT[::-1]))
    c.put(ring(20, 20, 19.5, 16.5), lit(20, 20, 26, GOLD), outline=OUTLINE)
    for ang in (0, 90, 180, 270):  # compass ticks on the ring
        a = math.radians(ang)
        x, y = 20 + 18 * math.sin(a), 20 - 18 * math.cos(a)
        c.px[(int(x), int(y))] = rgb(GOLD[3])
    rune_stone(c, 11, 10, 27, 30, cut=4, thick=1.8)
    pin(c, 31.5, 9.5, 5.0, 9)
    return c.image()


CONCEPTS = {"A": concept_a, "B": concept_b, "C": concept_c, "D": concept_d}


def concepts_sheet():
    big = 240
    sheet = Image.new("RGBA", (len(CONCEPTS) * (big + 40) + 20, big + 90), (236, 232, 224, 255))
    draw = ImageDraw.Draw(sheet)
    for i, (key, make) in enumerate(CONCEPTS.items()):
        x = 20 + i * (big + 40)
        art = make()
        sheet.alpha_composite(art.resize((big, big), Image.NEAREST), (x, 20))
        # how it looks small, as in the AddOns list and in CurseForge's search results
        sheet.alpha_composite(art.resize((40, 40), Image.NEAREST), (x, big + 30))
        draw.text((x + 60, big + 40), key, fill=(20, 16, 12, 255))
    out = os.path.join(ROOT, "media", "concepts.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("saved", out)


def final(key):
    art = CONCEPTS[key]()
    out = os.path.join(ROOT, "media", "logo.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    art.resize((400, 400), Image.NEAREST).save(out)
    print("saved", out)
    # The AddOns list icon: the 40px art at exactly 3x (120px) in the middle of a 128x128 texture
    # (a power of two, as the game needs), so the pixels stay crisp. Uncompressed 32-bit TGA.
    game = os.path.join(ROOT, "ReagentRunForever", "Media", "logo.tga")
    os.makedirs(os.path.dirname(game), exist_ok=True)
    tile = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    tile.alpha_composite(art.resize((120, 120), Image.NEAREST), (4, 4))
    tile.save(game, compression=None)
    print("saved", game)


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "concepts"
    if arg == "concepts":
        concepts_sheet()
    else:
        final(arg.upper())
