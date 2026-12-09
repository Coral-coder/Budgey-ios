# Draws the test receipt photo the screenshot tour scans (the simulator has no camera).
import sys, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
random.seed(7)
mono = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", 44)
big = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", 58)
lines = [
    ("SUNNY DAYS MARKET", big, "c"), ("Store 0412", mono, "c"), ("12/09/2026   3:42 PM", mono, "c"), ("", mono, ""),
    ("BANANAS", mono, "1.29"), ("OAT MILK", mono, "4.49"), ("SOURDOUGH", mono, "5.99"), ("SPINACH", mono, "3.49"),
    ("EGGS DOZEN", mono, "4.79"), ("STRAWBERRIES", mono, "4.99"), ("", mono, ""),
    ("SUBTOTAL", mono, "25.04"), ("TAX", mono, "1.75"), ("TOTAL", big, "26.79"), ("", mono, ""),
    ("VISA", mono, "26.79"), ("", mono, ""), ("THANK YOU!", mono, "c"),
]
W, H = 900, 1500
paper = Image.new("RGB", (W, H), (255, 255, 252))
d = ImageDraw.Draw(paper)
y = 70
for text, font, mode in lines:
    if not text:
        y += 40; continue
    if mode == "c":
        tw = d.textlength(text, font=font); d.text(((W - tw) / 2, y), text, font=font, fill=(40, 40, 46))
    else:
        d.text((70, y), text, font=font, fill=(40, 40, 46))
        tw = d.textlength(mode, font=font); d.text((W - 70 - tw, y), mode, font=font, fill=(40, 40, 46))
    y += font.size + 22
paper = paper.crop((0, 0, W, y + 60))
# zigzag torn bottom edge
mask = Image.new("L", paper.size, 255); md = ImageDraw.Draw(mask)
pts = [(0, paper.height)]
for x in range(0, W + 30, 30):
    pts.append((x, paper.height - (18 if (x // 30) % 2 else 0)))
pts.append((W, paper.height)); md.polygon(pts, fill=0)
photo = Image.new("RGB", (1300, paper.height + 400), (246, 214, 222))
shadow = Image.new("L", photo.size, 0)
ImageDraw.Draw(shadow).rectangle([210, 215, 210 + W, 215 + paper.height], fill=90)
photo.paste((200, 160, 175), (0, 0), shadow.filter(ImageFilter.GaussianBlur(18)))
photo.paste(paper, (200, 200), mask)
photo = photo.rotate(-1.2, resample=Image.BICUBIC, fillcolor=(246, 214, 222))
photo.save(sys.argv[1])
