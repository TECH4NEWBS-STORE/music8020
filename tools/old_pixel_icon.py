# Sub8020 icon: 32x32 pixel art, scaled with nearest-neighbour for crisp 8-bit edges.
import sys
from PIL import Image
out = sys.argv[1]
N = 32
BEIGE = (214, 202, 168); BEIGE_HI = (232, 223, 196); BEIGE_SH = (163, 148, 110); BROWN = (92, 74, 52)
SCR = (53, 40, 121); SCR_BORDER = (108, 94, 181); WHITE = (245, 245, 235)
RED = (200, 40, 45); BLUE = (40, 90, 200); CLEAR = (0, 0, 0, 0)
img = Image.new("RGBA", (N, N), CLEAR)
px = img.load()
def rect(x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            px[x, y] = c if len(c) == 4 else c + (255,)
# body with stepped (pixel) rounded corners + bevel
rect(1, 1, 30, 30, BROWN)
rect(2, 2, 29, 29, BEIGE)
rect(2, 2, 29, 2, BEIGE_HI); rect(2, 2, 2, 29, BEIGE_HI)
rect(3, 29, 29, 29, BEIGE_SH); rect(29, 3, 29, 29, BEIGE_SH)
for (x, y) in [(1, 1), (30, 1), (1, 30), (30, 30)]:
    px[x, y] = CLEAR
for (x, y) in [(2, 2), (29, 2), (2, 29), (29, 29)]:
    px[x, y] = BROWN + (255,)
# C64-style screen
rect(5, 5, 26, 20, SCR_BORDER)
rect(7, 7, 24, 18, SCR)
# pixel music note (beamed eighth notes) in white
note = [
    "......XXXXXXXX",
    "......XXXXXXXX",
    "......X......X",
    "......X......X",
    "......X......X",
    "......X......X",
    "...XXXX...XXXX",
    "..XXXXX..XXXXX",
    "..XXXX...XXXX.",
]
ox, oy = 8, 8
for j, row in enumerate(note):
    for i, ch in enumerate(row):
        if ch == "X":
            px[ox + i, oy + j] = WHITE + (255,)
# blinking-cursor block
rect(23, 17, 23, 17, WHITE)
# "8020" in a 3x5 pixel font, brown on beige
font = {
    "8": ["XXX", "X.X", "XXX", "X.X", "XXX"],
    "0": ["XXX", "X.X", "X.X", "X.X", "XXX"],
    "2": ["XXX", "..X", "XXX", "X..", "XXX"],
}
x = 5
for ch in "8020":
    for j, row in enumerate(font[ch]):
        for i, c in enumerate(row):
            if c == "X":
                px[x + i, 23 + j] = BROWN + (255,)
    x += 4
# red + blue stripes (Commodore brand colours) on the right of the label
rect(22, 23, 26, 24, RED)
rect(22, 26, 26, 27, BLUE)
img.save(out + "/pixel32.png")
for size in (86, 108, 128, 172, 256):
    # scale up by an integer factor with nearest neighbour, then fit
    k = max(1, size // N)
    big = img.resize((N * k, N * k), Image.NEAREST)
    canvas = Image.new("RGBA", (size, size), CLEAR)
    off = (size - N * k) // 2
    canvas.paste(big, (off, off))
    canvas.save(f"{out}/{size}.png")
