"""Make the award report's picture of ALZONA beside her 3D clone.

    python tools/make_clone_figure.py

Left: the team's photo of the real robot (digital_twin/data/photos_2026-11-28/5.jpg,
28 Nov 2026), cut to the robot. Right: the twin's Simscape Multibody 3D picture at
rest (digital_twin/results/simscape_rest.png), cut to the robot (the title and the
angle lines are left out). Both are scaled to the same height and put side by side.
Writes report/figures/alzona_real_and_clone.png. Needs Pillow.
"""
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PHOTO = os.path.join(ROOT, "digital_twin", "data", "photos_2026-11-28", "5.jpg")
CLONE = os.path.join(ROOT, "digital_twin", "results", "simscape_rest.png")
OUT = os.path.join(ROOT, "report", "figures", "alzona_real_and_clone.png")

PHOTO_BOX = (560, 395, 1055, 1815)   # the robot in the photo (pixels: left, top, right, bottom), found by eye
HEIGHT = 1000                        # both pictures are scaled to this height (pixels)
GAP = 16                             # white gap between them (pixels)


def robot_box(im, top=40, bottom=1300, diff=40, pad=12):
    """The box around everything that differs from the plain background of a 3D picture.
    Only rows top..bottom are searched, so the title and the angle lines are left out."""
    rgb = im.convert("RGB")
    w, h = rgb.size
    bg = rgb.getpixel((5, h // 2))
    px = rgb.load()
    xs, ys = [], []
    for y in range(top, min(bottom, h)):
        for x in range(0, w, 2):
            p = px[x, y]
            if max(abs(p[0] - bg[0]), abs(p[1] - bg[1]), abs(p[2] - bg[2])) > diff:
                xs.append(x)
                ys.append(y)
    return (max(min(xs) - pad, 0), max(min(ys) - pad, 0), min(max(xs) + pad, w), min(max(ys) + pad, h))


def to_height(im, h):
    return im.resize((round(im.width * h / im.height), h), Image.LANCZOS)


def main():
    photo = to_height(Image.open(PHOTO).convert("RGB").crop(PHOTO_BOX), HEIGHT)
    clone_im = Image.open(CLONE).convert("RGB")
    clone = to_height(clone_im.crop(robot_box(clone_im)), HEIGHT)
    sheet = Image.new("RGB", (photo.width + GAP + clone.width, HEIGHT), "white")
    sheet.paste(photo, (0, 0))
    sheet.paste(clone, (photo.width + GAP, 0))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    sheet.save(OUT, optimize=True)
    print(f"{os.path.relpath(OUT, ROOT)}: {sheet.width} x {sheet.height} px")


if __name__ == "__main__":
    main()
