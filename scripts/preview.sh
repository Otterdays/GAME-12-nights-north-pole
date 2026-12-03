#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PATH="$HOME/.rokit/bin:$PATH"

echo "==> Exporting scene from real Luau builders (Lune)"
lune run scripts/export_scene

echo "==> Rendering 6 diagnostic 3D views (Blender Cycles)"
blender --background --python scripts/render_scene.py

echo "==> Building contact sheet (Pillow)"
python3 - <<'PY'
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

out_dir = Path("preview")
shots = json.loads((out_dir / "shots.json").read_text())
sample = Image.open(out_dir / shots[0]["file"])
w, h = sample.size
cols, rows = 2, (len(shots) + 1) // 2
pad, banner_h = 12, 34

sheet = Image.new(
    "RGB",
    (cols * w + (cols + 1) * pad, rows * (h + banner_h) + (rows + 1) * pad),
    (14, 22, 38),
)
draw = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 20)
except OSError:
    font = ImageFont.load_default()

for idx, entry in enumerate(shots):
    r, c = divmod(idx, cols)
    x = pad + c * (w + pad)
    y = pad + r * (h + banner_h + pad)
    img = Image.open(out_dir / entry["file"]).convert("RGB")
    sheet.paste(img, (x, y + banner_h))
    draw.text((x + 6, y + 6), entry["label"], fill=(255, 212, 108), font=font)

sheet.save(out_dir / "contact_sheet.png")
print("Saved preview/contact_sheet.png")
PY
