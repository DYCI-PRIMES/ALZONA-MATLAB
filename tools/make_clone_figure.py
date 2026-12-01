"""Make the award report's picture of ALZONA beside her 3D clone.

    python tools/make_clone_figure.py

Writes report/figures/alzona_real_and_clone_mano.png (Figure 3 of the report).
Left: a frame of the team's video of the real mano (30 Nov 2026, t = 8.0 s),
digital_twin/results/video_mano_top_real.png (a teammate's hand is masked grey
there; this crop leaves the mask out). Right: the twin's clone at the top of
its mano, seen from a camera fitted to the video,
digital_twin/results/alzona_clone_mano_top.png. Both pictures have the same
framing, so the same crop (in fractions of the picture) is used for both. Both pictures are scaled to the same height and put side by side.
Needs Pillow.
"""
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "digital_twin", "results")
FIG = os.path.join(ROOT, "report", "figures")

HEIGHT = 1000                        # every picture is scaled to this height (pixels)
GAP = 16                             # white gap between the two pictures (pixels)

# Mano pair: crop in fractions of the picture (left, top, right, bottom). The left
# 36 % of the video frame holds the grey mask over the teammate's hand.
MANO_CROP = (0.36, 0.027, 1.0, 0.90)


def crop_frac(im, f):
    w, h = im.size
    return im.crop((round(f[0] * w), round(f[1] * h), round(f[2] * w), round(f[3] * h)))




def to_height(im, h):
    return im.resize((round(im.width * h / im.height), h), Image.LANCZOS)


def pair(left, right, out):
    left, right = to_height(left, HEIGHT), to_height(right, HEIGHT)
    sheet = Image.new("RGB", (left.width + GAP + right.width, HEIGHT), "white")
    sheet.paste(left, (0, 0))
    sheet.paste(right, (left.width + GAP, 0))
    os.makedirs(FIG, exist_ok=True)
    sheet.save(out, optimize=True)
    print(f"{os.path.relpath(out, ROOT)}: {sheet.width} x {sheet.height} px")


def main():
    real = Image.open(os.path.join(RES, "video_mano_top_real.png")).convert("RGB")
    clone = Image.open(os.path.join(RES, "alzona_clone_mano_top.png")).convert("RGB")
    pair(crop_frac(real, MANO_CROP), crop_frac(clone, MANO_CROP),
         os.path.join(FIG, "alzona_real_and_clone_mano.png"))



if __name__ == "__main__":
    main()
