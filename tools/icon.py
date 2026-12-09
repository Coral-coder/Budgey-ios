# App icon: Budgey (from tools/budgie.py) on a sky-to-pink gradient with sparkles and a coin.
import math, os, sys
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(__file__))
import budgie

S = 1024
img = Image.new("RGBA", (S, S))
d = ImageDraw.Draw(img)
top, bot = (150, 214, 255), (255, 182, 208)
for y in range(S):
    t = y / S
    d.line([(0, y), (S, y)], fill=tuple(int(top[i] * (1 - t) + bot[i] * t) for i in range(3)) + (255,))
def star(cx, cy, r, col):
    pts = []
    for i in range(8):
        a = math.pi / 4 * i - math.pi / 2
        rr = r if i % 2 == 0 else r * 0.38
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    d.polygon(pts, fill=col)
star(800, 150, 60, (255, 255, 255, 255)); star(905, 330, 34, (255, 255, 255, 255)); star(140, 860, 40, (255, 250, 232, 255))
# coin on the twig, behind the bird's tail
cx, cy, r = 810, 760, 70
d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 206, 84, 255), outline=(232, 170, 40, 255), width=12)
d.rounded_rectangle([cx - 12, cy - 40, cx + 12, cy + 40], radius=12, fill=(232, 170, 40, 255))
bird = budgie.render(1180)
img.alpha_composite(bird, (-110, -40))
img.convert("RGB").save(sys.argv[1])
