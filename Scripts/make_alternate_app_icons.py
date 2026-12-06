"""Usage: python3 Scripts/make_alternate_app_icons.py App/Assets.xcassets/AppIcon.appiconset/Icon.png App/Assets.xcassets

Recolours Sure's official icon: background, 'su' and 're' each get a new colour.
Antialiased edges keep their coverage by projecting each pixel onto its layer."""
import json, os, sys
from PIL import Image

src, assets = sys.argv[1], sys.argv[2]
BG, SU, RE = (209, 250, 223), (141, 141, 141), (96, 169, 68)
SPLIT = 531  # the empty band between the two rows of letters

def hx(s): return tuple(int(s[i:i+2], 16) for i in (0, 2, 4))

VARIANTS = {
    "Night":  ("0E1A11", "E6ECE7", "7DD05F"),
    "Paper":  ("FFFFFF", "1B1D1F", "60A944"),
    "Forest": ("60A944", "1C3A14", "FFFFFF"),
    "Mono":   ("1B1D1F", "8D8D8D", "FFFFFF"),
    "Ocean":  ("D6E8FF", "8D8D8D", "1D5FD6"),
    "Sunset": ("FFE4D1", "8D8D8D", "E0662B"),
    "Lilac":  ("EBDFFF", "8D8D8D", "7C4DDB"),
}

im = Image.open(src).convert("RGB")
w, h = im.size
px = im.load()
cov = []  # coverage of the letter layer per pixel
for y in range(h):
    fg = SU if y < SPLIT else RE
    d = [f - b for f, b in zip(fg, BG)]
    dd = sum(v * v for v in d)
    row = []
    for x in range(w):
        p = px[x, y]
        a = sum((c - b) * v for c, b, v in zip(p, BG, d)) / dd
        row.append(min(1.0, max(0.0, a)))
    cov.append(row)

def write_set(folder, name, image, contents):
    os.makedirs(folder, exist_ok=True)
    image.save(os.path.join(folder, name))
    json.dump(contents, open(os.path.join(folder, "Contents.json"), "w"), indent=2)

for name, (bg, su, re) in VARIANTS.items():
    bg, su, re = hx(bg), hx(su), hx(re)
    out = Image.new("RGB", (w, h))
    op = out.load()
    for y in range(h):
        fg = su if y < SPLIT else re
        for x in range(w):
            a = cov[y][x]
            op[x, y] = tuple(round(b + (f - b) * a) for b, f in zip(bg, fg))
    write_set(f"{assets}/AppIcon-{name}.appiconset", "Icon.png", out, {
        "images": [{"filename": "Icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    })

# Small previews for the picker: iOS cannot load an app icon set as an image.
os.makedirs(f"{assets}/AppIconPreviews", exist_ok=True)
json.dump({"info": {"author": "xcode", "version": 1}}, open(f"{assets}/AppIconPreviews/Contents.json", "w"), indent=2)
for name in ["Sure"] + list(VARIANTS):
    path = src if name == "Sure" else f"{assets}/AppIcon-{name}.appiconset/Icon.png"
    small = Image.open(path).convert("RGB").resize((180, 180), Image.LANCZOS)
    write_set(f"{assets}/AppIconPreviews/AppIconPreview-{name}.imageset", "Preview.png", small, {
        "images": [{"filename": "Preview.png", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
    })
