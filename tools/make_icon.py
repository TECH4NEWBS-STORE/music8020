# Music8020 launcher icon in the stock Sailfish OS style (see Messages / Media player):
# a circle with one square corner, soft diagonal gradient, pale inner disc and a
# muted, flat glyph (beamed music notes). Drawn large and scaled down for smooth edges.
import os
import sys
from PIL import Image, ImageDraw, ImageChops

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
S = 1032            # 86 * 12
K = S / 86.0        # template units -> pixels

OUTER_TL = (255, 150, 112)  # coral, top-left
OUTER_BR = (196, 52, 138)   # magenta, bottom-right
INNER_TL = (255, 240, 236)
INNER_BR = (248, 214, 226)
GLYPH = (112, 46, 92)       # muted plum, flat like the stock glyphs


def gradient(size, c0, c1):
    """Diagonal gradient from top-left (c0) to bottom-right (c1)."""
    w, h = size
    g = Image.new("RGB", (w, h))
    px = g.load()
    for y in range(h):
        for x in range(w):
            t = (x + y) / float(w + h - 2)
            px[x, y] = tuple(int(c0[i] + (c1[i] - c0[i]) * t) for i in range(3))
    return g


def shape_mask():
    """Circle with the top-right corner left square."""
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    d.ellipse([0, 0, S - 1, S - 1], fill=255)
    d.rounded_rectangle([S // 2, 0, S - 1, S // 2], radius=int(3 * K), fill=255)
    d.rectangle([S // 2, int(3 * K), S - 1, S // 2], fill=255)
    d.rectangle([S // 2, 0, S - int(3 * K), S // 2], fill=255)
    return m


def main():
    small = 258  # gradients are computed small and scaled up (fast, still smooth)
    outer = gradient((small, small), OUTER_TL, OUTER_BR).resize((S, S), Image.BICUBIC)
    icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    icon.paste(outer, (0, 0), shape_mask())

    # pale inner disc, like the stock icons' inner faces
    r = int(33 * K)
    cx, cy = S // 2, S // 2
    inner = gradient((small, small), INNER_TL, INNER_BR).resize((2 * r, 2 * r), Image.BICUBIC)
    dm = Image.new("L", (2 * r, 2 * r), 0)
    ImageDraw.Draw(dm).ellipse([0, 0, 2 * r - 1, 2 * r - 1], fill=255)
    icon.paste(inner, (cx - r, cy - r), dm)

    glyph = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(glyph)
    u = K * 0.95  # glyph unit
    # two beamed eighth notes, centred on the disc
    stem_w = 3.2 * u
    lx, rx = cx - 1.5 * u, cx + 19.5 * u          # right edges of the two stems
    top_l, top_r = cy - 19 * u, cy - 24 * u       # stem tops (beam slants up to the right)
    bot = cy + 11 * u                              # stem bottoms (note heads sit here)
    d.rectangle([lx - stem_w, top_l, lx, bot], fill=GLYPH)
    d.rectangle([rx - stem_w, top_r, rx, bot - 4 * u], fill=GLYPH)
    # slanted beam (thick parallelogram)
    bh = 6.5 * u
    d.polygon([(lx - stem_w, top_l), (rx, top_r), (rx, top_r + bh), (lx - stem_w, top_l + bh)], fill=GLYPH)
    # oval note heads, tilted like printed notation (draw big, rotate, paste)
    def head(cx_h, cy_h):
        hw, hh = 18 * u, 12.5 * u
        hi = Image.new("L", (int(hw * 1.6), int(hw * 1.6)), 0)
        hd = ImageDraw.Draw(hi)
        ox, oy = (hi.size[0] - hw) / 2, (hi.size[1] - hh) / 2
        hd.ellipse([ox, oy, ox + hw, oy + hh], fill=255)
        hi = hi.rotate(24, resample=Image.BICUBIC)
        col = Image.new("RGBA", hi.size, GLYPH + (255,))
        glyph.paste(col, (int(cx_h - hi.size[0] / 2), int(cy_h - hi.size[1] / 2)), hi)
    head(lx - 7.5 * u, bot + 1 * u)
    head(rx - 7.5 * u, bot - 3 * u)

    # centre the glyph on the disc by its measured bounding box (optical centre)
    ga = glyph.split()[3]
    x0, y0, x1, y1 = ga.getbbox()
    # The beam and right stem make the notes look right-heavy when centred by the box alone,
    # so pull the glyph left, about two thirds of the way to its ink centre of mass.
    hist = bytearray(ga.resize((S, 1), Image.BOX).tobytes())
    ink_cx = sum(i * v for i, v in enumerate(hist)) / float(sum(hist))
    box_cx = (x0 + x1) / 2.0
    dx = int(round(cx - (box_cx + 0.65 * (ink_cx - box_cx))))
    dy = int(round(cy - (y0 + y1) / 2.0))
    print("glyph bbox", (x0, y0, x1, y1), "shift", (dx, dy))
    icon.alpha_composite(glyph, (dx, dy)) if dx >= 0 and dy >= 0 else None
    if dx < 0 or dy < 0:
        shifted = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        shifted.paste(glyph, (dx, dy), glyph)
        icon.alpha_composite(shifted)

    # keep everything inside the outer shape
    alpha = ImageChops.multiply(icon.split()[3], shape_mask())
    icon.putalpha(alpha)

    os.makedirs(os.path.join(OUT, "icons"), exist_ok=True)
    for size in (86, 108, 128, 172, 256):
        icon.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "icons", "%d.png" % size))
    icon.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "logo-preview.png"))
    print("icons written to", os.path.join(OUT, "icons"))


if __name__ == "__main__":
    main()
