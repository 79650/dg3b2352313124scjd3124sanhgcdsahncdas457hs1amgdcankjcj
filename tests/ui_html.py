"""The UI snapshots from tests/snap.sh drawn by Chrome: every gui becomes an HTML box at the place the layout engine of
ui_render.py gives it, with its colours, corners, strokes, gradients, transparency and clipping, Ubuntu text and the
real Lucide icons. Chrome does the drawing, so it looks like the game; the layout comes from the lib itself.

    python3 tests/ui_html.py /tmp/snap/map [Page ...]        -> /tmp/snap/map/<page>.png

Needs /home/claude/uirender (tests/ui_assets.sh makes it: Ubuntu, Lucide, Solar, icon_ids.json) and Playwright with Chrome.
"""
import base64
import glob
import html
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ui_render as R

ASSETS = os.environ.get("UI_ASSETS", "/home/claude/uirender")
WIDTHS = {}
for weight in ("Regular", "Medium", "Bold"):
    WIDTHS[weight] = {}
src = open(os.path.join(ASSETS, "ubuntu_widths.lua")).read()
for weight, body in re.findall(r"\t(\w+) = \{ (.*?) \},", src):
    WIDTHS[weight] = {int(k): float(v) for k, v in re.findall(r"\[(\d+)\]=([\d.]+)", body)}


def weight3(n):
    w = R.weight_of(n)
    return "Bold" if w == "Bold" else "Medium" if w in ("Medium", "SemiBold") else "Regular"


def ubuntu_w(line, size, weight="Regular"):
    table = WIDTHS[weight]
    return sum(table.get(ord(c), table.get(111, 0.55)) for c in line) * size


# the layout engine measures text the way the snapshot's mock did (Ubuntu's widths)
_current = {"w": "Regular"}
R.line_w = lambda line, size: ubuntu_w(line, size, _current["w"])
_text_size = R.Layout.text_size


def text_size(self, n, w):
    _current["w"] = weight3(n)
    return _text_size(self, n, w)


R.Layout.text_size = text_size
_measure = R.Layout.measure


def measure(self, n, pw, ph):
    _measure(self, n, pw, ph)
    c = R.child(n, "UISizeConstraint")
    if c:
        lo, hi = c.get("MinSize") or [0, 0], c.get("MaxSize") or [0, 0]
        if 0 < hi[0] < 1e8: n["_w"] = min(n["_w"], hi[0])
        if 0 < hi[1] < 1e8: n["_h"] = min(n["_h"], hi[1])
        n["_w"], n["_h"] = max(n["_w"], lo[0]), max(n["_h"], lo[1])


    a = R.child(n, "UIAspectRatioConstraint")
    if a and a.get("AspectRatio"):
        if a.get("DominantAxis") == "Height": n["_w"] = n["_h"] * a["AspectRatio"]
        else: n["_h"] = n["_w"] / a["AspectRatio"]


R.Layout.measure = measure
_place = R.Layout.place


def place(self, n, x, y, pw, ph, scale=1.0):
    if n.get("ClassName") == "ScrollingFrame" and n.get("AutomaticCanvasSize") in ("Y", "XY"):
        cw, chh = self.content(n, n["_w"], n["_h"])
        l, t, r, b = R.padding(n, n["_w"], n["_h"])
        cs = R.udim2(n.get("CanvasSize"))
        n["CanvasSize"] = [cs[0], cs[1], 0, max(n["_h"] * cs[2] + cs[3], chh + t + b)]
    return _place(self, n, x, y, pw, ph, scale)


R.Layout.place = place

ICON_IDS = json.load(open(os.path.join(ASSETS, "icon_ids.json")))
ICONIFY = {}
for set_name, folder in (("solar", "iconify-solar"),):
    path = os.path.join(ASSETS, folder, "icons.json")
    if os.path.exists(path): ICONIFY[set_name] = json.load(open(path))
_icon_cache = {}
SNAP_FOLDER = {"path": ""}


def svg_uri(svg):
    return "data:image/svg+xml;base64," + base64.b64encode(svg.encode() if isinstance(svg, str) else svg).decode()


def icon_uri(image):
    """A data URI for an icon (Lucide / Solar by the lib's asset id) or a file the lib showed through getcustomasset."""
    if image.startswith("rbxasset://custom/"):
        path = os.path.join(SNAP_FOLDER["path"], "files", image[len("rbxasset://custom/"):])
        return ("data:image/png;base64," + base64.b64encode(open(path, "rb").read()).decode()) if os.path.exists(path) else None
    key = image.split("//")[-1]
    if key in _icon_cache: return _icon_cache[key]
    uri = None
    hit = ICON_IDS.get(key)
    if hit and hit[0] == "lucide":
        path = os.path.join(ASSETS, "lucide-static", "icons", hit[1] + ".svg")
        if os.path.exists(path): uri = svg_uri(open(path, "rb").read())
    elif hit and hit[0] in ICONIFY:
        data = ICONIFY[hit[0]]
        icon = data["icons"].get(hit[1])
        if icon:
            w, h = icon.get("width", data.get("width", 24)), icon.get("height", data.get("height", 24))
            uri = svg_uri('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" fill="black">%s</svg>' % (w, h, icon["body"].replace("currentColor", "black")))
    _icon_cache[key] = uri
    return uri


def png_size(image):
    """Pixels of a file shown through getcustomasset."""
    path = os.path.join(SNAP_FOLDER["path"], "files", image[len("rbxasset://custom/"):])
    try:
        with open(path, "rb") as f: head = f.read(24)
        return int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")
    except OSError:
        return 1, 1


def rgba(c, a=1.0):
    c = c or [255, 255, 255]
    return "rgba(%d,%d,%d,%.3f)" % (c[0], c[1], c[2], max(0.0, min(1.0, a)))


def seq_at(seq, t):
    """A value of a [[time, value], ...] sequence at t (colours as [r,g,b])."""
    if not seq: return None
    if t <= seq[0][0]: return seq[0][1]
    for (t0, v0), (t1, v1) in zip(seq, seq[1:]):
        if t0 <= t <= t1:
            f = 0 if t1 == t0 else (t - t0) / (t1 - t0)
            if isinstance(v0, list): return [v0[i] + (v1[i] - v0[i]) * f for i in range(3)]
            return v0 + (v1 - v0) * f
    return seq[-1][1]


def gradient_css(n, base, alpha):
    """The background of a frame under its UIGradient (colours multiply, transparencies combine)."""
    g = R.child(n, "UIGradient")
    if not g or g.get("Enabled") is False: return None
    colors, trans = g.get("Color"), g.get("Transparency")
    rot = g.get("Rotation", 0) or 0
    off = g.get("Offset") or [0, 0]
    shift = off[1] if abs((rot % 180) - 90) < 45 else off[0]
    stops = sorted({0.0, 1.0} | {p[0] for p in (colors or [])} | {p[0] for p in (trans or [])})
    parts = []
    for t in stops:
        gc = seq_at(colors, t) if colors else [255, 255, 255]
        gt = seq_at(trans, t) if trans else 0
        c = [base[i] * gc[i] / 255 for i in range(3)]
        parts.append("%s %.1f%%" % (rgba(c, alpha * (1 - gt)), (t + shift) * 100))
    return "linear-gradient(%gdeg,%s)" % (90 + rot, ",".join(parts))


def rich(text, is_rich):
    if not is_rich: return html.escape(text)
    out = html.escape(text)
    out = re.sub(r"&lt;font color=(?:&quot;|&#x27;)?([#\w(), ]+?)(?:&quot;|&#x27;)?&gt;", lambda m: '<span style="color:%s">' % m.group(1), out)
    out = out.replace("&lt;/font&gt;", "</span>").replace("&lt;b&gt;", "<b>").replace("&lt;/b&gt;", "</b>")
    out = out.replace("&lt;i&gt;", "<i>").replace("&lt;/i&gt;", "</i>")
    return re.sub(r"&lt;/?[a-z][^&]*?&gt;", "", out)


class Html:
    def __init__(self):
        self.parts = []

    def node(self, n, px, py, depth=0):
        if n.get("Visible", True) is False or "_r" not in n: return
        cls = n.get("ClassName")
        x, y, w, h = n["_r"]
        st = ["left:%.2fpx" % (x - px), "top:%.2fpx" % (y - py), "width:%.2fpx" % max(0, w), "height:%.2fpx" % max(0, h)]
        z = n.get("ZIndex", 1)
        st.append("z-index:%d" % z)
        corner = R.child(n, "UICorner")
        rad = 0
        if corner:
            cr = corner.get("CornerRadius") or [0, 0]
            rad = min(w, h) * cr[0] + cr[1]
            st.append("border-radius:%.2fpx" % min(rad, min(w, h) / 2))
        bt = n.get("BackgroundTransparency", 0 if cls in ("Frame", "ScrollingFrame") else 1)
        if cls in R.TEXT and "BackgroundTransparency" not in n: bt = 1
        base = n.get("BackgroundColor3") or [255, 255, 255]
        if bt < 1:
            grad = gradient_css(n, base, 1 - bt)
            st.append("background:%s" % (grad or rgba(base, 1 - bt)))
        stroke = R.child(n, "UIStroke")
        boxStroke = cls not in R.TEXT or stroke and stroke.get("ApplyStrokeMode") == "Border"
        if stroke and stroke.get("Enabled", True) is not False and boxStroke and stroke.get("Transparency", 0) < 1:
            st.append("box-shadow:0 0 0 %.2fpx %s" % (stroke.get("Thickness", 1), rgba(stroke.get("Color") or [60, 60, 60], 1 - stroke.get("Transparency", 0))))
        if n.get("ClipsDescendants") or cls == "ScrollingFrame":
            st.append("overflow:hidden")
        if n.get("Rotation"):
            st.append("transform:rotate(%gdeg)" % n["Rotation"])
        if cls == "CanvasGroup" and n.get("GroupTransparency"):
            st.append("opacity:%.3f" % (1 - n["GroupTransparency"]))
        inner = ""
        if cls in ("ImageLabel", "ImageButton") and n.get("Image") and n.get("ImageTransparency", 0) < 1:
            uri = icon_uri(n["Image"])
            a = 1 - n.get("ImageTransparency", 0)
            if uri:
                col = n.get("ImageColor3") or [255, 255, 255]
                mode = n.get("ScaleType", "Stretch")
                if mode == "Tile":
                    tile = R.udim2(n.get("TileSize"))
                    size = "%gpx %gpx" % (w * tile[0] + tile[1], h * tile[2] + tile[3])
                    fit = "0 0/%s repeat" % size
                else:
                    fit = "center/%s no-repeat" % {"Fit": "contain", "Crop": "cover"}.get(mode, "100% 100%")
                rect, at = n.get("ImageRectSize") or [0, 0], n.get("ImageRectOffset") or [0, 0]
                if rect[0] > 0 and rect[1] > 0:      # one cell of a sheet
                    sw, sh = png_size(n["Image"])
                    kx, ky = w / rect[0], h / rect[1]
                    fit = "%gpx %gpx/%gpx %gpx no-repeat" % (-at[0] * kx, -at[1] * ky, sw * kx, sh * ky)
                fill = gradient_css(n, col, a) or rgba(col, a)
                mask = "-webkit-mask:url(%s) %s;mask:url(%s) %s" % (uri, fit, uri, fit)
                cut = n.get("SliceCenter")
                if mode == "Slice" and cut and n["Image"].startswith("rbxasset://custom/"):      # 9 slices: the corners keep their size
                    sw, sh = png_size(n["Image"])
                    edges = (cut[1], sw - cut[2], sh - cut[3], cut[0])
                    scale = n.get("SliceScale", 1)
                    mask = "-webkit-mask-box-image:url(%s) %s fill / %s stretch" % (
                        uri, " ".join("%g" % e for e in edges), " ".join("%gpx" % (e * scale) for e in edges))
                inner = '<div style="position:absolute;inset:0;border-radius:inherit;background:%s;%s"></div>' % (fill, mask)
            elif "AvatarHeadShot" in n["Image"]:
                inner = ('<div style="position:absolute;inset:0;border-radius:inherit;overflow:hidden;background:linear-gradient(160deg,#6d7385,#343844)">'
                         '<svg viewBox="0 0 60 60" width="100%" height="100%"><circle cx="30" cy="24" r="11" fill="#c9cdd8"/>'
                         '<path d="M8 62a22 20 0 0 1 44 0z" fill="#c9cdd8"/></svg></div>')
        if cls in R.TEXT:
            inner += self.text(n, w, h)
        self.parts.append('<div class="g" style="%s">%s' % (";".join(st), inner))
        cx, cy = x, y
        for k in R.kids(n):
            self.node(k, cx, cy, depth + 1)
        self.parts.append("</div>")

    def text(self, n, w, h):
        raw = str(n.get("Text") or "")
        color = n.get("TextColor3") or [230, 230, 230]
        a = 1 - n.get("TextTransparency", 0)
        if not raw and n.get("ClassName") == "TextBox":
            raw, color, a = str(n.get("PlaceholderText") or ""), [120, 120, 126], a
        if not raw.strip() or a <= 0: return ""
        size = n.get("TextSize", 14)
        weight = {"Bold": 700, "Medium": 500}.get(weight3(n), 400)
        xa = {"Left": "flex-start", "Center": "center", "Right": "flex-end"}.get(n.get("TextXAlignment", "Center"), "center")
        ta = {"Left": "left", "Center": "center", "Right": "right"}.get(n.get("TextXAlignment", "Center"), "center")
        ya = {"Top": "flex-start", "Center": "center", "Bottom": "flex-end"}.get(n.get("TextYAlignment", "Center"), "center")
        wrap = "pre-wrap" if n.get("TextWrapped") else "pre"
        cut = "overflow:hidden;text-overflow:ellipsis;" if n.get("TextTruncate") == "AtEnd" else ""
        lh = (n.get("LineHeight") or 1) * size
        paint = "color:%s;" % rgba(color, a)
        grad = gradient_css(n, color, a)
        if grad:
            paint = "color:transparent;background:%s;-webkit-background-clip:text;background-clip:text;" % grad
        return ('<div class="t" style="justify-content:%s;align-items:%s;text-align:%s"><span style="font-weight:%d;font-size:%gpx;'
                'line-height:%gpx;%swhite-space:%s;%smax-width:100%%">%s</span></div>'
                % (xa, ya, ta, weight, size, lh * 1.0, paint, wrap, cut, rich(raw, n.get("RichText"))))


def font_face():
    rules = []
    for weight in ("400", "500", "700"):
        data = base64.b64encode(open(os.path.join(ASSETS, "ubuntu-latin-%s-normal.woff2" % weight), "rb").read()).decode()
        rules.append("@font-face{font-family:U;font-weight:%s;src:url(data:font/woff2;base64,%s) format('woff2')}" % (weight, data))
    return "".join(rules)


FONTS = None
CUT = []
SLACK = float(os.environ.get("CUT_SLACK", "2"))


def find_cuts(n, path="", shown=True):
    """Text the lib cuts short ("Refr…") although the words would fit if its box were measured with the real font."""
    if n.get("Visible", True) is False or "_r" not in n: return
    path = path + "/" + str(n.get("Name"))
    if n.get("ClassName") in R.TEXT and n.get("TextTruncate") == "AtEnd" and not n.get("TextWrapped"):
        text = R.plain(str(n.get("Text") or ""), n.get("RichText"))
        if text.strip():
            need = ubuntu_w(text, n.get("TextSize", 14), weight3(n))
            have = n["_r"][2]
            # (a label with less than a couple of pixels to spare is cut in the game: Roblox lays glyphs on whole
            # pixels, a little wider than the measured sum)
            if need > have - SLACK and have > 0 and len(text) < 60:
                CUT.append((text, need, have, path))
    for k in R.kids(n): find_cuts(k, path)


def page_html(tree):
    global FONTS
    FONTS = FONTS or font_face()
    lay = R.Layout()
    tree["_w"], tree["_h"] = R.VIEW
    for k in R.kids(tree): lay.measure(k, *R.VIEW)
    lay.children(tree, 0, 0, *R.VIEW)
    main = next((k for k in R.kids(tree) if k.get("Name") == "Window" and "_r" in k), None)
    x, y, w, h = main["_r"] if main else (0, 0, *R.VIEW)
    pad = 18
    if main: find_cuts(main)
    out = Html()
    for k in R.kids(tree):
        if k.get("Name") in ("Window", "Dock"):
            out.node(k, x - pad, y - pad)
    backdrop = "radial-gradient(120% 90% at 30% 20%,#3b4350,#1b1f26 60%,#121418)"
    if os.environ.get("UI_BACKDROP") and os.path.exists(os.environ["UI_BACKDROP"]):
        backdrop = "url(data:image/png;base64,%s) center/cover" % base64.b64encode(open(os.environ["UI_BACKDROP"], "rb").read()).decode()
    css = ("*{box-sizing:border-box;margin:0;padding:0}body{width:%dpx;height:%dpx;overflow:hidden;font-family:U,sans-serif}" % (w + pad * 2, h + pad * 2)
           + "body:before{content:'';position:fixed;inset:-20px;background:" + backdrop + ";filter:blur(6px)}"
           + ".g{position:absolute}.t{position:absolute;inset:0;display:flex;overflow:visible}span{-webkit-font-smoothing:antialiased}")
    return ("<!doctype html><html><head><meta charset=utf-8><style>%s%s</style></head><body>%s</body></html>"
            % (FONTS, css, "".join(out.parts))), (w + pad * 2, h + pad * 2)


def load(path):
    SNAP_FOLDER["path"] = os.path.dirname(path)
    raw = re.sub(r"(?<=[\[,])(-?)(inf|nan)\b", lambda m: m.group(1) + ("1e9" if m.group(2) == "inf" else "0"), open(path).read())
    return json.loads(raw)


if __name__ == "__main__":
    from playwright.sync_api import sync_playwright
    folder = sys.argv[1] if len(sys.argv) > 1 else "/tmp/snap/map"
    only = set(sys.argv[2:])
    files = [f for f in sorted(glob.glob(folder + "/*.json")) if not only or os.path.basename(f)[:-5] in only]
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
        ctx = browser.new_context(device_scale_factor=2, viewport={"width": 1000, "height": 700})
        tab = ctx.new_page()
        for f in files:
            doc, (w, h) = page_html(load(f))
            tab.set_viewport_size({"width": int(w), "height": int(h)})
            tab.set_content(doc)
            tab.wait_for_timeout(80)
            tab.screenshot(path=f[:-5] + ".png")
            print("wrote", f[:-5] + ".png")
            for text, need, have, path in CUT:
                print("   cut: %-28r needs %.0f px, has %.0f   %s" % (text, need, have, path[-90:]))
            CUT.clear()
        browser.close()
