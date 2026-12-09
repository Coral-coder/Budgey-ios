# One drawing of Budgey the budgie (profile, facing left, perched), in a 200x200 box.
# Renders a preview/icon with PIL and writes the matching SwiftUI Canvas code.
import re, math, sys
from PIL import Image, ImageDraw

INK = "#3D334D"
C = dict(twig="#C08B5C", leaf="#8FD16A", tailD="#3F6FD3", tailL="#64A0F0", bodyT="#B4E86E",
         bodyB="#5DBE4C", belly="#CDF29A", head="#FFE36B", bar=INK, wing="#E4EB8A", wingD="#C9D56A",
         cheek="#7C68E6", cere="#6FA3FF", beak="#F6C46C", beakD="#E09A45", foot="#EFA9A9",
         eye="#2E2640", blush="#FF9FB0")

E = []  # elements: (kind, data, style, group)
def path(d, fill=None, stroke=None, width=0, group="base", grad=None, alpha=1.0):
    E.append(("path", d, dict(fill=fill, stroke=stroke, width=width, grad=grad, alpha=alpha), group))
def ell(cx, cy, rx, ry, fill, group="base", alpha=1.0):
    E.append(("ell", (cx, cy, rx, ry), dict(fill=fill, alpha=alpha), group))

def tok(d):
    for m in re.finditer(r"([MCQLZ])([^MCQLZ]*)", d):
        nums = [float(x) for x in re.findall(r"-?\d+\.?\d*", m.group(2))]
        yield m.group(1), nums

def flatten(d, steps=24):
    pts, cur, start, polys = [], None, None, []
    for c, n in tok(d):
        if c == "M":
            if pts: polys.append(pts)
            cur = (n[0], n[1]); start = cur; pts = [cur]
        elif c == "L":
            cur = (n[0], n[1]); pts.append(cur)
        elif c == "Q":
            (x1, y1, x, y) = n
            for i in range(1, steps + 1):
                t = i / steps
                pts.append(((1-t)**2*cur[0]+2*(1-t)*t*x1+t*t*x, (1-t)**2*cur[1]+2*(1-t)*t*y1+t*t*y))
            cur = (x, y)
        elif c == "C":
            (x1, y1, x2, y2, x, y) = n
            for i in range(1, steps + 1):
                t = i / steps
                a, b, cc, dd = (1-t)**3, 3*(1-t)**2*t, 3*(1-t)*t*t, t**3
                pts.append((a*cur[0]+b*x1+cc*x2+dd*x, a*cur[1]+b*y1+cc*y2+dd*y))
            cur = (x, y)
        elif c == "Z":
            pass
    if pts: polys.append(pts)
    return polys

def inside(poly, x, y):
    c = False
    for i in range(len(poly)):
        x1, y1 = poly[i]; x2, y2 = poly[i-1]
        if (y1 > y) != (y2 > y) and x < (x2-x1)*(y-y1)/(y2-y1)+x1: c = not c
    return c

def scallop(x, y, w=5.2, h=4.2):
    return f"M{x-w:.1f},{y:.1f} Q{x:.1f},{y+h:.1f} {x+w:.1f},{y:.1f}"

# ---- the drawing ----
path("M18,171 C60,166 120,170 184,163", stroke=C["twig"], width=9)
path("M158,165 C162,150 176,146 184,148 C180,160 170,166 158,165 Z", fill=C["leaf"])
# long tail (wags as a group)
path("M108,138 C121,158 136,178 154,193 C147,198 138,197 132,192 C118,176 104,158 95,146 Z", fill=C["tailD"], group="tail")
path("M103,136 C114,158 126,178 141,196 C134,200 126,198 121,193 C109,176 98,157 90,143 Z", fill=C["tailL"], group="tail")
BODY = "M64,82 C43,96 38,132 54,154 C68,173 101,175 115,158 C127,143 125,111 112,95 C101,83 81,78 64,82 Z"
path(BODY, grad=(C["bodyT"], C["bodyB"], 80, 172))
ell(64, 132, 13, 22, C["belly"], alpha=0.65)
# head with barred crown and nape
HEAD_C, HEAD_R = (78, 58), 36
ell(78, 58, 36, 36, C["head"])
for y in range(24, 82, 8):
    off = 0 if (y // 8) % 2 == 0 else 5
    for x in range(60 + off, 118, 10):
        dx, dy = x - HEAD_C[0], y - HEAD_C[1]
        if math.hypot(dx, dy + 2) > HEAD_R - 6: continue
        if not ((x > 84 and y < 80) or y < 32): continue
        if math.hypot(x - 60, y - 50) < 14: continue
        path(scallop(x, y), stroke=C["bar"], width=2.3, alpha=0.75)
# folded wing with rows of scallops (flaps as a group)
WING = "M92,84 C110,78 127,92 131,112 C135,130 135,147 131,161 C116,151 98,133 90,113 C86,101 86,90 92,84 Z"
path(WING, fill=C["wing"], group="wing")
path("M131,161 C124,154 118,148 113,141 C121,138 128,136 133,134 C134,144 133,153 131,161 Z", fill=C["wingD"], group="wing")
wpoly = flatten(WING)[0]
for y in range(92, 160, 8):
    off = 0 if (y // 8) % 2 == 0 else 5
    for x in range(86 + off, 136, 10):
        if all(inside(wpoly, px, py) for px, py in ((x-6, y-1), (x+6, y-1), (x, y+6))):
            path(scallop(x, y), stroke=C["bar"], width=2.6, alpha=0.9, group="wing")
# feet gripping the twig
for fx in (74, 92):
    path(f"M{fx-6},164 C{fx-6},158 {fx+6},158 {fx+6},164 L{fx+6},172 C{fx+6},176 {fx-6},176 {fx-6},172 Z", fill=C["foot"])
# face details
ell(64, 75, 6.5, 5.5, C["cheek"])
for (x, y) in ((57, 80.5), (66, 85), (75.5, 87.5)):
    ell(x, y, 3.1, 3.1, INK)
ell(52, 70, 5, 3.2, C["blush"], alpha=0.5)
path("M45,55 C37,55 33,62 35,69 C36,74 40,77 42,74 C43,69 45,65 49,61 C51,57 49,55 45,55 Z", fill=C["beak"], group="beak")
path("M38,61 C40,59.5 42,59.5 44,60.5", stroke=C["beakD"], width=1.4, group="beak")
path("M39,51 C41,47.5 49,47.5 51,51 C52,54.5 49,57 45,57 C41,57 38,54.5 39,51 Z", fill=C["cere"])

# ---- render with PIL (supersampled) ----
def hexc(h, a=1.0):
    h = h.lstrip("#"); return tuple(int(h[i:i+2], 16) for i in (0, 2, 4)) + (int(255 * a),)

def render(size, bg=None, eye="open", mood_overlay=True):
    SS = 4; S = size * SS; k = S / 200
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0) if bg is None else bg)
    for kind, data, st, g in E:
        layer = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(layer)
        if kind == "ell":
            cx, cy, rx, ry = data
            d.ellipse([(cx-rx)*k, (cy-ry)*k, (cx+rx)*k, (cy+ry)*k], fill=hexc(st["fill"]))
        else:
            for poly in flatten(data):
                p = [(x*k, y*k) for x, y in poly]
                if st.get("grad"):
                    top, bot, y0, y1 = st["grad"]
                    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).polygon(p, fill=255)
                    gimg = Image.new("RGBA", (S, S)); gd = ImageDraw.Draw(gimg)
                    a, b = hexc(top), hexc(bot)
                    for yy in range(S):
                        t = min(1, max(0, (yy/k - y0) / (y1 - y0)))
                        gd.line([(0, yy), (S, yy)], fill=tuple(int(a[i]*(1-t)+b[i]*t) for i in range(4)))
                    layer.paste(gimg, (0, 0), m)
                elif st.get("fill"):
                    d.polygon(p, fill=hexc(st["fill"]))
                if st.get("stroke"):
                    w = st["width"] * k
                    d.line(p, fill=hexc(st["stroke"]), width=int(w), joint="curve")
                    for x, y in (p[0], p[-1]):
                        d.ellipse([x-w/2, y-w/2, x+w/2, y+w/2], fill=hexc(st["stroke"]))
        if st.get("alpha", 1) < 1:
            al = layer.getchannel("A").point(lambda v: int(v * st["alpha"])); layer.putalpha(al)
        img.alpha_composite(layer)
    d = ImageDraw.Draw(img)
    # eye (open, with highlight)
    d.ellipse([(60-8.5)*k, (50-9)*k, (60+8.5)*k, (50+9)*k], fill=hexc("#FFFFFF"))
    d.ellipse([(60-6.5)*k, (50-7.5)*k, (60+6.5)*k, (50+7.5)*k], fill=hexc(C["eye"]))
    d.ellipse([(57.5-2.4)*k, (46.5-2.4)*k, (57.5+2.4)*k, (46.5+2.4)*k], fill=hexc("#FFFFFF"))
    return img.resize((size, size), Image.LANCZOS)

# ---- Swift generation ----
def sw(v): return f"{v:g}"
def swift_path(d):
    out = ["var p = Path()"]
    for c, n in tok(d):
        if c == "M": out.append(f"p.move(to: P({sw(n[0])}, {sw(n[1])}))")
        elif c == "L": out.append(f"p.addLine(to: P({sw(n[0])}, {sw(n[1])}))")
        elif c == "Q": out.append(f"p.addQuadCurve(to: P({sw(n[2])}, {sw(n[3])}), control: P({sw(n[0])}, {sw(n[1])}))")
        elif c == "C": out.append(f"p.addCurve(to: P({sw(n[4])}, {sw(n[5])}), control1: P({sw(n[0])}, {sw(n[1])}), control2: P({sw(n[2])}, {sw(n[3])}))")
        elif c == "Z": out.append("p.closeSubpath()")
    return out

def swift():
    groups = {}
    for e in E: groups.setdefault(e[3], []).append(e)
    lines = []
    def emit(e, ind):
        kind, data, st, g = e
        pad = " " * ind
        op = f", style: StrokeStyle(lineWidth: {sw(st['width'])} * k, lineCap: .round, lineJoin: .round)" if st.get("stroke") else ""
        alpha = st.get("alpha", 1)
        lines.append(pad + "do {")
        if kind == "ell":
            cx, cy, rx, ry = data
            lines.append(pad + f"    let p = Path(ellipseIn: R({sw(cx-rx)}, {sw(cy-ry)}, {sw(2*rx)}, {sw(2*ry)}))")
            lines.append(pad + f"    ctx.fill(p, with: .color(Color(hex: 0x{st['fill'][1:]}).opacity({sw(alpha)})))")
        else:
            for l in swift_path(data): lines.append(pad + "    " + l)
            if st.get("grad"):
                top, bot, y0, y1 = st["grad"]
                lines.append(pad + f"    ctx.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: 0x{top[1:]}), Color(hex: 0x{bot[1:]})]), startPoint: P(100, {sw(y0)}), endPoint: P(100, {sw(y1)})))")
            elif st.get("fill"):
                lines.append(pad + f"    ctx.fill(p, with: .color(Color(hex: 0x{st['fill'][1:]}).opacity({sw(alpha)})))")
            if st.get("stroke"):
                lines.append(pad + f"    ctx.stroke(p, with: .color(Color(hex: 0x{st['stroke'][1:]}).opacity({sw(alpha)})){op})")
        lines.append(pad + "}")
    order = []
    for e in E:
        if e[3] not in order: order.append(e[3])
    # keep the drawing order but wrap tail/wing/beak runs in a transformed layer
    i = 0
    while i < len(E):
        g = E[i][3]
        j = i
        while j < len(E) and E[j][3] == g: j += 1
        if g == "base":
            for e in E[i:j]: emit(e, 8)
        else:
            pivot = {"tail": (100, 140), "wing": (94, 86), "beak": (46, 56)}[g]
            angle = {"tail": "tailAngle", "wing": "wingAngle", "beak": "0"}[g]
            lines.append(f"        ctx.drawLayer {{ ctx in")
            lines.append(f"            ctx.translateBy(x: P({pivot[0]}, {pivot[1]}).x, y: P({pivot[0]}, {pivot[1]}).y)")
            lines.append(f"            ctx.rotate(by: .degrees({angle}))")
            lines.append(f"            ctx.translateBy(x: -P({pivot[0]}, {pivot[1]}).x, y: -P({pivot[0]}, {pivot[1]}).y)")
            for e in E[i:j]: emit(e, 12)
            lines.append("        }")
        i = j
    return "\n".join(lines)

if __name__ == "__main__":
    out = sys.argv[1]
    render(600).save(out + "/budgie-preview.png")
    open(out + "/BudgeyArt.body.swift", "w").write(swift())
    print("ok", len(E), "elements")
