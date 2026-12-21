#!/usr/bin/env python3
"""Procedural asset generator for THE STRONGEST FORTRESS.

Every sprite, texture, icon and sound used by the game is produced here and the
results are committed to the repo (assets/). Nothing is downloaded at runtime.
Replace any file in assets/ with hand-made art using the same layout and the
game will pick it up unchanged.

Atlas layout (soldier atlases):
  columns : 0-3 walk, 4 idle, 5-7 attack            (8 frames)
  rows    : civ_index * 3 + unit_type               (9 rows)
            civ  0 Egyptians, 1 Romans, 2 Persians
            type 0 infantry,  1 archer,  2 cavalry
  frame   : 64x64 (soldiers_64.png) and 32x32 (soldiers_32.png)
Soldiers face UP (-Y) in the atlas; the renderer rotates them.
"""
import math, os, struct, wave, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SPR = os.path.join(ROOT, "assets", "sprites")
AUD = os.path.join(ROOT, "assets", "audio")
UI = os.path.join(ROOT, "assets", "ui")
for d in (SPR, AUD, UI):
    os.makedirs(d, exist_ok=True)

random.seed(7)
np.random.seed(7)

# ---------------------------------------------------------------- palettes
CIV = [
    dict(name="egypt", tunic=(236, 220, 160), trim=(212, 160, 23), cloth=(30, 90, 168),
         metal=(205, 170, 70), skin=(196, 148, 104), horse=(150, 110, 70)),
    dict(name="rome", tunic=(178, 40, 45), trim=(120, 20, 25), cloth=(150, 30, 35),
         metal=(190, 196, 204), skin=(224, 178, 140), horse=(230, 230, 225)),
    dict(name="persia", tunic=(106, 44, 145), trim=(212, 175, 55), cloth=(40, 130, 140),
         metal=(215, 190, 90), skin=(205, 160, 120), horse=(60, 45, 40)),
]
K = 4  # supersampling


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def darker(c, f=0.65):
    return tuple(int(v * f) for v in c)


def draw_frame(civ, utype, frame, S=64):
    """Draw one soldier frame at S px (internally S*K)."""
    W = S * K
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = CIV[civ]
    zoom = (1.5, 1.5, 1.15)[utype]
    u = W / 64.0 * zoom  # unit scale: design space is 64x64, re-centred and zoomed

    def P(x, y):
        return (W / 2 + (x - 32) * u, W / 2 + (y - 34) * u)

    def ell(cx, cy, rx, ry, fill, outline=None, w=1.0):
        d.ellipse([P(cx - rx, cy - ry), P(cx + rx, cy + ry)], fill=fill,
                  outline=outline, width=max(1, int(w * u)))

    def line(x1, y1, x2, y2, col, w):
        d.line([P(x1, y1), P(x2, y2)], fill=col, width=max(1, int(w * u)))

    # animation phase
    if frame <= 3:
        ph = math.sin(frame * math.pi / 2.0)           # -1..1 walk swing
        thrust = 0.0
        draw = 0.0
    elif frame == 4:
        ph = 0.0
        thrust = 0.0
        draw = 0.0
    else:
        ph = 0.0
        thrust = [0.2, 1.0, 0.5][frame - 5]
        draw = [0.4, 1.0, 0.1][frame - 5]

    cx, cy = 32, 34
    if utype == 2:  # ---------------------------------------- cavalry
        hc = c["horse"]
        # legs
        for sx in (-1, 1):
            off = ph * 4 * (1 if sx > 0 else -1)
            ell(cx + sx * 5, cy - 11 + off, 2.2, 3.4, darker(hc))
            ell(cx + sx * 5, cy + 11 - off, 2.2, 3.4, darker(hc))
        ell(cx, cy, 7.5, 17, hc, darker(hc, 0.5), 0.8)              # body
        ell(cx, cy - 16, 4, 5.5, hc, darker(hc, 0.5), 0.8)          # head
        line(cx, cy - 13, cx, cy - 6, darker(hc, 0.5), 2.2)         # mane
        ell(cx, cy + 17, 2, 4, darker(hc, 0.7))                     # tail
        ell(cx, cy + 1, 6.2, 4.2, c["cloth"])                       # saddle cloth
        ell(cx, cy - 1, 4.2, 3.6, c["tunic"], darker(c["tunic"], 0.5), 0.6)
        ell(cx, cy - 2.5, 2.6, 2.6, c["skin"])
        ell(cx, cy - 3.4, 3.0, 2.2, c["metal"])                     # helm
        ell(cx - 5.5, cy - 0.5, 3.4, 3.4, c["trim"], darker(c["trim"], 0.5), 0.7)  # shield
        line(cx + 5, cy + 4, cx + 5, cy - 18 - thrust * 8, (110, 80, 50), 1.1)     # lance
        ell(cx + 5, cy - 19 - thrust * 8, 0.9, 1.6, c["metal"])
    elif utype == 1:  # ------------------------------------------ archer
        sw = ph * 3.0
        ell(cx - 3, cy + 9 - sw, 2.4, 3.0, darker(c["tunic"], 0.6))
        ell(cx + 3, cy + 9 + sw, 2.4, 3.0, darker(c["tunic"], 0.6))
        ell(cx, cy + 1, 8.0, 5.8, c["tunic"], darker(c["tunic"], 0.5), 0.8)
        ell(cx - 6, cy + 2, 2.4, 4.2, c["cloth"])                   # quiver
        ell(cx, cy - 1, 3.4, 3.4, c["skin"])
        ell(cx, cy - 1.6, 3.8, 3.0, c["cloth"])                     # hood / cap
        # bow (arc) in front, drawn string pulls back during attack
        bx = cx + 6
        d.arc([P(bx - 9, cy - 20), P(bx + 3, cy + 2)], 270, 90, fill=(120, 80, 40), width=max(1, int(1.4 * u)))
        sy = cy - 9
        pull = draw * 5
        line(bx - 3, cy - 20 + 1, bx - 3 - pull * 0.0, sy - 1, (230, 230, 230), 0.4)
        line(bx - 3, cy - 20 + 1, bx - 3 + 0.0, cy + 2 - 1, (230, 230, 230), 0.4)
        if draw > 0.3:
            line(bx - 3, sy - 2, bx - 3, cy - 22, (200, 200, 200), 0.7)  # nocked arrow
    else:  # ------------------------------------------------------- infantry
        sw = ph * 3.2
        ell(cx - 3, cy + 9 - sw, 2.6, 3.2, darker(c["tunic"], 0.6))
        ell(cx + 3, cy + 9 + sw, 2.6, 3.2, darker(c["tunic"], 0.6))
        ell(cx, cy + 1, 9.0, 6.2, c["tunic"], darker(c["tunic"], 0.5), 0.9)
        ell(cx, cy + 1, 9.0, 2.2, c["trim"])                         # belt/trim
        ell(cx, cy - 1, 4.0, 4.0, c["skin"])
        ell(cx, cy - 1.4, 4.6, 3.6, c["metal"], darker(c["metal"], 0.55), 0.7)  # helmet
        if civ == 1:
            line(cx, cy - 5, cx, cy + 3, c["trim"], 1.5)             # crest
        # shield (left)
        ell(cx - 8.2, cy + 0.5, 5.4, 6.8, c["cloth"], darker(c["cloth"], 0.5), 0.9)
        ell(cx - 8.2, cy + 0.5, 1.6, 1.6, c["metal"])
        # spear/sword (right) thrusts forward on attack
        ty = cy - 14 - thrust * 9
        line(cx + 8, cy + 8, cx + 8, ty, (115, 82, 52), 1.1)
        d.polygon([P(cx + 8, ty - 4.2), P(cx + 6.8, ty + 0.4), P(cx + 9.2, ty + 0.4)], fill=c["metal"])

    im = im.resize((S, S), Image.LANCZOS)
    return im


def make_atlas(S):
    atlas = Image.new("RGBA", (S * 8, S * 9), (0, 0, 0, 0))
    for civ in range(3):
        for ut in range(3):
            for fr in range(8):
                atlas.paste(draw_frame(civ, ut, fr, S), (fr * S, (civ * 3 + ut) * S))
    return atlas


# ---------------------------------------------------------------- textures
def tileable_noise(size, cells, seed):
    rng = np.random.RandomState(seed)
    base = rng.rand(cells, cells).astype(np.float32)
    tiled = np.tile(base, (3, 3))
    img = Image.fromarray((tiled * 255).astype(np.uint8)).resize((size * 3, size * 3), Image.BICUBIC)
    arr = np.asarray(img, dtype=np.float32) / 255.0
    return arr[size:2 * size, size:2 * size]


def make_ground(size=256):
    n = (tileable_noise(size, 4, 1) * 0.5 + tileable_noise(size, 8, 2) * 0.3 +
         tileable_noise(size, 24, 3) * 0.2)
    lo = np.array([66, 104, 52], np.float32)
    hi = np.array([104, 142, 70], np.float32)
    rgb = lo[None, None, :] + (hi - lo)[None, None, :] * n[:, :, None]
    speck = np.random.rand(size, size, 1).astype(np.float32)
    rgb = rgb + (speck - 0.5) * 10
    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")
    return img


def make_ground_low(size=128):
    return make_ground(256).resize((size, size), Image.LANCZOS)


def make_shadow(S=64):
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    r = np.sqrt(((xx - S / 2) / (S / 2)) ** 2 + ((yy - S / 2) / (S / 2.6)) ** 2)
    a = np.clip(1.0 - r, 0, 1) ** 1.6
    out = np.zeros((S, S, 4), np.uint8)
    out[..., 3] = (a * 150).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def make_ring(S=32):
    im = Image.new("RGBA", (S * K, S * K), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([2 * K, 2 * K, (S - 2) * K, (S - 2) * K], outline=(255, 255, 255, 255), width=3 * K)
    return im.resize((S, S), Image.LANCZOS)


def make_dot(S=8):
    im = Image.new("RGBA", (S, S), (255, 255, 255, 255))
    return im


def make_rock(S=128):
    im = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts = []
    for i in range(11):
        a = i / 11 * math.tau
        r = S * (0.78 + random.random() * 0.2)
        pts.append((S + math.cos(a) * r, S + math.sin(a) * r))
    d.polygon(pts, fill=(112, 112, 116, 255), outline=(60, 60, 64, 255))
    pts2 = [(S + (x - S) * 0.62 - 10, S + (y - S) * 0.62 - 14) for x, y in pts]
    d.polygon(pts2, fill=(142, 142, 148, 255))
    im = im.filter(ImageFilter.GaussianBlur(1.2)).resize((S, S), Image.LANCZOS)
    return im


def make_tree(S=160):
    im = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for i, (dx, dy, r, col) in enumerate([(0, 14, 0.74, (28, 72, 34)), (-14, -6, 0.62, (36, 92, 42)),
                                          (16, -4, 0.6, (44, 108, 48)), (0, -16, 0.5, (58, 128, 58))]):
        d.ellipse([S + dx - S * r, S + dy - S * r, S + dx + S * r, S + dy + S * r], fill=col + (255,))
    im = im.filter(ImageFilter.GaussianBlur(1.0)).resize((S, S), Image.LANCZOS)
    return im


def make_wall(S=64):
    im = Image.new("RGB", (S, S), (128, 124, 116))
    d = ImageDraw.Draw(im)
    for row in range(4):
        off = 0 if row % 2 == 0 else S // 4
        for col in range(-1, 3):
            x = col * (S // 2) + off
            y = row * (S // 4)
            shade = random.randint(-14, 14)
            d.rectangle([x + 1, y + 1, x + S // 2 - 2, y + S // 4 - 2],
                        fill=(128 + shade, 124 + shade, 116 + shade), outline=(70, 68, 64))
    return im


def castle(size, fg=(244, 200, 70), bg_alpha=True):
    """A simple castle silhouette used for the icon and the splash."""
    im = Image.new("RGBA", (size * 2, size * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    s = size * 2
    def R(x0, y0, x1, y1):
        return [x0 * s, y0 * s, x1 * s, y1 * s]
    gold = fg
    dark = darker(fg, 0.55)
    d.rectangle(R(.18, .46, .82, .86), fill=gold)                       # keep
    for i in range(7):                                                  # battlements
        x0 = .18 + i * (.64 / 7)
        if i % 2 == 0:
            d.rectangle(R(x0, .40, x0 + .64 / 7, .46), fill=gold)
    for tx in (.12, .74):                                               # towers
        d.rectangle(R(tx, .30, tx + .14, .86), fill=gold)
        for j in range(3):
            if j != 1:
                d.rectangle(R(tx + j * .05, .25, tx + j * .05 + .04, .30), fill=gold)
    d.rectangle(R(.42, .30, .58, .46), fill=gold)                       # centre tower
    d.polygon([(.40 * s, .30 * s), (.50 * s, .17 * s), (.60 * s, .30 * s)], fill=gold)
    d.pieslice(R(.40, .60, .60, .96), 180, 360, fill=dark)               # gate arch
    d.rectangle(R(.40, .72, .60, .86), fill=dark)
    d.rectangle(R(.465, .50, .535, .60), fill=dark)                      # window
    d.rectangle(R(.145, .42, .155, .50), fill=dark)
    return im.resize((size, size), Image.LANCZOS)


def gradient(w, h, top, bot):
    a = np.zeros((h, w, 3), np.uint8)
    for y in range(h):
        t = y / max(1, h - 1)
        a[y, :, :] = [int(top[i] + (bot[i] - top[i]) * t) for i in range(3)]
    return Image.fromarray(a, "RGB")


def make_icons():
    bg = gradient(512, 512, (24, 40, 96), (10, 16, 44)).convert("RGBA")
    cs = castle(420)
    bg.alpha_composite(cs, (46, 60))
    bg.convert("RGB").save(os.path.join(ROOT, "icon.png"))
    bg.resize((192, 192), Image.LANCZOS).convert("RGB").save(os.path.join(UI, "icon_192.png"))
    # adaptive icon: background + foreground (castle inside the 66% safe zone)
    gradient(432, 432, (24, 40, 96), (10, 16, 44)).save(os.path.join(UI, "adaptive_bg_432.png"))
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg.alpha_composite(castle(270), (81, 70))
    fg.save(os.path.join(UI, "adaptive_fg_432.png"))
    # monochrome (themed icons, Android 13+)
    mono = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    mono.alpha_composite(castle(270, fg=(255, 255, 255)), (81, 70))
    mono.save(os.path.join(UI, "adaptive_mono_432.png"))


def make_splash():
    W, H = 1280, 720
    im = gradient(W, H, (18, 28, 72), (6, 8, 24)).convert("RGBA")
    im.alpha_composite(castle(340), (W // 2 - 170, 70))
    d = ImageDraw.Draw(im)
    f1 = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/DejaVuSans-Bold.ttf"), 54)
    f2 = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/DejaVuSans.ttf"), 26)
    t = "THE STRONGEST FORTRESS"
    tw = d.textlength(t, font=f1)
    d.text(((W - tw) / 2, 450), t, font=f1, fill=(244, 200, 70))
    t2 = "Loading..."
    tw = d.textlength(t2, font=f2)
    d.text(((W - tw) / 2, 540), t2, font=f2, fill=(180, 190, 220))
    im.convert("RGB").save(os.path.join(UI, "splash.png"))


# ---------------------------------------------------------------- audio
SR = 22050


def save_wav(name, data):
    data = np.clip(data, -1, 1)
    pcm = (data * 32767 * 0.9).astype(np.int16)
    with wave.open(os.path.join(AUD, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def tt(dur):
    return np.arange(int(SR * dur)) / SR


def env_exp(t, k):
    return np.exp(-t * k)


def lowpass(x, a=0.2):
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a * (x[i] - acc)
        y[i] = acc
    return y


def snd_click():
    t = tt(0.05)
    save_wav("click.wav", np.sin(2 * np.pi * 900 * t) * env_exp(t, 70) * 0.7)


def snd_sword():
    t = tt(0.16)
    n = np.random.randn(len(t))
    metal = np.sin(2 * np.pi * 1900 * t) * 0.4 + np.sin(2 * np.pi * 2850 * t) * 0.25
    save_wav("sword.wav", (n * 0.5 + metal) * env_exp(t, 28))


def snd_arrow():
    t = tt(0.22)
    n = np.random.randn(len(t))
    sweep = lowpass(n, 0.35) * np.sin(np.pi * np.clip(t / 0.22, 0, 1))
    save_wav("arrow.wav", sweep * 1.4)


def snd_death():
    t = tt(0.14)
    f = 140 * np.exp(-t * 9)
    save_wav("death.wav", (np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.9 + np.random.randn(len(t)) * 0.12) * env_exp(t, 22))


def snd_horn():
    t = tt(1.4)
    vib = 1 + 0.01 * np.sin(2 * np.pi * 5.5 * t)
    ph = np.cumsum(125 * vib) / SR * 2 * np.pi
    s = sum(np.sin(ph * h) / h for h in range(1, 8))
    e = np.clip(t / 0.12, 0, 1) * np.exp(-np.clip(t - 0.9, 0, None) * 6)
    save_wav("horn.wav", lowpass(s * e * 0.5, 0.35))


def arp(notes, step, dur_note, wave_kind="tri"):
    total = step * len(notes) + dur_note
    out = np.zeros(int(SR * total))
    for i, f in enumerate(notes):
        t = tt(dur_note)
        if wave_kind == "tri":
            s = 2 / np.pi * np.arcsin(np.sin(2 * np.pi * f * t))
        else:
            s = np.sin(2 * np.pi * f * t)
        s = s * env_exp(t, 3.2) * np.clip(t / 0.01, 0, 1)
        a = int(SR * step * i)
        out[a:a + len(s)] += s * 0.5
    return out


def snd_victory():
    save_wav("victory.wav", arp([392, 494, 587, 784, 988, 1175], 0.16, 0.9))


def snd_defeat():
    save_wav("defeat.wav", arp([440, 392, 349, 294, 262, 220], 0.26, 1.2, "sin"))


def music(name, bpm, bars, root, scale, drums, pad_gain, seed):
    rng = random.Random(seed)
    beat = 60.0 / bpm
    total = beat * 4 * bars
    n = int(SR * total)
    out = np.zeros(n)
    # drone pad
    t = np.arange(n) / SR
    out += np.sin(2 * np.pi * root * t) * 0.18 * pad_gain
    out += np.sin(2 * np.pi * root * 1.5 * t) * 0.09 * pad_gain
    # melody (one note per beat, long decay)
    for b in range(bars * 4):
        f = root * 2 * (2 ** (rng.choice(scale) / 12.0))
        nt = tt(beat * 1.8)
        s = (np.sin(2 * np.pi * f * nt) + 0.4 * np.sin(2 * np.pi * f * 2 * nt)) * env_exp(nt, 2.4)
        a = int(SR * beat * b)
        e = min(len(s), n - a)
        out[a:a + e] += s[:e] * 0.16
    if drums:
        for b in range(bars * 4):
            a = int(SR * beat * b)
            kt = tt(0.18)
            kick = np.sin(2 * np.pi * np.cumsum(120 * np.exp(-kt * 22)) / SR) * env_exp(kt, 14)
            e = min(len(kick), n - a)
            if b % 2 == 0:
                out[a:a + e] += kick[:e] * 0.55
            ht = tt(0.05)
            hat = np.random.randn(len(ht)) * env_exp(ht, 70) * 0.12
            for off in (0.0, 0.5):
                a2 = int(SR * (beat * (b + off)))
                e2 = min(len(hat), n - a2)
                if e2 > 0:
                    out[a2:a2 + e2] += hat[:e2]
    # gentle fade so the loop point is click-free
    fade = int(SR * 0.05)
    out[:fade] *= np.linspace(0, 1, fade)
    out[-fade:] *= np.linspace(1, 0, fade)
    save_wav(name, out / max(1e-6, np.max(np.abs(out))) * 0.6)


def main():
    print("sprites...")
    make_atlas(64).save(os.path.join(SPR, "soldiers_64.png"))
    make_atlas(32).save(os.path.join(SPR, "soldiers_32.png"))
    make_ground(256).save(os.path.join(SPR, "ground_256.png"))
    make_ground_low(128).save(os.path.join(SPR, "ground_128.png"))
    make_shadow(64).save(os.path.join(SPR, "shadow.png"))
    make_ring(32).save(os.path.join(SPR, "ring.png"))
    make_dot(8).save(os.path.join(SPR, "dot.png"))
    make_rock(128).save(os.path.join(SPR, "rock.png"))
    make_tree(160).save(os.path.join(SPR, "tree.png"))
    make_wall(64).save(os.path.join(SPR, "wall.png"))
    print("icons...")
    make_icons()
    make_splash()
    print("audio...")
    snd_click(); snd_sword(); snd_arrow(); snd_death(); snd_horn(); snd_victory(); snd_defeat()
    music("music_menu.wav", 72, 8, 110.0, [0, 3, 5, 7, 10], False, 1.0, 11)
    music("music_battle.wav", 112, 8, 98.0, [0, 3, 5, 7, 8, 10], True, 0.9, 23)
    print("done")


if __name__ == "__main__":
    main()
