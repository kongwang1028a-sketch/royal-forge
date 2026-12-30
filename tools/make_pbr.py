"""產生 PBR 貼圖（可無縫拼接）。每張 RGBA：R、G＝法線 xy，B＝粗糙度，A＝明暗（髒污、縫隙）。
用法：python3 tools/make_pbr.py assets/pbr"""
import sys, numpy as np
from scipy.ndimage import gaussian_filter as G, map_coordinates
from PIL import Image
N = 512
r = np.random.default_rng(7)
yy, xx = np.mgrid[0:N, 0:N]
blur = lambda a, s: G(a, s, mode="wrap")
def norm(a):
    a = a - a.min(); return a / a.max()
def fbm(s, n=4, k=0.5):
    return norm(sum(blur(r.standard_normal((N, N)), np.array(s) / 2**i) * (np.prod(np.atleast_1d(s)) ** (0.5 if np.ndim(s) else 1)) / 2**i * k**i * 4**i for i in range(n)))
def scratches(n, lo, hi, ang=None, spread=0.2, depth=(0.2, 1.0)):
    h = np.zeros((N, N))
    for _ in range(n):
        a = r.uniform(0, np.pi) if ang is None else ang + r.normal(0, spread)
        L = int(r.uniform(lo, hi)); x, y = r.uniform(0, N, 2); t = np.arange(L)
        bend = r.normal(0, 0.0006) * t**2
        px = (x + np.cos(a) * t - np.sin(a) * bend).astype(int) % N; py = (y + np.sin(a) * t + np.cos(a) * bend).astype(int) % N
        h[py, px] = np.maximum(h[py, px], r.uniform(*depth) * np.sin(np.pi * (t + 1) / (L + 1)) ** 0.5)
    return h
strip = []
def save(name, h, rough, ao, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    l = np.sqrt(gx**2 + gy**2 + 1)
    im = np.stack([0.5 - gx / l / 2, 0.5 - gy / l / 2, rough, ao], -1)
    strip.append((np.clip(im, 0, 1) * 255).round().astype("uint8"))
    print(name, "rough %.2f–%.2f ao %.2f–%.2f" % (rough.min(), rough.max(), ao.min(), ao.max()))

# 0 鍛打過的鐵：鎚痕、刮痕、鏽斑
dents = np.ones((N, N))
for _ in range(150):
    x, y = r.uniform(0, N, 2); R = r.uniform(16, 40)
    dx = (xx - x + N / 2) % N - N / 2; dy = (yy - y + N / 2) % N - N / 2
    d = np.sqrt(dx**2 + dy**2) / R
    dents = np.minimum(dents, 1 - r.uniform(0.3, 1) * np.clip(1 - d**2, 0, 1))
dents = blur(dents, 1.5); s = blur(scratches(170, 20, 150), 0.6); rust = np.clip((fbm(26) - 0.52) * 4, 0, 1); pit = fbm(2.2, 2)
save("iron", dents * 7 - s * 2.4 + pit * 1.4, 0.34 + 0.3 * rust + 0.14 * pit - 0.16 * s, 0.8 + 0.2 * dents - 0.42 * rust * (0.6 + 0.4 * pit) + 0.25 * s, 0.55)
# 1 磨過的鋼：順著一個方向的細磨痕，加上幾道明顯刮痕
grain = norm(blur(r.standard_normal((N, N)), (0.5, 60))) ; grain2 = norm(blur(r.standard_normal((N, N)), (1.6, 90)))
s = blur(scratches(70, 40, 260, 0.0, 0.1), 0.5) + 0.7 * blur(scratches(26, 20, 90), 0.5); smudge = fbm(40)
save("steel", grain * 2.6 + grain2 * 2.2 - s * 1.7, 0.2 + 0.14 * grain + 0.16 * smudge + 0.2 * s, 0.86 + 0.14 * grain - 0.16 * s, 0.5)
# 2 木頭：年輪、纖維、節
warp = fbm((26, 120), 2, 0.3) * 40
ring = np.sin(2 * np.pi * (yy / N * 8 + warp / 13)) ** 3 * 0.7 + 0.3 * np.sin(2 * np.pi * (yy / N * 21 + warp / 6)); fib = norm(blur(r.standard_normal((N, N)), (0.7, 34)))
crack = np.clip((norm(blur(r.standard_normal((N, N)), (0.9, 70))) - 0.72) * 6, 0, 1)
save("wood", ring * 0.7 + fib * 4 - crack * 4, 0.62 + 0.2 * fib + 0.1 * crack, 0.84 + 0.07 * ring + 0.16 * (fib - 0.5) - 0.4 * crack, 0.5)
# 3 石頭：崩角、孔洞、裂縫
b = fbm(34, 5, 0.36); pore = np.clip((fbm(3, 2) - 0.68) * 5, 0, 1)
ridge = 1 - np.abs(fbm(46, 4) - 0.5) * 2; crack = np.clip((ridge - 0.965) * 30, 0, 1)
save("stone", b * 13 + fbm(2, 2) * 1.6 - pore * 3 - crack * 4, 0.78 + 0.16 * b, 0.72 + 0.4 * b - 0.3 * pore - 0.4 * crack, 0.5)
# 4 皮革：顆粒與皺摺
pts = r.uniform(0, N, (1500, 2)); from scipy.spatial import cKDTree
q = np.stack([(xx + (fbm(12) - .5) * 14).ravel() % N, (yy + (fbm(12) - .5) * 14).ravel() % N], -1)
d, _ = cKDTree(pts, boxsize=N).query(q, k=2); cell = np.clip((d[:, 1] - d[:, 0]).reshape(N, N) / 6, 0, 1) ** 0.6
wr = 1 - np.clip((1 - np.abs(fbm((10, 40), 3) - 0.5) * 2 - 0.93) * 12, 0, 1)
save("leather", blur(cell, 0.8) * 4 + wr * 3, 0.52 + 0.22 * (1 - cell) + 0.1 * fbm(30), 0.7 + 0.22 * cell + 0.12 * wr * fbm(30), 0.5)
# 反射用的環境全景（鍛造室）：左邊爐火、上方油燈、右邊夜窗
W, H = 512, 256
u, v = np.meshgrid((np.arange(W) + .5) / W, (np.arange(H) + .5) / H)
up = 1 - v
im = np.zeros((H, W, 3)); im += np.array([.018, .016, .024]) + np.array([.10, .075, .07]) * np.clip(1 - np.abs(v - .45) * 3, 0, 1)[..., None]
im += np.array([.05, .03, .02]) * (v > .55)[..., None] * np.clip(1.4 - v, 0, 1)[..., None]
def lamp(cu, cv, su, sv, c, p=2):
    global im
    du = np.abs((u - cu + .5) % 1 - .5) / su; dv = np.abs(v - cv) / sv
    im += np.array(c) * np.exp(-(du**p + dv**p))[..., None]
lamp(.25, .47, .055, .07, [1.0, .46, .13], 3); lamp(.25, .43, .14, .2, [.34, .12, .035])
lamp(.62, .24, .03, .04, [1.0, .8, .52], 4); lamp(.82, .22, .025, .035, [1.0, .8, .52], 4); lamp(.72, .22, .2, .14, [.16, .11, .07])
lamp(.53, .36, .035, .07, [.36, .47, .85], 6); lamp(.0, .06, .5, .09, [.22, .22, .27])
pano = lambda n: Image.fromarray((np.clip(im, 0, 1) ** (1 / 2.2) * 255).astype("uint8")).save(f"{sys.argv[1]}/{n}.png")
pano("room")
# 戶外：天空、雲、地平線、草地
t = np.clip(up * 2 - 1, 0, 1)[..., None]
im = np.where((v < .5)[..., None], np.array([.80, .84, .86]) * (1 - t) + np.array([.34, .52, .80]) * t, np.array([.20, .20, .15]) * np.clip(1.5 - v, 0, 1)[..., None])
for _ in range(9): lamp(r.uniform(0, 1), r.uniform(.12, .4), r.uniform(.04, .1), r.uniform(.015, .04), [.35, .33, .3])
lamp(.7, .2, .03, .05, [1, .95, .8], 4)
im = np.stack([gaussian for gaussian in (G(im[..., c], (3, 3), mode=("nearest", "wrap")) for c in range(3))], -1)
pano("sky")
Image.fromarray(np.concatenate(strip), "RGBA").save(f"{sys.argv[1]}/surface.png")
