"""畫葉叢、草叢、針葉枝、花草四格貼圖（自製）：python3 tools/leaves.py"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
R = np.random.default_rng(5); S = 4; N = 256
im = Image.new("RGBA", (N * 4 * S, N * S), (150, 150, 150, 0)); d = ImageDraw.Draw(im)
def leaf(x0, c, a, l, w, v):
    """一片葉子：兩邊各一半，明暗略不同"""
    t = np.array([np.cos(a), np.sin(a)]); n = np.array([-t[1], t[0]]); c = np.array(c, float)
    for s, k in ((1, 1.0), (-1, 0.86)):
        p = [c + t * l * q + n * s * w * np.sin(np.pi * q ** 0.8) for q in np.linspace(0, 1, 9)]
        d.polygon([((x0 + x) * S, y * S) for x, y in p], fill=(int(v * k),) * 3 + (255,))
# 0：圓葉叢，外圈葉尖朝外，由暗到亮往上疊
for k in range(150):
    q = k / 150; r = 92 * np.sqrt(R.random()) * (1 - 0.35 * q); a = R.random() * 6.283
    c = (128 + np.cos(a) * r, 132 + np.sin(a) * r - 14 * q)
    leaf(0, c, a + R.normal(0, 0.5), R.uniform(24, 34), R.uniform(8, 11), 120 + 125 * q + R.uniform(-10, 10))
# 1：草叢，從底部往上
for k in range(46):
    x = 128 + R.normal(0, 34); h = R.uniform(110, 235); b = (x - 128) * R.uniform(0.5, 1.3) + R.normal(0, 14); w = R.uniform(5, 8); v = R.uniform(150, 250)
    L = [(x - w * (1 - q) + b * q * q, 255 - h * q) for q in np.linspace(0, 1, 9)]; M = [(x + w * (1 - q) + b * q * q, 255 - h * q) for q in np.linspace(0, 1, 9)]
    for i in range(8):
        g = int(v * (0.62 + 0.38 * i / 7)); d.polygon([((N + p[0]) * S, p[1] * S) for p in (L[i], M[i], M[i + 1], L[i + 1])], fill=(g, g, g, 255))
# 2：針葉枝，由上往下垂
for k in range(210):
    q = k / 210; y = 20 + 195 * (1 - q); s = 1 if k % 2 else -1; l = 28 + 80 * np.sin(np.pi * min(1, (y / 230)) * 0.62)
    a = np.pi / 2 - s * R.uniform(0.75, 1.15); leaf(2 * N, (128 + R.normal(0, 5), y), a, l * R.uniform(0.7, 1), 5, 130 + 110 * q + R.uniform(-12, 12))
# 3：小花，五瓣，中心留給頂點色以外的黃色
for cx, cy, r in ((70, 80, 46), (180, 60, 40), (128, 170, 50)):
    for i in range(5): leaf(3 * N, (cx, cy), i * 1.2566 + cx, r, r * 0.36, 245)
    d.ellipse([((3 * N + cx - r * .24) * S), (cy - r * .24) * S, ((3 * N + cx + r * .24) * S), (cy + r * .24) * S], fill=(255, 196, 70, 255))
im = im.resize((N * 4, N), Image.LANCZOS)
a = np.asarray(im).astype(float)      # 透明處補上附近的顏色
bl = np.asarray(im.filter(ImageFilter.GaussianBlur(10))).astype(float); k = a[..., 3:] / 255
al = np.maximum(bl[..., 3:] / 255, 1e-3); fill = np.clip(bl[..., :3], 120, 230)
a[..., :3] = np.where(k > 0.9, a[..., :3], fill)
Image.fromarray(a.astype(np.uint8), "RGBA").save("assets/nature/leaves.png")
# 地面用的無縫雜訊：R 大塊、G 細筆觸、B 小草痕
def noise(f, seed, asp=1.0, n=256):
    r = np.random.default_rng(seed); X = np.fft.fft2(r.standard_normal((n, n))); u = np.fft.fftfreq(n) * n; k = np.hypot(u[None] * asp, u[:, None])
    o = np.fft.ifft2(X * np.exp(-((k - f) / (f * 0.55)) ** 2)).real; o = (o - o.mean()) / o.std(); return np.clip(128 + o * 52, 0, 255)
Image.fromarray(np.stack([noise(3, 1), noise(14, 2), noise(38, 3, 2.6)], -1).astype(np.uint8)).save("assets/nature/ground.png")
