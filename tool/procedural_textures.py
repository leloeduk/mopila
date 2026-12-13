"""Procedural, seamlessly tiling ground textures for Mopila (original work, no third-party source)."""
import os
import numpy as np
from PIL import Image
N = 512
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
rng = np.random.default_rng(2026)

def fbm(beta=2.0, aniso=(1.0, 1.0), lo=1.0):
    """Tileable noise by spectral synthesis (periodic by construction), normalised to 0..1."""
    fx = np.fft.fftfreq(N)[None, :] * N / aniso[0]
    fy = np.fft.fftfreq(N)[:, None] * N / aniso[1]
    f = np.sqrt(fx**2 + fy**2); f[0, 0] = 1
    amp = 1 / np.maximum(f, lo) ** (beta / 2)
    amp[0, 0] = 0
    ph = np.exp(2j * np.pi * rng.random((N, N)))
    n = np.fft.ifft2(amp * ph).real
    return (n - n.min()) / (n.max() - n.min())

def lin(c): return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def to_srgb(l): return np.where(l <= 0.0031308, l * 12.92, 1.055 * np.power(np.clip(l, 0, None), 1 / 2.4) - 0.055)

def save(rgb, name, target_lum=None):
    rgb = np.clip(rgb, 0, 1)
    if target_lum is not None:
        l = lin(rgb); m = (l @ [0.2126, 0.7152, 0.0722]).mean()
        rgb = to_srgb(np.clip(l * target_lum / m, 0, 1))
    Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).save(f'{OUT}/{name}.jpg', quality=88)

def mix(a, b, t): return a + (b - a) * t[..., None]
def col(*c): return np.array(c, dtype=np.float64)[None, None, :]

def dots(count, rmin, rmax):
    """Tileable field of soft round spots (pebbles, grains); returns height 0..1 and id field."""
    h = np.zeros((N, N)); tint = np.zeros((N, N))
    yy, xx = np.mgrid[0:N, 0:N]
    for _ in range(count):
        cx, cy = rng.random(2) * N; r = rmin + rng.random() * (rmax - rmin); t = rng.random()
        x0, x1 = int(cx - r - 1), int(cx + r + 2); y0, y1 = int(cy - r - 1), int(cy + r + 2)
        ys = np.arange(y0, y1) % N; xs = np.arange(x0, x1) % N
        dy = (np.arange(y0, y1) - cy)[:, None]; dx = (np.arange(x0, x1) - cx)[None, :]
        d = np.sqrt(dx**2 + dy**2) / r
        v = np.clip(1 - d, 0, 1) ** 0.6
        sub = h[np.ix_(ys, xs)]; m = v > sub
        sub[m] = v[m]; h[np.ix_(ys, xs)] = sub
        st = tint[np.ix_(ys, xs)]; st[m] = t; tint[np.ix_(ys, xs)] = st
    return h, tint

# --- Sol sableux (Pointe-Noire: sable gris-beige) — 6 m par tuile
big, mid, fine = fbm(2.6), fbm(1.8), fbm(0.3)
ripple = np.sin((np.mgrid[0:N, 0:N][1] / N * 2 * np.pi * 14) + fbm(2.4) * 9)  # 14 periods: tileable
base = mix(col(0.62, 0.56, 0.45), col(0.80, 0.74, 0.62), big)
sand = base * (0.86 + 0.12 * mid + 0.10 * (fine - 0.5))[..., None] * (1 + 0.018 * ripple)[..., None]
g, gt = dots(2200, 0.6, 1.6)
sand = mix(sand, mix(col(0.35, 0.31, 0.26), col(0.95, 0.93, 0.88), gt) * 1.0, (g > 0.2) * 0.45)
save(sand, 'sol_sable', 0.28)
save(sand, 'plage', 0.60)

# --- Piste en latérite (orange-brun, gravillons)
big, mid, fine = fbm(2.6), fbm(1.6), fbm(0.2)
lat = mix(col(0.52, 0.36, 0.26), col(0.70, 0.54, 0.40), big)
lat = lat * (0.85 + 0.15 * mid + 0.12 * (fine - 0.5))[..., None]
g, gt = dots(900, 1.0, 3.2)
peb = mix(col(0.40, 0.26, 0.18), col(0.80, 0.66, 0.52), gt)
shade = (0.75 + 0.35 * g)[..., None]
lat = mix(lat, peb * shade, (g > 0.05).astype(float) * 0.85)
save(lat, 'piste_laterite', 0.36)

# --- Herbe (savane sèche, vert-jaune) / parc (plus vert) / terrain de sport
def grass(c_dry, c_green, greenness, strokes, name, lum):
    big = fbm(2.4)
    img = mix(c_dry, c_green, np.clip(big * 0.8 + greenness - 0.4, 0, 1)) * 0.85
    img = np.repeat(img, 1, 0)
    # blades: short random strokes, drawn with wrap-around
    acc = np.zeros((N, N, 3)); w = np.zeros((N, N))
    for _ in range(strokes):
        x, y = rng.random(2) * N; a = rng.normal(-np.pi / 2, 0.6); L = 3 + rng.random() * 7
        c = (c_green if rng.random() < greenness else c_dry)[0, 0] * (0.7 + 0.6 * rng.random())
        for s in np.linspace(0, 1, int(L * 2)):
            xi, yi = int(x + np.cos(a) * L * s) % N, int(y + np.sin(a) * L * s) % N
            acc[yi, xi] += c; w[yi, xi] += 1
    m = w > 0
    img[m] = img[m] * 0.35 + (acc[m] / w[m][:, None]) * 0.65
    img *= (0.88 + 0.2 * fbm(1.2))[..., None]
    save(img, name, lum)
grass(col(0.60, 0.55, 0.30), col(0.30, 0.45, 0.14), 0.45, 26000, 'herbe', 0.20)
grass(col(0.50, 0.52, 0.24), col(0.22, 0.42, 0.10), 0.8, 30000, 'parc', 0.17)
# turf: fine, uniform, with mowing bands (2 bands per tile)
t = fbm(0.4); band = (np.sin(np.mgrid[0:N, 0:N][1] / N * 2 * np.pi * 2) > 0) * 0.08
turf = mix(col(0.16, 0.38, 0.09), col(0.28, 0.52, 0.15), t * 0.7 + band)
save(turf, 'terrain_sport', 0.22)

# --- Pavés autobloquants (gris béton, 20 x 10 cm, appareil en panneresse) — 4 m par tuile
P = 20  # pavers per 4 m along x -> 20 cm
H = 40  # rows -> 10 cm
img = np.zeros((N, N, 3))
yy, xx = np.mgrid[0:N, 0:N] / N
row = np.floor(yy * H).astype(int)
xo = (xx * P + (row % 2) * 0.5) % P
pid = row * 100 + np.floor(xo).astype(int)
u = xo % 1; v = (yy * H) % 1
joint = (np.minimum(u, 1 - u) < 0.03) | (np.minimum(v, 1 - v) < 0.06)
tints = rng.random(10000)
base = 0.52 + 0.12 * (tints[pid % 10000] - 0.5)
grit = fbm(0.2)
pav = (base * (0.9 + 0.2 * (grit - 0.5)) * (0.92 + 0.12 * fbm(2.4)))[..., None] * col(1.0, 0.99, 0.96)
pav[joint] = pav[joint] * 0.45
save(pav, 'paves', 0.32)

# --- Océan (Atlantique, bleu-vert, vaguelettes)
w1 = fbm(3.0, aniso=(2.5, 1.0)); w2 = fbm(1.4, aniso=(2.0, 1.0))
oc = mix(col(0.05, 0.22, 0.32), col(0.16, 0.42, 0.52), w1 * 0.7 + w2 * 0.3)
spark = np.clip((w2 - 0.82) * 6, 0, 1)
oc = mix(oc, col(0.85, 0.92, 0.95), spark * 0.6)
save(oc, 'ocean', 0.12)
print('textures written to', os.path.normpath(OUT))
