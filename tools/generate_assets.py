#!/usr/bin/env python3
"""Procedurally generate all textures + looped audio for Apex Vanta GP.

Run:  python3 tools/generate_assets.py
Requires: numpy, Pillow.  Outputs into textures/ and audio/ (committed to git,
so CI does not need to run this script).

All textures are original/procedural (no external assets), designed to match
the reference screenshots: warm wheat plains + lush forest rural highway.
"""
import math
import os
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "textures")
AUD = os.path.join(ROOT, "audio")
os.makedirs(TEX, exist_ok=True)
os.makedirs(AUD, exist_ok=True)
FONT_B = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONT_R = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"


def tile_noise(rng, h, w, power=1.6):
    """Seamless (periodic) smooth noise field in [0,1] via FFT filtering."""
    fy = np.fft.fftfreq(h)[:, None] * h
    fx = np.fft.rfftfreq(w)[None, :] * w
    amp = 1.0 / (1.0 + (fx * fx + fy * fy) ** (power / 2.0))
    amp[0, 0] = 0.0
    spec = (rng.normal(size=(h, w // 2 + 1)) + 1j * rng.normal(size=(h, w // 2 + 1))) * amp
    f = np.fft.irfft2(spec, s=(h, w))
    lo, hi = np.percentile(f, [1, 99])
    return np.clip((f - lo) / max(hi - lo, 1e-9), 0, 1)


def save(arr, name):
    Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8)).save(os.path.join(TEX, name))
    print("wrote", name)


# ---------------------------------------------------------------- road tile
def make_road():
    rng = np.random.default_rng(7)
    W, H = 1024, 1024
    n1 = tile_noise(rng, H, W, 1.4)
    n2 = tile_noise(rng, H, W, 0.7)
    n3 = tile_noise(rng, H, W, 2.4)
    img = np.zeros((H, W, 3), float)

    # muted sage-grey gravel shoulders (no brown dirt band)
    dirt = np.stack([
        0.30 + 0.12 * n1,
        0.33 + 0.12 * n1,
        0.20 + 0.09 * n2,
    ], axis=-1)
    asphalt = np.stack([
        0.19 + 0.12 * n1 + 0.05 * n3,
        0.20 + 0.12 * n1 + 0.05 * n3,
        0.22 + 0.12 * n1 + 0.05 * n3,
    ], axis=-1)
    # wheel-polish bands
    xs = np.linspace(0, 1, W)[None, :]
    for c in (0.33, 0.67):
        band = np.exp(-((xs - c) ** 2) / (2 * 0.055 ** 2))
        asphalt *= (1.0 - 0.22 * band[:, :, None])
    # tar patches
    yy, xx = np.mgrid[0:H, 0:W]
    for _ in range(6):
        cx, cy = rng.uniform(0.2, 0.8) * W, rng.uniform(0, H)
        rx, ry = rng.uniform(30, 80), rng.uniform(50, 110)
        m = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2 < 1
        asphalt[m] *= 0.86
    img[:] = dirt
    img[:, 173:851] = asphalt[:, 173:851]

    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(im, "RGBA")
    # gravel stones on shoulders (drawn wrapped in Y so the tile stays seamless)
    for _ in range(2200):
        x = rng.uniform(0, 170) if rng.random() < 0.5 else rng.uniform(855, 1023)
        y = rng.uniform(0, H)
        r = rng.uniform(1, 3.2)
        c = rng.choice([(158, 160, 128, 170), (112, 114, 92, 170), (136, 140, 108, 170)])
        for oy in (-H, 0, H):
            d.ellipse([x - r, y + oy - r, x + r, y + oy + r], fill=tuple(int(v) for v in c))
    # cracks (random walks inside asphalt)
    for _ in range(12):
        x, y = rng.uniform(200, 820), rng.uniform(0, H)
        pts = [(x, y)]
        a = rng.uniform(0, 6.28)
        for _i in range(rng.integers(6, 20)):
            a += rng.uniform(-0.5, 0.5)
            x += math.cos(a) * rng.uniform(8, 22)
            y += math.sin(a) * rng.uniform(8, 22)
            pts.append((x, y))
        d.line(pts, fill=(12, 12, 14, 85), width=1)
    # worn white edge lines
    wear = tile_noise(rng, H, W, 2.0)
    for x0, x1 in [(188, 203), (821, 836)]:
        line = np.ones((H, x1 - x0, 3)) * np.array([0.88, 0.88, 0.84])
        m = wear[:, x0:x1]
        line *= (0.78 + 0.22 * m)[:, :, None]
        im_arr = np.array(im).astype(float) / 255.0
        im_arr[:, x0:x1] = line
        im = Image.fromarray((np.clip(im_arr, 0, 1) * 255).astype(np.uint8))
        d = ImageDraw.Draw(im, "RGBA")
    # centre dash (top ~46% of the 24 m tile)
    dash = np.ones((470, 20, 3)) * np.array([0.88, 0.88, 0.84])
    dash *= (0.78 + 0.22 * wear[:470, 502:522])[:, :, None]
    im_arr = np.array(im).astype(float) / 255.0
    im_arr[0:470, 502:522] = dash
    im = Image.fromarray((np.clip(im_arr, 0, 1) * 255).astype(np.uint8))
    im.save(os.path.join(TEX, "road_tile.png"))
    print("wrote road_tile.png")

    # tangent-space normal map derived from the luminance height field
    height = (0.5 * n1 + 0.5 * n3)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1))
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0))
    strength = 2.2
    nx, ny, nz = -gx * strength, gy * strength, np.ones_like(gx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm = np.stack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5], axis=-1)
    save(nrm, "road_normal.png")


# ------------------------------------------------------------ ground detail
def make_ground():
    rng = np.random.default_rng(21)
    W = H = 512
    n1 = tile_noise(rng, H, W, 1.8)
    n2 = tile_noise(rng, H, W, 0.9)
    base = np.stack([
        0.86 + 0.14 * n1,
        0.90 + 0.10 * n1,
        0.80 + 0.16 * n2,
    ], axis=-1)
    im = Image.fromarray((np.clip(base, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(im, "RGBA")
    for _ in range(7000):  # tiny grass flecks, wrapped
        x, y = rng.uniform(0, W), rng.uniform(0, H)
        ln = rng.uniform(3, 9)
        col = rng.choice([(90, 120, 60, 160), (140, 150, 90, 150), (70, 95, 45, 160)])
        for oy in (-H, 0, H):
            d.line([x, y + oy, x + rng.uniform(-2, 2), y + oy - ln], fill=tuple(int(v) for v in col), width=1)
    im.save(os.path.join(TEX, "ground_detail.png"))
    print("wrote ground_detail.png")


# --------------------------------------------------------------------- bark
def make_bark():
    rng = np.random.default_rng(33)
    W = H = 256
    n1 = tile_noise(rng, H, W, 1.2)
    base = np.stack([0.30 + 0.30 * n1, 0.20 + 0.20 * n1, 0.12 + 0.12 * n1], axis=-1)
    im = Image.fromarray((np.clip(base, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(im, "RGBA")
    for _ in range(70):  # vertical fissures
        x = rng.uniform(0, W)
        y = rng.uniform(-40, H)
        pts = []
        for i in range(7):
            pts.append((x + rng.uniform(-4, 4), y + i * 18))
        for oy in (-H, 0, H):
            d.line([(px, py + oy) for px, py in pts], fill=(38, 24, 14, 180), width=int(rng.uniform(2, 5)))
    for _ in range(5):  # knots
        x, y = rng.uniform(20, W - 20), rng.uniform(20, H - 20)
        for r in (10, 7, 4):
            d.ellipse([x - r, y - r * 1.4, x + r, y + r * 1.4], outline=(45, 28, 16, 200), width=2)
    im.save(os.path.join(TEX, "bark.png"))
    print("wrote bark.png")


# -------------------------------------------------------------------- leaves
def leaf_poly(cx, cy, ln, wd, ang):
    pts = []
    for i in range(9):
        t = i / 8.0
        wdt = math.sin(t * math.pi) * wd * 0.5
        lx, ly = -wdt, t * ln
        pts.append((cx + lx * math.cos(ang) - ly * math.sin(ang),
                    cy + lx * math.sin(ang) + ly * math.cos(ang)))
    for i in range(7, -1, -1):
        t = i / 8.0
        wdt = math.sin(t * math.pi) * wd * 0.5
        lx, ly = wdt, t * ln
        pts.append((cx + lx * math.cos(ang) - ly * math.sin(ang),
                    cy + lx * math.sin(ang) + ly * math.cos(ang)))
    return pts


def make_leaves():
    rng = np.random.default_rng(55)
    S = 256
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    greens = [(24, 52, 20), (38, 84, 30), (52, 110, 38), (74, 138, 52), (96, 162, 66), (120, 180, 84)]
    for layer, (cnt, pool) in enumerate([(170, greens[:3]), (150, greens[2:5]), (110, greens[4:])]):
        for _ in range(cnt):
            a, r = rng.uniform(0, 6.28), abs(rng.normal(0, 52))
            cx, cy = 128 + math.cos(a) * r, 128 + math.sin(a) * r * 0.86
            ang = rng.uniform(0, 6.28)
            ln, wd = rng.uniform(20, 38), rng.uniform(9, 15)
            col = pool[rng.integers(0, len(pool))]
            col = tuple(int(np.clip(c * rng.uniform(0.85, 1.15), 0, 255)) for c in col) + (255,)
            d.polygon(leaf_poly(cx, cy, ln, wd, ang), fill=col)
            tip = (cx - math.sin(ang) * ln * 0.95, cy + math.cos(ang) * ln * 0.95)
            d.line([(cx, cy), tip], fill=(20, 40, 16, 90), width=1)
    im.save(os.path.join(TEX, "leaves_cluster.png"))
    print("wrote leaves_cluster.png")


# -------------------------------------------------------------------- wheat
def make_wheat():
    rng = np.random.default_rng(77)
    S = 256
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    golds = [(146, 110, 36), (172, 132, 44), (196, 156, 66), (218, 182, 96), (238, 208, 138)]
    for _ in range(96):
        x = rng.uniform(6, S - 6)
        top = rng.uniform(52, 148)
        lean = rng.uniform(-20, 20)
        mx = x + lean * 0.4
        # curved leaf blades first (behind)
        if rng.random() < 0.7:
            bx, by = x, S - rng.uniform(40, 110)
            tipx, tipy = x + rng.uniform(-46, 46), by - rng.uniform(30, 70)
            d.line([(bx, by), ((bx + tipx) / 2, (by + tipy) / 2 - 8), (tipx, tipy)],
                   fill=(138, 124, 58, 230), width=2)
        # stalk in segments
        col = golds[rng.integers(0, 3)]
        steps = 6
        px, py = x, S
        for i in range(1, steps + 1):
            t = i / steps
            nx2 = x + lean * t * t
            ny2 = S - (S - top) * t
            c = golds[min(4, int(t * 4) + rng.integers(0, 2))]
            d.line([(px, py), (nx2, ny2)], fill=c + (255,), width=2)
            px, py = nx2, ny2
        # grain head: angled seed ellipses + awns
        for i in range(11):
            t = i / 11.0
            gy = top + t * 44
            gx = x + lean + math.sin(t * 4) * 2
            side = 1 if i % 2 == 0 else -1
            c = golds[rng.integers(2, 5)]
            r = rng.uniform(2.5, 4.5)
            d.ellipse([gx + side * 3 - r, gy - r * 2.0, gx + side * 3 + r, gy + r * 2.0], fill=c + (255,))
        for _ in range(4):
            d.line([(x + lean, top + rng.uniform(0, 16)), (x + lean + rng.uniform(-16, 16), top - rng.uniform(12, 30))],
                   fill=(238, 214, 140, 200), width=1)
    im.save(os.path.join(TEX, "wheat_tuft.png"))
    print("wrote wheat_tuft.png")


def make_grass():
    rng = np.random.default_rng(99)
    S = 256
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    greens = [(52, 96, 34), (72, 126, 44), (94, 152, 58), (120, 172, 74), (150, 190, 96)]
    for _ in range(300):
        x = rng.uniform(4, S - 4)
        hgt = rng.uniform(50, 150)
        bend = rng.uniform(-30, 30)
        col = greens[rng.integers(0, len(greens))]
        for i in range(4):
            t0, t1 = i / 4, (i + 1) / 4
            p0 = (x + bend * t0 * t0, S - hgt * t0)
            p1 = (x + bend * t1 * t1, S - hgt * t1)
            d.line([p0, p1], fill=col + (255,), width=max(1, int(2.5 * (1 - t0))))
    im.save(os.path.join(TEX, "grass_tuft.png"))
    print("wrote grass_tuft.png")


# --------------------------------------------------------------- soft circle
def make_soft_circle():
    S = 128
    yy, xx = np.mgrid[0:S, 0:S]
    r = np.sqrt((xx - S / 2) ** 2 + (yy - S / 2) ** 2) / (S / 2)
    a = np.clip(1 - r, 0, 1) ** 1.8
    arr = np.stack([np.ones_like(a), np.ones_like(a), np.ones_like(a), a], axis=-1)
    save(arr, "soft_circle.png")


# --------------------------------------------------------------------- signs
def make_sign(name, lines, accent):
    W, H = 1024, 512
    im = Image.new("RGB", (W, H), (18, 84, 46))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([14, 14, W - 14, H - 14], radius=26, outline=(240, 244, 238), width=8)
    fb = ImageFont.truetype(FONT_B, 74)
    fr = ImageFont.truetype(FONT_B, 52)
    y = 86
    for i, (txt, _f) in enumerate(lines):
        col = accent if i == 0 else (240, 244, 238)
        d.text((58, y), txt, font=(fb if i == 0 else fr), fill=col)
        y += 92 if i == 0 else 84
    d.polygon([(W - 150, 96), (W - 60, 128), (W - 150, 160)], fill=(240, 244, 238))
    im.save(os.path.join(TEX, name))
    print("wrote", name)


# --------------------------------------------------------------------- audio
def write_wav(path, samples, rate=22050):
    pcm = np.clip(samples * 32767, -32767, 32767).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(rate)
        wf.writeframes(pcm.tobytes())
    print("wrote", os.path.basename(path))


def make_engine():
    rate, dur = 22050, 2.0
    t = np.arange(int(rate * dur)) / rate
    f0 = 50.0  # integer cycles over loop -> seamless
    sig = np.zeros_like(t)
    vib = 1.0 + 0.004 * np.sin(2 * np.pi * 3 * t)
    for k in range(1, 14):
        sig += (1.0 / k ** 1.25) * np.sin(2 * np.pi * f0 * k * vib * t + 0.3 * k)
    sig += 0.55 * np.sin(2 * np.pi * f0 / 2 * t)
    sig /= np.max(np.abs(sig))
    write_wav(os.path.join(AUD, "engine_loop.wav"), sig * 0.55)


def make_wind():
    rng = np.random.default_rng(5)
    rate, dur = 22050, 2.0
    n = int(rate * dur)
    spec = rng.normal(size=n // 2 + 1) + 1j * rng.normal(size=n // 2 + 1)
    freqs = np.fft.rfftfreq(n, 1 / rate)
    spec *= np.exp(-freqs / 900.0) * (freqs > 60)
    sig = np.fft.irfft(spec, n)
    sig /= np.max(np.abs(sig))
    write_wav(os.path.join(AUD, "wind_loop.wav"), sig * 0.8)


if __name__ == "__main__":
    make_road()
    make_ground()
    make_bark()
    make_leaves()
    make_wheat()
    make_grass()
    make_soft_circle()
    make_sign("sign_start.png",
              [("APEX VANTA GP", None), ("Wheatland Plains   12 km", None), ("Pinewood Forest", None)],
              (255, 214, 120))
    make_sign("sign_forest.png",
              [("PINEWOOD FOREST", None), ("Golden Mile   6 km", None), ("Lakeview Curve", None)],
              (255, 214, 120))
    make_sign("sign_return.png",
              [("WHEATLAND PLAINS", None), ("Start / Finish   3 km", None), ("Apex Vanta GP", None)],
              (255, 214, 120))
    make_engine()
    make_wind()
