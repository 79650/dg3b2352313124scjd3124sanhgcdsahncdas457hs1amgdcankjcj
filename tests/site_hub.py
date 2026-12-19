"""The hub for the website: every page of a tests/snap.sh snapshot drawn as HTML (tests/ui_html.py, so it is the real
window, not a copy) in one file, with the sidebar switching pages and the switches flipping.

    python3 tests/site_hub.py /tmp/snap/map out.html [Tab_Page ...]   (first page listed opens first; default: all)
"""
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ui_html as U

ICONS = {}
# every icon as a small dot in its colour (the game's filled icon sheet is not on the site)
DOT = U.svg_uri('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><circle cx="12" cy="12" r="4.5" fill="black"/></svg>')
_icon_uri = U.icon_uri
U.icon_uri = lambda image: (_icon_uri(image) if image.startswith("rbxasset://custom/")
                            else None if image.startswith("rbxthumb://") else DOT)  # (avatars keep their plain disc)


def iconize(part):
    """Each icon once, as a CSS variable: a page repeats the same few icons hundreds of times."""
    def swap(m):
        uri = m.group(1)
        name = ICONS.setdefault(uri, "--i%d" % len(ICONS))
        return "var(%s)" % name
    return re.sub(r"url\((data:image/[^)]+)\)", swap, part)


class Named(U.Html):
    """ui_html's boxes, each with its gui's name (the page's script finds the sidebar and the switches by it)."""

    def text(self, n, w, h):
        """ui_html's text, inside its UIPadding (a search box's words start where the game starts them) and a touch
        smaller: Inter runs about 6 % wider than Ubuntu, so the lib's boxes fit it."""
        out = super().text(n, w, h)
        if not out: return out
        out = re.sub(r"font-size:([\d.]+)px", lambda m: "font-size:%.2fpx" % (float(m.group(1)) * 0.94), out)
        l, t, r, b = U.R.padding(n, w, h)
        if l or t or r or b:
            out = out.replace('<div class="t" style="', '<div class="t" style="padding:%gpx %gpx %gpx %gpx;' % (t, r, b, l), 1)
        return out

    SKIP = {"SmoothEdge"}  # (a sliced rim image Roblox draws as a thin edge; as a plain mask it covers the window)

    def node(self, n, px, py, depth=0):
        if n.get("Name") in self.SKIP: return
        start = len(self.parts)
        super().node(n, px, py, depth)
        if len(self.parts) > start and self.parts[start].startswith('<div class="g"'):
            name = str(n.get("Name") or "").replace('"', "")
            tag = '<div class="g%s" data-n="%s"%s' % (" sf" if n.get("ClassName") == "ScrollingFrame" else "", name,
                                                     ' data-hide="1"' if n.get("_hide") else "")
            self.parts[start] = self.parts[start].replace('<div class="g"', tag, 1)


def dot_icons(n):
    """A card whose icon the lib could not load (empty Image) gets its dot too, like every other card."""
    if n.get("Name") == "CardIcon" and not n.get("Image"):
        n["Image"] = "rbxassetid://0"
    if n.get("Name") in ("FillSpacer", "BalanceSpacer", "MatchSpacer"):  # (sized in da game to match da other column; here they only leave a hole)
        n["Visible"] = False
    if n.get("Name") == "Switch":  # (a checkbox's tick, off: drawn hidden so a click can show it)
        for k in n.get("kids", []):
            if k.get("Name") == "Tick" and k.get("Visible") is False:
                k["Visible"], k["_hide"] = True, True
    if n.get("Name") in ("Segments", "PillLayer"):  # (their width cap moves da buttons off da pills drawn under them)
        n["kids"] = [k for k in n.get("kids", []) if k.get("ClassName") != "UISizeConstraint"]
    for k in n.get("kids", []): dot_icons(k)


def window(tree):
    dot_icons(tree)
    lay = U.R.Layout()
    tree["_w"], tree["_h"] = U.R.VIEW
    for k in U.R.kids(tree): lay.measure(k, *U.R.VIEW)
    lay.children(tree, 0, 0, *U.R.VIEW)
    main = next((k for k in U.R.kids(tree) if k.get("Name") == "Window" and "_r" in k), None)
    x, y, w, h = main["_r"]
    out = Named()
    for k in U.R.kids(tree):
        if k.get("Name") == "Window":
            out.node(k, x, y)
    return iconize("".join(out.parts)), (w, h)


def site_font():
    """Inter for the site (the game's Ubuntu looks soft at these small sizes in a browser); the layout keeps the lib's
    measures, the text boxes centre or end it like the game does."""
    import base64
    rules = []
    for weight in ("400", "500", "700"):
        path = os.path.join(U.ASSETS, "inter", "inter-latin-%s-normal.woff2" % weight)
        data = base64.b64encode(open(path, "rb").read()).decode()
        rules.append("@font-face{font-family:U;font-weight:%s;src:url(data:font/woff2;base64,%s) format('woff2')}" % (weight, data))
    return "".join(rules)


def tab_groups(tree):
    """The cards of the open page with tabs in their title row: (card, [buttons], {name: section})."""
    def find(n, name):
        if n.get("Name") == name: return n
        for k in n.get("kids", []):
            r = find(k, name)
            if r: return r
    pages = find(tree, "Pages")
    page = next((k for k in (pages or {}).get("kids", []) if k.get("ClassName") == "ScrollingFrame" and k.get("Visible", True)), None)
    out = []

    def walk(n):
        heading = next((k for k in n.get("kids", []) if k.get("Name") == "Heading"), None)
        tabs = heading and next((k for k in heading.get("kids", []) if k.get("Name") == "Tabs"), None)
        seg = tabs and next((k for k in tabs.get("kids", []) if k.get("Name") == "Segment"), None)
        if seg:
            buttons = [k for k in seg.get("kids", []) if k.get("ClassName") == "TextButton"]
            sections = {k["Name"][8:]: k for k in n.get("kids", []) if str(k.get("Name", "")).startswith("Section_")}
            if buttons and all(b.get("Name") in sections for b in buttons):
                out.append((n, buttons, sections))
        for k in n.get("kids", []): walk(k)
    if page: walk(page)
    return out


def select(group, name):
    """The card's tab `name` chosen: its section shown, its button in the chosen look."""
    card, buttons, sections = group
    on = next(b for b in buttons if b.get("BackgroundTransparency", 1) < 1)
    off = next((b for b in buttons if b is not on), on)
    look_on = {k: on.get(k) for k in ("BackgroundTransparency", "BackgroundColor3", "TextColor3")}
    look_off = {k: off.get(k) for k in ("BackgroundTransparency", "BackgroundColor3", "TextColor3")}
    for b in buttons:
        b.update(look_on if b["Name"] == name else look_off)
    for key, sec in sections.items():
        sec["Visible"] = key == name


def main():
    folder, target = sys.argv[1], sys.argv[2]
    names = sys.argv[3:] or [os.path.basename(f)[:-5] for f in sorted(glob.glob(folder + "/*.json"))]
    views, size = [], None
    import copy
    for i, name in enumerate(names):
        tree = U.load(os.path.join(folder, name + ".json"))
        tab, _, page = name.partition("_")
        page = (page or tab).replace("_", " ")  # (RC_Shop is da RC Shop page)
        variants = [("", "", tree)]
        for gi, group in enumerate(tab_groups(tree)):
            for b in group[1]:
                if b.get("BackgroundTransparency", 1) < 1: continue  # (da one open already: da page itself)
                other = copy.deepcopy(tree)
                select(tab_groups(other)[gi], b["Name"])
                variants.append((group[0]["Name"], b["Name"], other))
        for card, sel, t in variants:
            body, wh = window(t)
            size = size or wh
            views.append('<section class="v" data-tab="%s" data-page="%s" data-card="%s" data-sel="%s"%s>%s</section>'
                         % (tab, page, card.replace('"', ""), sel, "" if not views else " hidden", body))
    fonts = site_font()
    icons = ":root{%s}" % ";".join("%s:url(%s)" % (v, k) for k, v in ICONS.items())
    w, h = size
    doc = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Qustah hub</title>
<style>%s%s
*{box-sizing:border-box;margin:0;padding:0}
html,body{background:transparent;overflow:hidden;font-family:U,sans-serif}:root{color-scheme:dark}
#fit{width:%dpx;height:%dpx;position:relative;transform-origin:0 0}
.v{position:absolute;inset:0}.v[hidden]{display:none}[data-hide]{display:none}
.g{position:absolute}.t{position:absolute;inset:0;display:flex;overflow:visible}span{-webkit-font-smoothing:antialiased}
.t span{letter-spacing:-.01em;line-height:1.2!important}  /* (Inter runs wider nd taller than Ubuntu: kept in da lib's boxes) */
.g{pointer-events:none}
.sf{overflow-y:auto!important;overflow-x:hidden!important;pointer-events:auto;scrollbar-width:thin;scrollbar-color:#3a3c42 transparent}
[data-n="SideList"] [data-n$="Tab"],[data-n="SideList"] [data-n$="Page"],[data-n="Strip"] [data-n],[data-n="Switch"],.g:has(> [data-n="Switch"]){pointer-events:auto;cursor:pointer}
[data-n="Segment"] > [data-n]{pointer-events:auto;cursor:pointer}
[data-n="SideList"] [data-n] *,[data-n="Switch"] *,[data-n="Segment"] [data-n] *{pointer-events:none}
</style></head><body><div id="fit">%s</div>
<script>
{
  const W = %d, H = %d, fit = document.getElementById("fit");
  const scale = () => { const s = Math.min(1, innerWidth / W); fit.style.transform = "scale(" + s + ")"; document.body.style.height = H * s + "px"; parent.postMessage({ hubHeight: H * s }, "*"); };
  addEventListener("resize", scale); scale();
  setTimeout(scale, 300); setTimeout(scale, 1500); // (the page around it may not listen yet)
  const views = [...document.querySelectorAll(".v")];
  const pristine = new Map(views.map(v => [v, v.cloneNode(true)])); // (card tabs copy from these, untouched)
  const show = (tab, page) => {
    const v = views.find(x => x.dataset.tab === tab && (!page || x.dataset.page === page) && !x.dataset.card);
    if (!v) return;
    views.forEach(x => (x.hidden = x !== v));
  };
  // sidebar entries with no page in dis file (only some pages built): not clickable
  const pages = new Set(views.map(x => x.dataset.page)), tabs = new Set(views.map(x => x.dataset.tab));
  document.querySelectorAll('[data-n="SideList"] [data-n$="Tab"],[data-n="SideList"] [data-n$="Page"]').forEach(el => {
    const n = el.dataset.n, ok = n.endsWith("Tab") ? tabs.has(n.slice(0, -3)) : pages.has(n.slice(0, -4));
    if (!ok) el.style.pointerEvents = "none";
  });
  const OFF = "rgba(63,63,66,1.000)", ON = "rgba(99,99,103,1.000)";
  document.addEventListener("click", e => {
    const sw = e.target.closest('[data-n="Switch"]') || e.target.closest('.g:has(> [data-n="Switch"])')?.querySelector(':scope > [data-n="Switch"]');
    if (sw) {
      const tick = sw.querySelector(':scope > [data-n="Tick"]');
      if (tick) { // a checkbox: da tick nd da filled box
        const on = !!tick.dataset.hide;
        if (on) delete tick.dataset.hide; else tick.dataset.hide = "1";
        sw.style.background = on ? "rgba(177,178,183,1.000)" : "rgba(42,42,45,1.000)";
        return;
      }
      const knob = sw.querySelector('[data-n="Knob"]');
      const on = !sw.style.background.includes("99, 99, 103") && !sw.style.background.includes("99,99,103");
      sw.style.background = on ? ON : OFF;
      if (knob) knob.style.left = on ? "18px" : "2px";
      return;
    }
    const seg = e.target.closest('[data-n="Segment"] > [data-n]');
    if (seg) { // a card's tab: only dat card swaps to da view wit dat tab open, da other cards keep theirs
      const cur = views.find(x => !x.hidden);
      const cardEl = seg.closest('[data-n="Heading"]').parentElement, card = cardEl.dataset.n;
      const same = v => v.dataset.page === cur.dataset.page && v.dataset.tab === cur.dataset.tab;
      const src = views.find(x => same(x) && x.dataset.card === card && x.dataset.sel === seg.dataset.n) || views.find(x => same(x) && !x.dataset.card);
      const q = root => [...root.querySelectorAll('[data-n="' + CSS.escape(card) + '"]')].filter(el => el.querySelector(':scope > [data-n="Heading"]'));
      const fresh = q(pristine.get(src))[q(cur).indexOf(cardEl)];
      if (!fresh) return;
      const next = fresh.cloneNode(true), px = el => parseFloat(el.style.top) || 0, h = el => parseFloat(el.style.height) || 0;
      const d = h(next) - h(cardEl), col = cardEl.parentElement;
      cardEl.replaceWith(next);
      if (d) { // a taller or shorter card pushes da ones under it in its column
        for (const sib of col.children) if (sib !== next && px(sib) > px(next)) sib.style.top = px(sib) + d + "px";
        col.style.height = h(col) + d + "px";
        const cols = col.parentElement, content = cols.parentElement;
        const tall = Math.max(...[...cols.children].map(h)), grow = tall - h(cols);
        cols.style.height = tall + "px";
        if (content) content.style.height = h(content) + grow + "px";
      }
      return;
    }
    const strip = e.target.closest('[data-n="Strip"] [data-n]');
    if (strip) {
      const v = views.find(x => x.dataset.page === strip.dataset.n) || views.find(x => x.dataset.tab === strip.dataset.n);
      if (v) show(v.dataset.tab, v.dataset.page);
      return;
    }
    const nav = e.target.closest('[data-n$="Tab"],[data-n$="Page"]');
    if (!nav || !nav.closest('[data-n="SideList"]')) return;
    const n = nav.dataset.n;
    if (n.endsWith("Tab")) show(n.slice(0, -3));
    else {
      const page = n.slice(0, -4);
      const v = views.find(x => x.dataset.page === page);
      if (v) show(v.dataset.tab, page);
    }
  });
}
</script></body></html>""" % (fonts, icons, w, h, "".join(views), w, h)
    open(target, "w").write(doc)
    print("wrote %s: %d pages, %d icons, %.0f KB" % (target, len(views), len(ICONS), len(doc) / 1024))


if __name__ == "__main__":
    main()
