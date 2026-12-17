"""Finds UI elements that land on a fraction of a pixel in snapshot dumps (tests/snap.sh), where Roblox draws text and
images blurred and 1 px lines faded.

    python3 tests/halfpixel.py /tmp/snap/map [--max N]

Each element is reported where the fraction starts (its parent sits on whole pixels). A text-measured width
(AutomaticSize) is only an estimate here, so a fraction that comes from one is not reported; neither are rotated
elements nor slider knobs. Exit status 1 when something is found
(more than --max, default 0).
"""
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ui_render as R  # noqa: E402

VISUAL = {"TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "Frame"}


def load(path):
    raw = re.sub(r"(?<=[\[,])(-?)(inf|nan)\b", lambda m: m.group(1) + ("1e9" if m.group(2) == "inf" else "0"), path.read_text())
    return json.loads(raw)


def fractional(value):
    return abs(value - round(value)) > 0.01


def estimated(node):
    """Whether node's size (or a child's, for AutomaticSize) comes from a text width estimate."""
    return node.get("AutomaticSize", "None") not in ("None", None) or node.get("TextScaled")


def drawn(node):
    cls = node.get("ClassName")
    if cls in ("TextLabel", "TextButton", "TextBox"):
        return bool(node.get("Text"))
    if cls in ("ImageLabel", "ImageButton"):
        return bool(node.get("Image")) and node.get("ImageTransparency", 0) < 1
    return node.get("BackgroundTransparency", 0) < 1


def scan(tree):
    lay = R.Layout()
    tree["_w"], tree["_h"] = R.VIEW
    for k in R.kids(tree):
        lay.measure(k, *R.VIEW)
    lay.children(tree, 0, 0, *R.VIEW)
    found = []

    def walk(node, path, parent_whole, listed_unsure):
        # (a rotated element is drawn off the pixel grid anyway; a slider knob sits wherever its value puts it)
        if node.get("Visible", True) is False or node.get("Rotation", 0) or node.get("Name") == "Knob":
            return
        here = path + [node.get("Name", "?")]
        rect = node.get("_r")
        whole = bool(rect) and not (fractional(rect[0]) or fractional(rect[1]))
        # report where a fraction starts (the parent sits on whole pixels), unless a text estimate decides it
        if rect and not whole and parent_whole and not listed_unsure and not estimated(node):
            if node.get("ClassName") in VISUAL and (drawn(node) or any(drawn(k) for k in R.kids(node))):
                x, y, w, h = rect
                found.append(("/".join(here[1:]), x, y, w, h))
        layout = R.child(node, "UIListLayout") or R.child(node, "UIGridLayout")
        unsure_kids = bool(layout) and any(estimated(k) for k in R.kids(node))
        for k in R.kids(node):
            walk(k, here, whole, unsure_kids)

    walk(tree, [], True, False)
    return found


def main():
    args = sys.argv[1:]
    limit = 0
    if "--max" in args:
        i = args.index("--max")
        limit = int(args[i + 1])
        del args[i:i + 2]
    folder = pathlib.Path(args[0] if args else "/tmp/snap/map")
    seen = {}
    for path in sorted(folder.glob("*.json")):
        for where, x, y, w, h in scan(load(path)):
            # one line per element, whichever page shows it first
            key = re.sub(r"\d+", "#", where)
            seen.setdefault(key, (path.stem, where, x, y, w, h))
    for page, where, x, y, w, h in seen.values():
        print(f"{page}: {where}  at ({x:g}, {y:g}) size {w:g}x{h:g}")
    print(f"{len(seen)} element(s) on a fraction of a pixel")
    sys.exit(1 if len(seen) > limit else 0)


if __name__ == "__main__":
    main()
