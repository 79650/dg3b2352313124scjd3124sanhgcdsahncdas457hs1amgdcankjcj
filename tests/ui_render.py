"""Draws the UI snapshots from tests/snap.sh (the real lib's instance tree, one JSON per tab / page) as PNGs, and
lists text that runs into other text, icons or the edge of its box.

    python3 tests/ui_render.py [/tmp/snap/map] [--png]   -> report (and PNGs with --png, next to the JSON files)

A small layout engine: UDim2 size / position / anchor, UIPadding, UIListLayout (both directions, alignments),
UIGridLayout, AutomaticSize, ScrollingFrame canvases, ClipsDescendants and UIScale. Text is measured with Inter
(close to the lib's Ubuntu); icons (sprite sheets) are drawn as soft squares.
"""
import glob
import json
import os
import re
import sys
from PIL import Image, ImageDraw, ImageFont

FONTS = {
    "Regular": "/usr/share/fonts/opentype/inter/Inter-Regular.otf",
    "Medium": "/usr/share/fonts/opentype/inter/Inter-Medium.otf",
    "SemiBold": "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf",
    "Bold": "/usr/share/fonts/opentype/inter/Inter-Bold.otf",
}
GUI = {"Frame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "ScrollingFrame", "ViewportFrame", "CanvasGroup"}
TEXT = {"TextLabel", "TextButton", "TextBox"}
VIEW = (1600, 900)
S = 2
_fonts = {}


def font(weight, size):
    key = (weight, size)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(FONTS.get(weight, FONTS["Regular"]), max(1, int(round(size * S))))
    return _fonts[key]


def weight_of(n):
    face = n.get("FontFace") or ""
    w = face.split("|")[1] if "|" in face else ""
    if w in ("Bold", "ExtraBold", "Heavy"): return "Bold"
    if w == "SemiBold": return "SemiBold"
    if w == "Medium": return "Medium"
    f = n.get("Font") or ""
    if "Bold" in f: return "Bold"
    if "Medium" in f or "Semibold" in f: return "Medium"
    return "Regular"


def plain(text, rich):
    return re.sub(r"<[^>]+>", "", text) if rich else text


def line_w(line, size):
    """The width the lib measured (the test mock's font: capitals 0.68, space 0.3, the rest 0.55 of the size)."""
    if line == " ": return 0
    return sum(0.3 if c == " " else 0.68 if c.isupper() else 0.55 for c in line) * size


def text_w(text, n):
    return max((line_w(line, n.get("TextSize", 14)) for line in text.split("\n")), default=0)


def udim2(v): return v if v else [0, 0, 0, 0]


def kids(n): return [k for k in n.get("kids", []) if k.get("ClassName") in GUI]


def child(n, cls): return next((k for k in n.get("kids", []) if k.get("ClassName") == cls), None)


def padding(n, w, h):
    p = child(n, "UIPadding")
    if not p: return 0, 0, 0, 0
    g = lambda k, base: (p.get(k) or [0, 0])[0] * base + (p.get(k) or [0, 0])[1]
    return g("PaddingLeft", w), g("PaddingTop", h), g("PaddingRight", w), g("PaddingBottom", h)


class Layout:
    """Absolute rects for every visible GuiObject: n['_r'] = (x, y, w, h)."""

    def size(self, n, pw, ph):
        s = udim2(n.get("Size"))
        w, h = pw * s[0] + s[1], ph * s[2] + s[3]
        return w, h

    def text_size(self, n, w):
        t = plain(str(n.get("Text") or ""), n.get("RichText"))
        if not t: return 0, 0
        size = n.get("TextSize", 14)
        line = size * 1.2
        if n.get("TextWrapped") and w > 0:
            f = font(weight_of(n), size)
            lines, cur = 0, ""
            for para in t.split("\n"):
                cur = ""
                lines += 1
                for word in para.split(" "):
                    test = (cur + " " + word).strip()
                    if line_w(test, size) > w and cur:
                        lines += 1
                        cur = word
                    else:
                        cur = test
            return text_w(t, n), lines * line
        return text_w(t, n), (t.count("\n") + 1) * line

    def place(self, n, x, y, pw, ph, scale=1.0):
        """Sizes n against (pw, ph), places it at (x, y) (its top-left), then lays out its children."""
        w, h = n["_w"], n["_h"]
        n["_r"] = (x, y, w, h)
        sc = child(n, "UIScale")
        inner_scale = scale * (sc.get("Scale", 1) if sc else 1)
        cw, ch = w, h
        ox, oy = x, y
        if n.get("ClassName") == "ScrollingFrame":
            cs = udim2(n.get("CanvasSize"))
            cw, ch = max(w, w * cs[0] + cs[1]), max(h, h * cs[2] + cs[3])
            cp = n.get("CanvasPosition") or [0, 0]
            ox, oy = x - cp[0], y - cp[1]
        l, t, r, b = padding(n, cw, ch)
        self.children(n, ox + l, oy + t, cw - l - r, ch - t - b)

    def measure(self, n, pw, ph):
        """n['_w'], n['_h'] for n inside a (pw, ph) parent (AutomaticSize included)."""
        w, h = self.size(n, pw, ph)
        auto = n.get("AutomaticSize") or "None"
        n["_w"], n["_h"] = w, h
        l, t, r, b = padding(n, w, h)
        for k in kids(n):
            self.measure(k, w - l - r, h - t - b)
        if auto != "None":
            cw, chh = self.content(n, w - l - r, h - t - b)
            if n.get("ClassName") in TEXT:
                tw, th = self.text_size(n, w - l - r if auto == "Y" else 0)
                cw, chh = max(cw, tw), max(chh, th)
            if auto in ("X", "XY"): n["_w"] = max(w, cw + l + r)
            if auto in ("Y", "XY"): n["_h"] = max(h, chh + t + b)
            if n["_w"] != w or n["_h"] != h:        # children with scale sizes see the grown size
                for k in kids(n):
                    self.measure(k, n["_w"] - l - r, n["_h"] - t - b)

    def visible(self, n):
        return [k for k in kids(n) if k.get("Visible", True) is not False]

    def content(self, n, w, h):
        vis = self.visible(n)
        lay = child(n, "UIListLayout")
        grid = child(n, "UIGridLayout")
        if grid:
            cell = udim2(grid.get("CellSize")); pad = udim2(grid.get("CellPadding"))
            cwid, chei = w * cell[0] + cell[1], h * cell[2] + cell[3]
            px, py = w * pad[0] + pad[1], h * pad[2] + pad[3]
            per = max(1, int((w + px) // (cwid + px))) if cwid + px > 0 else 1
            maxc = grid.get("FillDirectionMaxCells") or 0
            if maxc: per = min(per, maxc)
            rows = -(-len(vis) // per) if vis else 0
            return w, rows * chei + max(0, rows - 1) * py
        if lay:
            gap = (lay.get("Padding") or [0, 0]); gap = gap[0] * (w if lay.get("FillDirection") == "Horizontal" else h) + gap[1]
            if lay.get("FillDirection") == "Horizontal":
                return sum(k["_w"] for k in vis) + gap * max(0, len(vis) - 1), max((k["_h"] for k in vis), default=0)
            return max((k["_w"] for k in vis), default=0), sum(k["_h"] for k in vis) + gap * max(0, len(vis) - 1)
        mw = mh = 0
        for k in vis:
            p = udim2(k.get("Position"))
            a = k.get("AnchorPoint") or [0, 0]
            kx = p[1] - a[0] * k["_w"]; ky = p[3] - a[1] * k["_h"]
            mw, mh = max(mw, kx + k["_w"]), max(mh, ky + k["_h"])
        return mw, mh

    def children(self, n, x, y, w, h):
        vis = self.visible(n)
        lay = child(n, "UIListLayout")
        grid = child(n, "UIGridLayout")
        order = lambda k: (k.get("LayoutOrder", 0), k.get("Name", "")) if (lay or grid or {}).get("SortOrder", "LayoutOrder") == "LayoutOrder" else (k.get("Name", ""),)
        if grid:
            cell = udim2(grid.get("CellSize")); pad = udim2(grid.get("CellPadding"))
            cwid, chei = w * cell[0] + cell[1], h * cell[2] + cell[3]
            px, py = w * pad[0] + pad[1], h * pad[2] + pad[3]
            per = max(1, int((w + px) // (cwid + px))) if cwid + px > 0 else 1
            maxc = grid.get("FillDirectionMaxCells") or 0
            if maxc: per = min(per, maxc)
            for i, k in enumerate(sorted(vis, key=order)):
                r_, c_ = divmod(i, per)
                k["_w"], k["_h"] = cwid, chei
                for kk in kids(k): self.measure(kk, cwid, chei)
                self.place(k, x + c_ * (cwid + px), y + r_ * (chei + py), w, h)
        elif lay:
            horiz = lay.get("FillDirection") == "Horizontal"
            gap = (lay.get("Padding") or [0, 0]); gap = gap[0] * (w if horiz else h) + gap[1]
            items = sorted(vis, key=order)
            total = sum((k["_w"] if horiz else k["_h"]) for k in items) + gap * max(0, len(items) - 1)
            ha, va = lay.get("HorizontalAlignment", "Left"), lay.get("VerticalAlignment", "Top")
            if horiz:
                cx = x + (w - total) * {"Left": 0, "Center": 0.5, "Right": 1}.get(ha, 0)
                for k in items:
                    ky = y + (h - k["_h"]) * {"Top": 0, "Center": 0.5, "Bottom": 1}.get(va, 0)
                    self.place(k, cx, ky, w, h)
                    cx += k["_w"] + gap
            else:
                cy = y + (h - total) * {"Top": 0, "Center": 0.5, "Bottom": 1}.get(va, 0)
                for k in items:
                    kx = x + (w - k["_w"]) * {"Left": 0, "Center": 0.5, "Right": 1}.get(ha, 0)
                    self.place(k, kx, cy, w, h)
                    cy += k["_h"] + gap
        else:
            for k in vis:
                p = udim2(k.get("Position"))
                a = k.get("AnchorPoint") or [0, 0]
                kx = x + w * p[0] + p[1] - a[0] * k["_w"]
                ky = y + h * p[2] + p[3] - a[1] * k["_h"]
                self.place(k, kx, ky, w, h)


def blend(img, box, color, alpha, radius=0, corners=None):
    if alpha <= 0.01: return
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    x0, y0, x1, y1 = [v * S for v in box]
    if x1 <= x0 or y1 <= y0: return
    d.rounded_rectangle([x0, y0, x1, y1], radius=radius * S, fill=tuple(color) + (int(255 * alpha),), corners=corners)
    img.alpha_composite(over)


def blend_fade(img, box, color, alpha, keys, vertical=False):
    """A frame whose UIGradient only changes the transparency along one axis (faded lines and edges)."""
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    x0, y0, x1, y1 = [v * S for v in box]
    if x1 <= x0 or y1 <= y0: return
    lo, hi = (y0, y1) if vertical else (x0, x1)
    for p in range(int(lo), int(hi)):
        t = (p - lo) / (hi - lo)
        opacity = 0
        for (ta, va), (tb, vb) in zip(keys, keys[1:]):
            if ta <= t <= tb:
                opacity = 1 - (va + (vb - va) * ((t - ta) / (tb - ta) if tb > ta else 0))
                break
        rect = [x0, p, x1, p] if vertical else [p, y0, p, y1]
        d.rectangle(rect, fill=tuple(color) + (int(255 * alpha * opacity),))
    img.alpha_composite(over)


class Painter:
    def __init__(self, bounds):
        self.bx, self.by, self.bw, self.bh = bounds
        self.img = Image.new("RGBA", (int(self.bw * S), int(self.bh * S)), (8, 8, 10, 255))
        self.texts = []      # (rect, path, text)
        self.icons = []

    def rel(self, r): return (r[0] - self.bx, r[1] - self.by, r[0] - self.bx + r[2], r[1] - self.by + r[3])

    def draw(self, n, clip=None, path=""):
        if n.get("Visible", True) is False or "_r" not in n: return
        r = n["_r"]
        name = n.get("Name", n.get("ClassName"))
        path = path + "/" + name
        box = self.rel(r)
        if clip:
            box_c = (max(box[0], clip[0]), max(box[1], clip[1]), min(box[2], clip[2]), min(box[3], clip[3]))
        else:
            box_c = box
        if box_c[2] <= box_c[0] or box_c[3] <= box_c[1]:
            return
        cls = n.get("ClassName")
        corner = child(n, "UICorner")
        rad, rounded = 0, None
        if corner:
            names = ("TopLeftRadius", "TopRightRadius", "BottomRightRadius", "BottomLeftRadius")
            if any(corner.get(name) for name in names):
                # per-corner radii (Util.corner's `only`): the largest one, on the corners that have one
                radii = [corner.get(name) or [0, 0] for name in names]
                rad = max(min(r[2], r[3]) * cr[0] + cr[1] for cr in radii)
                rounded = tuple(cr[0] > 0 or cr[1] > 0 for cr in radii)
            else:
                cr = corner.get("CornerRadius") or [0, 0]
                rad = min(r[2], r[3]) * cr[0] + cr[1]
        bt = n.get("BackgroundTransparency", 0 if cls in ("Frame", "ScrollingFrame") else 1)
        if cls == "TextLabel" and "BackgroundTransparency" not in n: bt = 1
        fade = child(n, "UIGradient")
        faded = fade and fade.get("Transparency") and n.get("Name") in ("HeaderLine", "Rule", "Line", "TopGlow", "SideAccent", "FadeTop", "FadeBottom")
        if bt < 1 and faded:
            blend_fade(self.img, box_c, n.get("BackgroundColor3") or [255, 255, 255], 1 - bt, fade["Transparency"], bool(fade.get("Rotation")))
        elif bt < 1:
            blend(self.img, box_c, n.get("BackgroundColor3") or [255, 255, 255], 1 - bt, rad, rounded)
        st = child(n, "UIStroke")
        if st and st.get("Enabled", True) is not False and cls not in TEXT and st.get("Transparency", 0) < 1:
            d = ImageDraw.Draw(self.img)
            c = tuple(st.get("Color") or [60, 60, 60])
            d.rounded_rectangle([v * S for v in box_c], radius=rad * S, outline=c, width=max(1, int(st.get("Thickness", 1) * S)), corners=rounded)
        if cls in ("ImageLabel", "ImageButton") and n.get("Image") and n.get("ImageTransparency", 0) < 1:
            col = n.get("ImageColor3") or [200, 200, 200]
            blend(self.img, box_c, col, 0.45 * (1 - n.get("ImageTransparency", 0)), 3)
            if r[2] <= 40 and r[3] <= 40: self.icons.append((r, path))
        if cls in TEXT:
            self.text(n, r, box, clip, path)
        inner = clip
        if n.get("ClipsDescendants") or cls == "ScrollingFrame":
            inner = box if not clip else (max(box[0], clip[0]), max(box[1], clip[1]), min(box[2], clip[2]), min(box[3], clip[3]))
        order = sorted(enumerate(kids(n)), key=lambda e: (e[1].get("ZIndex", 1), e[0]))
        for _, k in order:
            self.draw(k, inner, path)

    def text(self, n, r, box, clip, path):
        raw = str(n.get("Text") or "")
        if not raw and n.get("ClassName") == "TextBox": raw = str(n.get("PlaceholderText") or "")
        t = plain(raw, n.get("RichText"))
        if not t.strip() or n.get("TextTransparency", 0) >= 1: return
        size = n.get("TextSize", 14)
        f = font(weight_of(n), size)
        lines = t.split("\n")
        if n.get("TextWrapped"):
            out = []
            for para in lines:
                cur = ""
                for word in para.split(" "):
                    test = (cur + " " + word).strip()
                    if line_w(test, size) > r[2] and cur:
                        out.append(cur); cur = word
                    else:
                        cur = test
                out.append(cur)
            lines = out
        if n.get("TextTruncate") == "AtEnd":
            fit = []
            for line in lines:
                if line_w(line, size) > r[2] + 0.5:
                    while line and line_w(line + "…", size) > r[2]: line = line[:-1]
                    line += "…"
                fit.append(line)
            lines = fit
        lh = size * 1.2
        th = lh * len(lines)
        tw = max(line_w(l, size) for l in lines)
        ya = {"Top": 0, "Center": 0.5, "Bottom": 1}.get(n.get("TextYAlignment", "Center"), 0.5)
        xa = {"Left": 0, "Center": 0.5, "Right": 1}.get(n.get("TextXAlignment", "Center"), 0.5)
        ty = r[1] + (r[3] - th) * ya
        tx = r[0] + (r[2] - tw) * xa
        color = tuple(n.get("TextColor3") or [230, 230, 230])
        layer = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for i, line in enumerate(lines):
            lw = line_w(line, size)
            lx = r[0] + (r[2] - lw) * xa
            real = f.getlength(line)
            if real <= 0 or lw <= 0: continue
            hgt = int(lh * S) + 2
            tmp = Image.new("RGBA", (int(real) + 2, hgt), (0, 0, 0, 0))
            ImageDraw.Draw(tmp).text((0, hgt / 2), line, font=f, fill=color + (int(255 * (1 - n.get("TextTransparency", 0))),), anchor="lm")
            tmp = tmp.resize((max(1, int(lw * S)), hgt), Image.LANCZOS)    # squeezed to the width the lib laid it out for
            layer.alpha_composite(tmp, (max(0, int((lx - self.bx) * S)), max(0, int((ty + i * lh - self.by) * S))))
        if clip:
            mask = Image.new("L", self.img.size, 0)
            ImageDraw.Draw(mask).rectangle([v * S for v in clip], fill=255)
            layer.putalpha(Image.composite(layer.getchannel("A"), Image.new("L", self.img.size, 0), mask))
        self.img.alpha_composite(layer)
        ext = (tx, ty + lh * 0.15, tw, th - lh * 0.3)
        visible = True
        if clip:
            cx0, cy0, cx1, cy1 = clip
            ex0, ey0 = ext[0] - self.bx, ext[1] - self.by
            visible = ex0 + ext[2] > cx0 and ex0 < cx1 and ey0 + ext[3] > cy0 and ey0 < cy1
        if visible:
            wrapped_or_cut = n.get("TextWrapped") or n.get("TextTruncate") == "AtEnd"
            self.texts.append((ext, path, t[:40], r, wrapped_or_cut, clip))


def overlap(a, b):
    return min(a[0] + a[2], b[0] + b[2]) - max(a[0], b[0]), min(a[1] + a[3], b[1] + b[3]) - max(a[1], b[1])


def report(p, page):
    issues = []
    texts = p.texts
    for i in range(len(texts)):
        a = texts[i]
        for j in range(i + 1, len(texts)):
            b = texts[j]
            ox, oy = overlap(a[0], b[0])
            if ox > 2 and oy > 2 and not b[1].startswith(a[1] + "/") and not a[1].startswith(b[1] + "/"):
                issues.append(("text on text", a[2], b[2], a[1], b[1]))
        for icon, ipath in p.icons:
            ox, oy = overlap(a[0], icon)
            if ox > 2 and oy > 2 and not ipath.startswith(a[1]) and not a[1].startswith(ipath):
                issues.append(("text on icon", a[2], "", a[1], ipath))
        ext, path, t, r, cut, clip = a
        if not cut and ext[2] > r[2] + 3 and "Tip" not in path:
            issues.append(("text wider than its box (%.0f > %.0f)" % (ext[2], r[2]), t, "", path, ""))
    return issues


def render(path, png):
    raw = re.sub(r"(?<=[\[,])(-?)(inf|nan)\b", lambda m: m.group(1) + ("1e9" if m.group(2) == "inf" else "0"), open(path).read())
    tree = json.loads(raw)
    lay = Layout()
    tree["_w"], tree["_h"] = VIEW
    for k in kids(tree): lay.measure(k, *VIEW)
    lay.children(tree, 0, 0, *VIEW)
    main = next((k for k in kids(tree) if k.get("Name") == "Window" and "_r" in k), None)
    x, y, w, h = main["_r"] if main else (0, 0, *VIEW)
    pad = 12
    p = Painter((x - pad, y - pad, w + pad * 2, h + pad * 2))
    for k in kids(tree):
        if k.get("Name") in ("Window",) or k.get("Name") == "Dock":
            p.draw(k)
    if png:
        p.img.convert("RGB").resize((int(p.bw), int(p.bh)), Image.LANCZOS).save(path[:-5] + ".png")
    return report(p, os.path.basename(path))


if __name__ == "__main__":
    folder = next((a for a in sys.argv[1:] if not a.startswith("--")), "/tmp/snap/map")
    png = "--png" in sys.argv
    total = 0
    for f in sorted(glob.glob(folder + "/*.json")):
        issues = render(f, png)
        seen = set()
        for kind, a, b, pa, pb in issues:
            key = (kind, a, b)
            if key in seen: continue
            seen.add(key)
            total += 1
            print("%-28s %-34s | %-26s %s  <>  %s" % (os.path.basename(f)[:-5][:28], kind + ": " + a, b, pa[-70:], pb[-50:]))
    print("issues:", total)
