#!/usr/bin/env python3
"""Генерирует resources/AppIcon.icns (1024px иконка + iconset) через Pillow и iconutil."""
import math, os, shutil, subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "resources" / "AppIcon.icns"
S = 1024

def main():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    bg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    r = 225
    top, bot = (44, 52, 68), (24, 28, 38)
    grad = Image.new("RGBA", (S, S))
    gd = ImageDraw.Draw(grad)
    for y in range(S):
        t = y / (S - 1)
        c = tuple(int(top[i] * (1 - t) + bot[i] * t) for i in range(3)) + (255,)
        gd.line([(0, y), (S, y)], fill=c)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=r, fill=255)
    bg.paste(grad, (0, 0), mask)
    img = Image.alpha_composite(img, bg)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([8, 8, S - 9, S - 9], radius=r - 8, outline=(255, 255, 255, 28), width=6)

    cx, cy, R, w = S // 2, S // 2, 330, 52
    box = [cx - R, cy - R, cx + R, cy + R]
    d.arc(box, start=0, end=360, fill=(255, 255, 255, 38), width=w)
    d.arc(box, start=-90, end=180, fill=(255, 159, 10, 255), width=w)
    for ang in (-90, 180):
        a = math.radians(ang)
        x, y = cx + R * math.cos(a), cy + R * math.sin(a)
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=(255, 159, 10, 255))

    f1 = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 210)
    txt = "25:00"
    b = d.textbbox((0, 0), txt, font=f1)
    d.text((cx - (b[2] - b[0]) / 2 - b[0], cy - (b[3] - b[1]) / 2 - b[1] - 8),
           txt, font=f1, fill=(255, 255, 255, 255))
    f2 = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 64)
    t2 = "ТАЙМЕР"
    b2 = d.textbbox((0, 0), t2, font=f2)
    d.text((cx - (b2[2] - b2[0]) / 2 - b2[0], cy + 165), t2, font=f2, fill=(190, 200, 215, 235))

    tmp = ROOT / "build" / "icon-src"
    tmp.mkdir(parents=True, exist_ok=True)
    png = tmp / "icon-1024.png"
    img.save(png)
    iset = tmp / "AppIcon.iconset"
    if iset.exists():
        shutil.rmtree(iset)
    iset.mkdir()
    for sz in (16, 32, 128, 256, 512):
        for scale, suffix in ((1, ""), (2, "@2x")):
            px = sz * scale
            out = iset / f"icon_{sz}x{sz}{suffix}.png"
            subprocess.run(["sips", "-z", str(px), str(px), str(png), "--out", str(out)],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    subprocess.run(["iconutil", "-c", "icns", str(iset), "-o", str(OUT)], check=True)
    print("saved", OUT)

if __name__ == "__main__":
    main()
