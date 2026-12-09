# Frames raw simulator screenshots into cute captioned App Store style images.
import sys, os, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
W, H = 1290, 2796
shots = [
    ("01-hello", "Meet Budgey,", "your budget buddy", ((150, 214, 255), (255, 186, 210))),
    ("06-home", "Know what's safe", "to spend today", ((255, 214, 120), (255, 160, 190))),
    ("04-add-spend", "Log a spend", "in two taps", ((178, 235, 160), (150, 214, 255))),
    ("05-level-up", "Level up as you", "stick to your budget", ((200, 180, 255), (255, 176, 204))),
    ("03-envelopes", "Split your money", "into envelopes", ((255, 196, 160), (255, 160, 190))),
    ("09-jar", "Save up in happy", "little jars", ((150, 214, 255), (178, 235, 160))),
    ("10-badge", "Unlock cute", "badges", ((255, 220, 120), (200, 180, 255))),
    ("11-trophies", "Keep your streak", "and earn trophies", ((255, 176, 204), (255, 214, 120))),
]
bold = ImageFont.truetype("/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf", 120)
ink = (61, 51, 77)

def star(d, cx, cy, r, col):
    pts = []
    for i in range(8):
        a = math.pi / 4 * i - math.pi / 2
        rr = r if i % 2 == 0 else r * 0.38
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    d.polygon(pts, fill=col)

def feather(img, cx, cy, h, angle, col):
    f = Image.new("RGBA", (h, h), (0, 0, 0, 0))
    fd = ImageDraw.Draw(f)
    w = h * 0.32
    fd.ellipse([h / 2 - w / 2, 0, h / 2 + w / 2, h], fill=col + (200,))
    fd.line([(h / 2, h * 0.08), (h / 2, h)], fill=(255, 255, 255, 200), width=max(3, h // 40))
    f = f.rotate(angle, resample=Image.BICUBIC, expand=True)
    img.alpha_composite(f, (int(cx - f.width / 2), int(cy - f.height / 2)))

for n, (name, l1, l2, (top, bot)) in enumerate(shots):
    path = os.path.join(src, name + ".png")
    if not os.path.exists(path):
        print("missing", name); continue
    img = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(top[i] * (1 - t) + bot[i] * t) for i in range(3)) + (255,))
    star(d, 120, 170, 52, (255, 255, 255, 255)); star(d, 1170, 330, 34, (255, 255, 255, 255))
    star(d, 1180, 2620, 44, (255, 255, 255, 230))
    feather(img, 150, 2560, 150, 35 + n * 10, (120, 200, 110))
    feather(img, 1160, 150, 120, -30 - n * 7, (255, 220, 110))
    d = ImageDraw.Draw(img)
    for i, line in enumerate((l1, l2)):
        tw = d.textlength(line, font=bold)
        d.text(((W - tw) / 2, 190 + i * 150), line, font=bold, fill=ink)
    # phone
    shot = Image.open(path).convert("RGBA")
    pw = 930
    ph = int(shot.height * pw / shot.width)
    shot = shot.resize((pw, ph), Image.LANCZOS)
    bez = 26
    fx, fy = (W - pw) // 2 - bez, 540
    fw, fh = pw + bez * 2, ph + bez * 2
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([fx + 10, fy + 40, fx + fw + 10, fy + fh + 40], radius=150, fill=(61, 51, 77, 70))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(40)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([fx, fy, fx + fw, fy + fh], radius=150, fill=(255, 255, 255, 255))
    mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, pw, ph], radius=126, fill=255)
    img.paste(shot, (fx + bez, fy + bez), mask)
    img.convert("RGB").save(os.path.join(out, f"{n + 1:02d}-{name[3:]}.png"))
    print("framed", name)
