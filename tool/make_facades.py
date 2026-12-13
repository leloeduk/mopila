"""Textures de façade pour Mopila (Pointe-Noire), générées en code.

Chaque texture = 2 moitiés empilées : en HAUT un étage courant, en BAS le
rez-de-chaussée. Une moitié couvre une travée de 3,5 m (7 m pour la
boutique) sur un étage de 3,1 m. Le crépi reste presque blanc pour que la
couleur de chaque bâtiment (couleur de sommet) le teinte.
Usage : python3 make_facades.py <dossier_sortie>
"""
import sys, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

PX = 200  # pixels par mètre au dessin
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def plaster(w, h, seed, base=236):
    rng = np.random.default_rng(seed)
    n = rng.normal(0, 1, (h // 8 + 1, w // 8 + 1))
    big = np.array(Image.fromarray(((n - n.min()) / (np.ptp(n) + 1e-6) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float)
    fine = rng.normal(0, 4.0, (h, w))
    v = base + (big - 128) * 0.06 + fine
    img = np.stack([v, v * 0.985, v * 0.965], -1)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


def streaks(img, xs, y0, length, seed, strength=38):
    """Coulures sombres de pluie sous des appuis de fenêtre."""
    rng = random.Random(seed)
    a = np.array(img, float)
    h = a.shape[0]
    for x0, x1 in xs:
        for _ in range(int((x1 - x0) / 9)):
            x = rng.randint(int(x0), int(x1))
            wdt = rng.randint(3, 10)
            L = int(length * rng.uniform(0.4, 1.0))
            for dy in range(L):
                y = y0 + dy
                if y >= h:
                    break
                k = strength * (1 - dy / L) * rng.uniform(0.6, 1)
                a[y, max(0, x - wdt // 2): x + wdt // 2] -= k
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))


def dirt_band(img, height_px, color=(150, 85, 50), strength=0.55, seed=0):
    """Éclaboussures de latérite en pied de mur."""
    rng = np.random.default_rng(seed)
    a = np.array(img, float)
    h, w = a.shape[:2]
    noise = np.array(Image.fromarray((rng.random((h // 6 + 1, w // 6 + 1)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float) / 255
    for y in range(h - height_px, h):
        t = (y - (h - height_px)) / height_px
        m = np.clip(t ** 1.6 * strength * (0.6 + 0.8 * noise[y]), 0, 0.85)[:, None]
        a[y] = a[y] * (1 - m) + np.array(color) * m
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def window(d, x, y, w, h, frame=(225, 225, 220), grille=True, shutters=None, ac=False):
    """Fenêtre : encadrement, vitre (reflet ciel), grille de défense, volets."""
    if shutters:
        sw = w * 0.5
        for sx in (x - sw - 6, x + w + 6):
            d.rectangle([sx, y, sx + sw, y + h], fill=shutters)
            for k in range(1, 12):
                yy = y + k * h / 12
                d.line([sx + 6, yy, sx + sw - 6, yy], fill=tuple(int(c * 0.75) for c in shutters), width=4)
    d.rectangle([x - 14, y - 14, x + w + 14, y + h + 22], fill=frame)  # tableau + appui
    d.rectangle([x - 22, y + h + 10, x + w + 22, y + h + 28], fill=tuple(int(c * 0.9) for c in frame))
    for i in range(int(h)):  # vitre : ciel clair en haut, sombre en bas
        t = i / h
        c = (int(70 + 80 * (1 - t)), int(95 + 85 * (1 - t)), int(120 + 90 * (1 - t)))
        d.line([x, y + i, x + w, y + i], fill=c)
    d.line([x + w / 2, y, x + w / 2, y + h], fill=frame, width=8)  # meneau
    d.line([x, y + h * 0.35, x + w, y + h * 0.35], fill=frame, width=6)
    if grille:
        g = (45, 45, 48)
        for k in range(1, 7):
            xx = x + k * w / 7
            d.line([xx, y, xx, y + h], fill=g, width=5)
        for k in (0.33, 0.66):
            d.line([x, y + h * k, x + w, y + h * k], fill=g, width=5)
        d.rectangle([x, y, x + w, y + h], outline=g, width=6)
    if ac:  # climatiseur sous la fenêtre
        ax, ay = x + w * 0.15, y + h + 50
        d.rectangle([ax, ay, ax + 150, ay + 105], fill=(210, 210, 205), outline=(150, 150, 150), width=3)
        for k in range(8):
            d.line([ax + 10, ay + 12 + k * 11, ax + 140, ay + 12 + k * 11], fill=(160, 160, 158), width=3)
        d.line([ax + 140, ay + 105, ax + 150, ay + 160], fill=(90, 90, 90), width=3)  # tuyau


def slab(d, w, y, h=26):
    d.rectangle([0, y, w, y + h], fill=(205, 203, 198))
    d.line([0, y + h, w, y + h], fill=(150, 148, 145), width=4)


def sign(img, box, text, bg, fg):
    """Enseigne peinte à la main, un peu passée."""
    d = ImageDraw.Draw(img)
    d.rectangle(box, fill=bg)
    d.rectangle(box, outline=tuple(int(c * 0.6) for c in bg), width=6)
    x0, y0, x1, y1 = box
    size = 92
    while size > 30:
        f = ImageFont.truetype(FONT, size)
        tw = d.textlength(text, font=f)
        if tw < (x1 - x0) * 0.88:
            break
        size -= 4
    d.text(((x0 + x1 - tw) / 2, (y0 + y1 - size) / 2 - 6), text, font=f, fill=fg)


def shutter(d, x, y, w, h, open_frac=0.0):
    """Rideau de fer (tôle ondulée galvanisée), éventuellement relevé en partie."""
    top = y + h * open_frac
    if open_frac > 0:
        d.rectangle([x, y, x + w, top], fill=(25, 22, 20))  # intérieur sombre
    for i in range(int(top), int(y + h), 12):
        c = 150 + (18 if (i // 12) % 2 else 0)
        d.rectangle([x, i, x + w, i + 12], fill=(c, c, c - 4))
    d.rectangle([x - 8, y - 8, x + w + 8, y + h], outline=(80, 80, 82), width=8)


def finish(upper, ground, size):
    W, H = size
    up = upper.resize((W, H // 2), Image.LANCZOS)
    gr = ground.resize((W, H // 2), Image.LANCZOS)
    out = Image.new("RGB", (W, H))
    out.paste(up, (0, 0))
    out.paste(gr, (0, H // 2))
    return out


BW, FH = int(3.5 * PX), int(3.1 * PX)  # 700 x 620


def maison(seed=1):
    up = plaster(BW, FH, seed)
    d = ImageDraw.Draw(up)
    window(d, 210, 150, 280, 260, grille=True, ac=False)
    slab(d, BW, FH - 26)
    up = streaks(up, [(200, 500)], 440, 160, seed)
    gr = plaster(BW, FH, seed + 7)
    d = ImageDraw.Draw(gr)
    window(d, 90, 170, 230, 230, grille=True)
    # porte métallique bleue
    d.rectangle([420, 120, 600, FH], fill=(200, 200, 196))
    d.rectangle([435, 135, 585, FH], fill=(48, 92, 150))
    for k in range(4):
        d.rectangle([450, 160 + k * 110, 570, 250 + k * 110], outline=(30, 62, 110), width=6)
    d.ellipse([555, 330, 570, 345], fill=(200, 190, 120))
    gr = streaks(gr, [(80, 330)], 420, 120, seed + 3)
    gr = dirt_band(gr, 170, seed=seed)
    return finish(up, gr, (512, 1024))


SHOPS = [
    ("ALIMENTATION", (196, 40, 40), (255, 240, 200)),
    ("QUINCAILLERIE", (30, 90, 160), (255, 255, 255)),
    ("COIFFURE", (230, 190, 40), (40, 30, 20)),
    ("PHARMACIE", (30, 140, 70), (255, 255, 255)),
    ("TRANSFERT D'ARGENT", (240, 120, 20), (255, 255, 255)),
    ("CABINE", (120, 40, 140), (255, 230, 120)),
    ("BOULANGERIE", (150, 90, 40), (255, 235, 190)),
    ("PRESSING", (40, 150, 190), (255, 255, 255)),
]


def boutique(seed=2):
    rng = random.Random(seed)
    W = BW * 2
    up = plaster(W, FH, seed)
    d = ImageDraw.Draw(up)
    for i, x in enumerate((180, BW + 180)):
        window(d, x, 150, 300, 260, grille=True, ac=(i == 0))
    slab(d, W, FH - 26)
    up = streaks(up, [(170, 490), (BW + 170, BW + 490)], 440, 170, seed)
    gr = plaster(W, FH, seed + 5)
    picks = rng.sample(SHOPS, 2)
    for i, (txt, bg, fg) in enumerate(picks):
        x0 = i * BW
        sign(gr, (x0 + 30, 30, x0 + BW - 30, 150), txt, bg, fg)
        d = ImageDraw.Draw(gr)
        shutter(d, x0 + 70, 200, BW - 140, FH - 200, open_frac=0.55 if i == 0 else 0.0)
        if i == 0:  # marchandises visibles sous le rideau relevé
            for k in range(7):
                c = rng.choice([(200, 60, 40), (240, 200, 60), (60, 120, 200), (230, 230, 230), (90, 160, 70)])
                d.rectangle([x0 + 100 + k * 72, 330, x0 + 160 + k * 72, 420], fill=c)
    gr = dirt_band(gr, 150, seed=seed)
    return finish(up, gr, (1024, 1024))


def immeuble(seed=3):
    up = plaster(BW, FH, seed, base=232)
    d = ImageDraw.Draw(up)
    # balcon avec garde-corps
    d.rectangle([90, 120, 610, 470], fill=(70, 66, 62))  # renfoncement sombre
    window(d, 150, 150, 200, 270, grille=False, frame=(200, 200, 196))
    d.rectangle([420, 150, 560, 470], fill=(120, 80, 50))  # porte-fenêtre bois
    d.rectangle([60, 470, 640, 500], fill=(210, 208, 204))  # dalle du balcon
    for k in range(15):
        d.line([70 + k * 38, 400, 70 + k * 38, 470], fill=(50, 50, 52), width=6)
    d.line([60, 400, 640, 400], fill=(50, 50, 52), width=8)
    # linge qui sèche
    rng = random.Random(seed)
    for k in range(4):
        c = rng.choice([(220, 60, 60), (240, 220, 80), (60, 110, 200), (240, 240, 240)])
        d.rectangle([110 + k * 120, 405, 180 + k * 120, 460], fill=c)
    slab(d, BW, FH - 26)
    up = streaks(up, [(70, 630)], 500, 110, seed, strength=30)
    gr = plaster(BW, FH, seed + 9, base=232)
    d = ImageDraw.Draw(gr)
    # entrée d'immeuble + fenêtre
    d.rectangle([70, 100, 300, FH], fill=(205, 203, 198))
    d.rectangle([90, 120, 280, FH], fill=(35, 35, 38))
    for k in range(1, 9):
        d.line([90 + k * 21, 120, 90 + k * 21, FH], fill=(90, 90, 95), width=5)
    window(d, 400, 180, 220, 230, grille=True, ac=True)
    gr = dirt_band(gr, 150, seed=seed)
    return finish(up, gr, (512, 1024))


def colonial(seed=4):
    up = plaster(BW, FH, seed, base=238)
    d = ImageDraw.Draw(up)
    window(d, 250, 110, 200, 330, grille=False, shutters=(110, 70, 45), frame=(235, 232, 225))
    d.rectangle([0, 0, BW, 28], fill=(215, 205, 185))  # corniche
    slab(d, BW, FH - 30, 30)
    up = streaks(up, [(240, 460)], 470, 130, seed)
    gr = plaster(BW, FH, seed + 2, base=238)
    d = ImageDraw.Draw(gr)
    # arcade : arc plein cintre, galerie sombre, piliers
    d.rectangle([0, 0, BW, FH], fill=(236, 232, 222))
    d.rectangle([110, 230, 590, FH], fill=(60, 52, 45))
    d.pieslice([110, 0, 590, 460], 180, 360, fill=(60, 52, 45))
    d.arc([95, -15, 605, 475], 180, 360, fill=(215, 205, 185), width=26)
    d.rectangle([0, 0, 60, FH], fill=(225, 220, 208))
    d.rectangle([640, 0, BW, FH], fill=(225, 220, 208))
    # fenêtre au fond de la galerie
    window(d, 270, 300, 160, 200, grille=True, frame=(170, 160, 150))
    gr = dirt_band(gr, 130, seed=seed, strength=0.4)
    return finish(up, gr, (512, 1024))


if __name__ == "__main__":
    out = sys.argv[1]
    for name, fn in (("facade_maison", maison), ("facade_boutique", boutique), ("facade_immeuble", immeuble), ("facade_colonial", colonial)):
        fn().save(f"{out}/{name}.jpg", quality=82)
        print(name, "ok")
