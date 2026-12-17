"""Visual regression check: compares page renders (tests/ui_render.py --png on a tests/snap.sh dump) with the reference
images in tests/visual/ref and writes a picture of every page that changed.

    python3 tests/visual.py /tmp/snap/map            compare (exit 1 when a page changed)
    python3 tests/visual.py /tmp/snap/map --update   take the current renders as the new references
    --ref visual/ref-dock                           another reference folder (under tests/): the dock-on-the-right set

A page counts as changed when more than --limit (default 0 %) of its pixels differ by more than a small tolerance. The
test runs on a mock clock, so a page renders the same every time and any change shows. For each changed page, <out>/<page>.png shows the
reference, the new render and the differing pixels in red side by side (out: --out, default /tmp/visual).
"""
import pathlib
import shutil
import sys

from PIL import Image, ImageChops

HERE = pathlib.Path(__file__).resolve().parent
REF = HERE / "visual" / "ref"  # (--ref picks another folder under tests/)
TOLERANCE = 24  # per channel, out of 255


def option(args, name, default):
    if name in args:
        i = args.index(name)
        value = args[i + 1]
        del args[i:i + 2]
        return value
    return default


def changed_mask(old, new):
    diff = ImageChops.difference(old, new).convert("L")
    return diff.point(lambda v: 255 if v > TOLERANCE else 0)


def picture(old, new, mask):
    width, height = old.size
    out = Image.new("RGB", (width * 3 + 20, height), (16, 16, 18))
    out.paste(old, (0, 0))
    out.paste(new, (width + 10, 0))
    marked = new.copy()
    marked.paste((255, 40, 40), (0, 0), mask)
    out.paste(Image.blend(new, marked, 0.8), (width * 2 + 20, 0))
    return out


def main():
    args = sys.argv[1:]
    update = "--update" in args
    if update:
        args.remove("--update")
    limit = float(option(args, "--limit", "0")) / 100
    out = pathlib.Path(option(args, "--out", "/tmp/visual"))
    global REF
    REF = HERE / option(args, "--ref", "visual/ref")
    folder = pathlib.Path(args[0] if args else "/tmp/snap/map")
    renders = sorted(folder.glob("*.png"))
    if not renders:
        sys.exit(f"no renders in {folder} (run tests/ui_render.py {folder} --png first)")

    if update:
        REF.mkdir(parents=True, exist_ok=True)
        for old in REF.glob("*.png"):
            old.unlink()
        for path in renders:
            shutil.copy(path, REF / path.name)
        print(f"{len(renders)} reference image(s) saved to {REF.relative_to(HERE.parent)}")
        return

    if out.exists():
        shutil.rmtree(out)
    changed, missing = [], []
    for path in renders:
        ref = REF / path.name
        if not ref.exists():
            missing.append(path.stem)
            continue
        old, new = Image.open(ref).convert("RGB"), Image.open(path).convert("RGB")
        if old.size != new.size:
            changed.append((path.stem, 1.0, f"size {old.size} -> {new.size}"))
            continue
        mask = changed_mask(old, new)
        count = sum(mask.histogram()[255:])
        share = count / (old.size[0] * old.size[1])
        if count and share >= limit:
            out.mkdir(parents=True, exist_ok=True)
            picture(old, new, mask).save(out / path.name)
            changed.append((path.stem, share, f"({count} px)"))
    gone = sorted(p.stem for p in REF.glob("*.png") if not (folder / p.name).exists())

    for page, share, note in changed:
        print(f"  CHANGED {page}: {share * 100:.3f} % of the pixels {note}".rstrip())
    for page in missing:
        print(f"  NEW {page}: no reference yet (--update)")
    for page in gone:
        print(f"  GONE {page}: has a reference but no render")
    print(f"[visual] {len(renders) - len(changed) - len(missing)} same, {len(changed)} changed"
          + (f" (pictures in {out})" if changed else ""))
    sys.exit(1 if changed or missing or gone else 0)


if __name__ == "__main__":
    main()
