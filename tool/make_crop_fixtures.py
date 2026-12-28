"""Synthetic photos for the native crop's on-device test: four coloured
quadrants as displayed (red, green / blue, yellow), stored under each EXIF
orientation. No person, no document. Needs Pillow:
python3 tool/make_crop_fixtures.py example/integration_test/fixtures
"""
import sys
from pathlib import Path
from PIL import Image, ImageOps

COLOURS = [(220, 30, 30), (30, 200, 30), (30, 30, 220), (230, 220, 30)]
# What turns the displayed picture into the stored one, per orientation.
STORE = {1: None, 2: Image.Transpose.FLIP_LEFT_RIGHT, 3: Image.Transpose.ROTATE_180,
         4: Image.Transpose.FLIP_TOP_BOTTOM, 5: Image.Transpose.TRANSPOSE,
         6: Image.Transpose.ROTATE_90, 7: Image.Transpose.TRANSVERSE,
         8: Image.Transpose.ROTATE_270}


def shown(w, h):
    im = Image.new("RGB", (w, h))
    for i, c in enumerate(COLOURS):
        x, y = (i % 2) * w // 2, (i // 2) * h // 2
        im.paste(c, (x, y, x + w // 2, y + h // 2))
    return im


def write(path, w, h, o):
    im = shown(w, h)
    stored = im if STORE[o] is None else im.transpose(STORE[o])
    exif = Image.Exif()
    exif[0x0112] = o
    stored.save(path, "JPEG", quality=92, exif=exif.tobytes())
    back = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    assert back.size == (w, h), (path, back.size)
    for i, c in enumerate(COLOURS):
        px = back.getpixel(((i % 2) * w // 2 + w // 4, (i // 2) * h // 2 + h // 4))
        assert all(abs(a - b) < 12 for a, b in zip(px, c)), (path, i, px)


out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
for o in range(1, 9):
    write(out / f"o{o}.jpg", 240, 160, o)
# A camera-sized shot, turned: the decoder must sample, not load it whole.
write(out / "big6.jpg", 4000, 3000, 6)
print("ok")
