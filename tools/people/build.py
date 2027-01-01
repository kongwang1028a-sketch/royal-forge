"""把 VRoid 官方 CC0 範例角色組裝成遊戲用的角色：換髮型、換服裝、改色、併貼圖、減骨頭。
用法：python3 build.py <放 .vrm 的資料夾> <輸出資料夾> [角色…]
來源：https://github.com/madjin/vrm-samples/tree/master/vroid/beta （CC0，pixiv Inc. / VRoid Project）"""
import sys, struct, json, io, os, math
import numpy as np
from PIL import Image
from recipes import RECIPES

SRC, OUT = sys.argv[1], sys.argv[2]
ATLAS = 1024
# 貼圖格：x, y, 寬, 高
CELL = {"tops": (0, 0, 512, 512), "face": (512, 0, 384, 384), "skin": (512, 384, 256, 256), "bottoms": (768, 384, 256, 256),
        "shoes": (0, 512, 256, 256), "hairback": (256, 512, 256, 256), "hair0": (512, 640, 256, 256), "hair1": (768, 640, 128, 256), "hair2": (896, 640, 128, 256),
        "iris": (256, 800, 256, 112), "white": (896, 64, 128, 64), "light": (256, 912, 256, 112), "lash": (0, 800, 256, 72), "line": (0, 872, 256, 72), "brow": (0, 944, 256, 72),
        "mouth": (896, 288, 64, 64), "extra": (960, 288, 64, 32), "neck": (960, 320, 64, 64), "sw": (0, 768, 256, 32)}
SLOT = [("FaceMouth", "mouth"), ("EyeWhite", "white"), ("FaceEyeline", "line"), ("FaceEyelash", "lash"), ("FaceBrow", "brow"), ("EyeIris", "iris"), ("EyeHighlight", "light"),
        ("EyeExtra", "extra"), ("_Face_", "face"), ("Body_00_SKIN", "skin"), ("Tops", "tops"), ("Bottoms", "bottoms"), ("Shoes", "shoes"), ("AccessoryNeck", "neck"), ("HairBack", "hairback")]
KEYS = ["Fcl_EYE_Close", "Fcl_ALL_Joy", "Fcl_MTH_A", "Fcl_ALL_Angry", "Fcl_ALL_Sorrow"]
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Model:
    cache = {}

    def __init__(s, name):
        b = open(os.path.join(SRC, name + ".vrm"), "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        j = s.j = json.loads(b[20:20 + n])
        assert j["extensions"]["VRM"]["meta"]["licenseName"] == "CC0", name      # 只用放棄著作權的角色
        s.bin = b[20 + n + 8:]
        N = j["nodes"]
        s.names = [x["name"] for x in N]
        s.par = {c: i for i, x in enumerate(N) for c in x.get("children", [])}
        s.pos = {}
        for i in range(len(N)):
            p, k = np.zeros(3), i
            while k is not None:
                p = p + np.array(N[k].get("translation", [0, 0, 0]))
                k = s.par.get(k)
            s.pos[N[i]["name"]] = p
        s.parent = {N[c]["name"]: N[p]["name"] for c, p in s.par.items()}
        s.prims, s.tex = [], {}
        hair = {}
        meshnode = {x["mesh"]: x for x in N if "mesh" in x}
        for mi, m in enumerate(j["meshes"]):
            skin = [s.names[q] for q in j["skins"][meshnode[mi].get("skin", 0)]["joints"]]
            for p in m["primitives"]:
                mat = j["materials"][p["material"]]
                slot = next((v for k, v in SLOT if k in mat["name"]), None)
                if slot is None:
                    slot = hair.setdefault(mat["name"], "hair%d" % min(2, len(hair)))
                if slot not in s.tex:
                    s.tex[slot] = s.image(mat)
                at = p["attributes"]
                idx = s.acc(p["indices"]).reshape(-1)
                use, inv = np.unique(idx, return_inverse=True)
                q = {"slot": slot, "v": s.acc(at["POSITION"])[use], "n": s.acc(at["NORMAL"])[use], "uv": s.acc(at["TEXCOORD_0"])[use].astype(float), "i": inv.reshape(-1, 3),
                     "j": np.array(skin)[s.acc(at["JOINTS_0"])[use]], "w": s.acc(at["WEIGHTS_0"])[use].astype(float), "t": {}}
                if p.get("targets"):
                    tn = (m.get("extras") or p.get("extras"))["targetNames"]
                    for k in KEYS:
                        h = [x for x, y in enumerate(tn) if y.endswith(k)]
                        if h:
                            q["t"][k] = s.acc(p["targets"][h[0]]["POSITION"])[use]
                    q["all"] = {y.split("_Fcl_")[-1]: (p["targets"][x]["POSITION"], use) for x, y in enumerate(tn)}
                s.prims.append(q)

    def acc(s, i):
        a = s.j["accessors"][i]
        c = NC[a["type"]]
        o = np.zeros((a["count"], c), CT[a["componentType"]])
        if "bufferView" in a:
            v = s.j["bufferViews"][a["bufferView"]]
            st = v.get("byteStride", 0)
            off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
            d = CT[a["componentType"]]
            if st and st != c * np.dtype(d).itemsize:
                raw = np.frombuffer(s.bin, np.uint8, st * (a["count"] - 1) + c * np.dtype(d).itemsize, off)
                o = np.lib.stride_tricks.as_strided(raw, (a["count"], c * np.dtype(d).itemsize), (st, 1)).copy().view(d)
            else:
                o = np.frombuffer(s.bin, d, a["count"] * c, off).reshape(-1, c).copy()
        if "sparse" in a:
            q = a["sparse"]
            vi, vv = s.j["bufferViews"][q["indices"]["bufferView"]], s.j["bufferViews"][q["values"]["bufferView"]]
            ix = np.frombuffer(s.bin, CT[q["indices"]["componentType"]], q["count"], vi.get("byteOffset", 0))
            o[ix] = np.frombuffer(s.bin, CT[a["componentType"]], q["count"] * c, vv.get("byteOffset", 0)).reshape(-1, c)
        return o

    def image(s, mat):
        t = mat["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        v = s.j["bufferViews"][s.j["images"][s.j["textures"][t]["source"]]["bufferView"]]
        o = v.get("byteOffset", 0)
        return Image.open(io.BytesIO(s.bin[o:o + v["byteLength"]])).convert("RGBA")

    @classmethod
    def get(c, n):
        if n not in c.cache:
            c.cache[n] = Model(n)
        return c.cache[n]


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255.0


def tint(im, top, tip=None, lo=0.45):
    """灰階貼圖染色：暗處偏暖紫，不是單純變黑。tip 是髮尾顏色"""
    a = np.asarray(im).astype(float) / 255.0
    l = a[..., :3].mean(-1)
    m = l[a[..., 3] > 0.5]
    l = np.clip((l - np.percentile(m, 2)) / max(1e-3, np.percentile(m, 98) - np.percentile(m, 2)), 0, 1) if m.size and np.ptp(m) > 0.12 else l / max(l.max(), 1e-3)
    c = np.broadcast_to(rgb(top), a.shape[:2] + (3,))
    if tip:
        y = np.linspace(0, 1, a.shape[0])[:, None, None]
        c = c + (rgb(tip) - rgb(top)) * np.clip((y - 0.35) / 0.65, 0, 1) ** 1.3
    dark = c * np.array([lo + 0.05, lo - 0.05, lo + 0.06])
    a[..., :3] = np.clip(dark + (c - dark) * l[..., None], 0, 1)
    return Image.fromarray((a * 255).astype(np.uint8), "RGBA")


def rehue(im, rules):
    """依色相換色：[[色相下限, 上限, 新顏色], …]，亮度紋理保留"""
    import colorsys
    a = np.asarray(im).astype(float) / 255.0
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx, mn = a[..., :3].max(-1), a[..., :3].min(-1)
    d = np.maximum(mx - mn, 1e-5)
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60
    sat = (mx - mn) / np.maximum(mx, 1e-5)
    o = a.copy()
    for lo, hi, smin, smax, col in rules:
        m = (h >= lo) & (h < hi) & (sat >= smin) & (sat < smax) & (a[..., 3] > 0.02)
        if not m.any():
            continue
        l = mx if col[1] == "v" else a[..., :3].mean(-1)
        ref = np.percentile(l[m], 90)
        k = np.clip(l / max(ref, 1e-3), 0, 1.25)[..., None]
        c = rgb(col[0])
        o[..., :3] = np.where(m[..., None], np.clip(c * (0.3 + 0.7 * k) * np.array([1, 0.93 + 0.07 * 1, 1]), 0, 1), o[..., :3])
    return Image.fromarray((o * 255).astype(np.uint8), "RGBA")


def rot(axis, deg):
    a = np.array(axis, float); a /= np.linalg.norm(a)
    t = math.radians(deg); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(t) * K + (1 - math.cos(t)) * K @ K


def curl(m, prims, deg=52):
    """手指彎成握拳，之後手指骨頭就不需要了"""
    R, P = {}, {}
    for side, sg in (("L", 1), ("R", -1)):
        for f in ("Index", "Middle", "Ring", "Little", "Thumb"):
            pr, pp, pq = np.eye(3), None, None
            for k in (1, 2, 3):
                n = "J_Bip_%s_%s%d" % (side, f, k)
                if n not in m.pos: break
                ax = (0, 0, 1) if f != "Thumb" else (0.25, 0.9, 0.35)
                d = deg if f != "Thumb" else 26
                sgn = -1 if m.pos["J_Bip_%s_Hand" % side][0] > 0 else 1
                if f == "Thumb": sgn = -sgn
                r = pr @ rot(ax, d * sgn * (1.25 if k == 2 else 1))
                o = m.pos[n]
                q = o if pp is None else pp + pr @ (o - pq)
                R[n], P[n] = r, (o, q)
                pr, pp, pq = r, q, o
    for p in prims:
        if not any(n in R for n in np.unique(p["j"])): continue
        v, nn = np.zeros_like(p["v"], float), np.zeros_like(p["n"], float)
        for c in range(4):
            for n in np.unique(p["j"][:, c]):
                k = (p["j"][:, c] == n) & (p["w"][:, c] > 0)
                if not k.any(): continue
                w = p["w"][k, c][:, None]
                if n in R:
                    o, q = P[n]
                    v[k] += w * ((p["v"][k] - o) @ R[n].T + q); nn[k] += w * (p["n"][k] @ R[n].T)
                else:
                    v[k] += w * p["v"][k]; nn[k] += w * p["n"][k]
        p["v"], p["n"] = v, nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-6)


KEEP = ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"] + [s + b for s in ("L_", "R_") for b in ("Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot")]


def build(name, r):
    base, hs = Model.get(r["body"]), Model.get(r.get("hair", r["body"]))
    prims = [dict(p) for p in base.prims if not (p["slot"].startswith("hair"))]
    face_w = lambda m: np.ptp(np.concatenate([p["v"] for p in m.prims if p["slot"] == "face"])[:, 0])
    k = face_w(base) / face_w(hs)
    hh, bh = hs.pos["J_Bip_C_Head"], base.pos["J_Bip_C_Head"]
    pos, parent = dict(base.pos), dict(base.parent)
    ren = lambda n: "Hair_" + n if n.startswith("HairJoint") else n
    for n, p in hs.pos.items():
        if n.startswith("HairJoint"):
            pos[ren(n)] = (p - hh) * k + bh; parent[ren(n)] = ren(hs.parent[n])
    for p in hs.prims:
        if p["slot"].startswith("hair"):
            q = dict(p); q["v"] = (p["v"] - hh) * k + bh
            q["j"] = np.array([ren(x) for x in p["j"].reshape(-1)]).reshape(p["j"].shape); prims.append(q)
    for p in prims: p["v"] = p["v"].astype(float)
    curl(base, prims)
    if "mood" in r: mood(r, base, prims)
    # 保留的骨頭：身體、裙子、夠長的髮束
    kids = {}
    for c, q in parent.items(): kids.setdefault(q, []).append(c)
    def chain(n):
        o = [n]
        while True:
            h = [c for c in kids.get(o[-1], []) if c.startswith("Hair_")]
            if not h: return o
            o.append(h[0])
    bones = ["J_Bip_" + ("C_" if b[1] != "_" else "") + b for b in KEEP]
    bones = [b for b in bones if b in pos] + [b for b in pos if b.startswith("J_Sec_") and "Skirt" in b and (b.endswith("0") or b[-1].isalpha()) and not b.endswith("end")]
    long_hair = []
    for n in kids["J_Bip_C_Head"]:
        if n.startswith("Hair_"):
            c = chain(n)
            if len(c) >= 4 and np.linalg.norm(pos[c[0]] - pos[c[-1]]) > 0.16: long_hair.append(c[:-1][:5])
    long_hair.sort(key=lambda c: -np.linalg.norm(pos[c[0]] - pos[c[-1]]))
    for c in long_hair[:7]: bones += c
    def up(n):
        while n not in bones: n = parent[n]
        return n
    to = {n: bones.index(up(n)) if n in parent or n in bones else 0 for n in pos if n in bones or (n in parent and n.split("_")[0] in ("J", "Hair") )}
    # 貼圖
    atlas = Image.new("RGBA", (ATLAS, ATLAS))
    col = r["color"]
    tex = {}
    for s, im in base.tex.items():
        if not s.startswith("hair"): tex[s] = im
    for s, im in hs.tex.items():
        if s.startswith("hair"): tex[s] = tint(im, col["hair"], col.get("tip"))
    for s, (f, sl) in r.get("wear", {}).items(): tex[s] = Model.get(f).tex[sl]
    tex["brow"] = tint(tex["brow"], col.get("brow", col["hair"]))
    tex["iris"] = tint(tex["iris"], col["eye"], lo=0.3)
    if "mood" in r: eyes(tex, r["mood"])
    for s, f in r.get("paint", {}).items(): tex[s] = f(tex[s], sys.modules["__main__"])
    k = np.asarray(tex["skin"].convert("RGBA")).astype(float)
    if (k[..., 3] < 128).mean() > 0.05:      # 有些素材把衣服底下的皮膚設成透明，換穿低領衣服時脖子會不見，補上膚色
        on = k[(k[..., 3] > 200) & (k[..., 0] > 225)][:, :3]
        under = Image.new("RGBA", tex["skin"].size, tuple(int(x) for x in np.median(on, 0)) + (255,))
        tex["skin"] = Image.alpha_composite(under, tex["skin"].convert("RGBA"))
    if "skin" in col:
        for s in ("face", "skin"):
            a = np.asarray(tex[s]).astype(float); a[..., :3] *= rgb(col["skin"]) / rgb("#ffe9da"); tex[s] = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    sw = r.get("swatch", {})
    swn = list(sw)
    for s, (x, y, w, h) in CELL.items():
        if s == "sw":
            for i, n in enumerate(swn): atlas.paste(Image.new("RGBA", (30, 32), tuple(int(c * 255) for c in rgb(sw[n])) + (255,)), (x + i * 32 + 1, y))
        elif s in tex:
            im = tex[s]
            if s.startswith("hair") and s != "hairback": im = im.resize((w // 2, h), Image.LANCZOS); t = Image.new("RGBA", (w, h)); t.paste(im, (0, 0)); t.paste(im, (w // 2, 0)); im = t
            a = np.asarray(im).astype(float); al = a[..., 3:] / 255.0      # 透明處填附近的顏色，縮小後邊緣才不會發黑
            mean = (a[..., :3] * al).sum((0, 1)) / max(al.sum(), 1)
            a[..., :3] = a[..., :3] * al + mean * (1 - al)
            atlas.paste(Image.fromarray(a.astype(np.uint8), "RGBA").resize((w, h), Image.LANCZOS), (x, y))
    meshes = {"Body": [], "Face": []}
    hide = set(r.get("hide", []))
    for p in prims:
        s = p["slot"]
        if s in hide: continue
        uv, tri = p["uv"].copy(), p["i"]
        dom = p["j"][np.arange(len(p["v"])), p["w"].argmax(1)]
        bone = np.array([up(n).split("_")[-1] for n in dom])
        if s == "tops" and r.get("hood", True) is False:      # 帽 T 去掉帽子與拉繩，當成上衣
            hood = np.array(["Hood" in n for n in dom]); tri = tri[~hood[tri].any(1)]
        if s == "tops" and r.get("hem"):      # 外套會蓋住的下襬不要，免得互相穿透
            tri = tri[(p["v"][tri][..., 1] > pos["J_Bip_C_Hips"][1] - 0.02).any(1)]
        if s == "bottoms" and r.get("legs") == "pants" and r.get("boots", True):      # 褲管塞進靴子
            tri = tri[(p["v"][tri][..., 1] > pos["J_Bip_L_LowerLeg"][1] - 0.2).all(1)]
        if s == "skin":      # 衣服底下看不到的皮膚不要
            y = p["v"][:, 1]; nk = pos["J_Bip_C_Neck"][1]
            cut = np.isin(bone, ["Hips", "Spine", "Chest", "UpperChest", "Shoulder"]) & (y < nk - r.get("collar", 0.055))
            cut |= np.array(["Skirt" in n for n in dom])
            if r.get("sleeve", "long") == "long": cut |= np.isin(bone, ["UpperArm", "LowerArm"]) & (np.abs(p["v"][:, 0]) < abs(pos["J_Bip_L_Hand"][0]) - 0.045)
            else: cut |= (bone == "UpperArm") & (np.abs(p["v"][:, 0]) < abs(pos["J_Bip_L_UpperArm"][0]) + 0.06)
            if r.get("legs") == "pants": cut |= np.isin(bone, ["UpperLeg", "LowerLeg"])
            else: cut |= (bone == "UpperLeg") & (y > pos["J_Bip_L_UpperLeg"][1] - r.get("skirt", 0.2))
            tri = tri[~cut[tri].all(1)]
        # 貼圖座標搬到自己的格子
        x, y, w, h = CELL[s]
        if s.startswith("hair") and s != "hairback":
            f = np.floor(uv[tri].min(1)); nu = []; nt = []      # 髮束的貼圖會繞一圈，格子裡放了兩份
            off = np.zeros((len(uv), 2)); off[tri.reshape(-1)] = np.repeat(f, 3, 0); uv = uv - off
            uv[:, 0] = np.clip(uv[:, 0], 0, 2) / 2; uv[:, 1] = np.clip(uv[:, 1], 0, 1)
        uv = np.clip(uv, 0, 1)
        uv = np.stack([x + 1 + uv[:, 0] * (w - 2), y + 1 + uv[:, 1] * (h - 2)], 1)
        for i, n in enumerate(swn):      # 手套、褲襪：整塊改用單一顏色
            if s != "skin": break
            m = {"glove": bone == "Hand", "arm": bone == "LowerArm", "tights": np.isin(bone, ["UpperLeg", "LowerLeg", "Foot"]), "sock": np.isin(bone, ["LowerLeg", "Foot"])}.get(n)
            if m is not None: uv[m] = [CELL["sw"][0] + i * 32 + 16, CELL["sw"][1] + 16]
        # 全透明的面不要
        al = np.asarray(atlas)[..., 3]
        px = np.clip(uv.astype(int), 0, ATLAS - 1)
        if s not in ("light", "line", "lash", "brow"):
            mid = np.clip(uv[tri].mean(1).astype(int), 0, ATLAS - 1)
            tri = tri[(al[px[tri][..., 1], px[tri][..., 0]] > 20).any(1) | (al[mid[:, 1], mid[:, 0]] > 20)]
        j = np.vectorize(lambda n: to.get(n, 0))(p["j"]); w4 = p["w"]
        kind = "Face" if p["t"] else "Body"
        tri = slim(p["v"], p["n"], uv / ATLAS, tri, (1.0 if "mood" in r else 0.62) if p["t"] else 0.36 if s.startswith("hair") else 0.5)
        meshes[kind].append((p["v"], p["n"], uv / ATLAS, j, w4, tri, p["t"]))
    write(name, r, meshes, bones, pos, up, parent, atlas, long_hair[:7])


def mood(r, m, prims):
    """改變平常的表情：烤進嘴與眉的表情、放大眼睛、剪短瀏海。眨眼等變形一起換算，才會閉得起來"""
    o = r["mood"]
    white = np.concatenate([p["v"] for p in prims if p["slot"] == "iris"])
    ex, ey = np.abs(white[:, 0]).mean(), (white[:, 1].min() + white[:, 1].max()) / 2
    low = white[:, 1].min()
    mouth = np.concatenate([p["v"] for p in prims if p["slot"] == "mouth"])[:, 1].mean()
    def big(v):
        d = np.stack([np.abs(v[:, 0]) - ex, v[:, 1] - ey], 1)
        k = np.clip(1.5 - np.hypot(d[:, 0] / 0.036, d[:, 1] / 0.034), 0, 1); k = k * k * (3 - 2 * k) * (v[:, 2] < -0.03)
        q = v.copy()
        q[:, 0] += np.sign(v[:, 0]) * d[:, 0] * (o["eye"][0] - 1) * k
        q[:, 1] += (v[:, 1] - low) * (o["eye"][1] - 1) * k      # 下眼瞼不動，往上張開
        return q
    for p in prims:
        if p["t"]:
            src = p["v"]; v = src.copy()
            for n, w in o["face"].items():
                if n in p.get("all", {}): i, use = p["all"][n]; v = v + m.acc(i)[use] * w
            fit = big(v)
            p["t"] = {n: big(v + d) - fit for n, d in p["t"].items()}
            if p["slot"] == "brow": fit = fit + np.array([0, o["brow"], -0.011])      # 眉毛畫在瀏海前面，動漫常用的畫法
            else:      # 嘴角往上彎
                c = np.exp(-((fit[:, 1] - mouth) / 0.011) ** 2) * (fit[:, 2] < -0.05) * np.exp(-np.maximum(np.abs(fit[:, 0]) - 0.03, 0) / 0.01)
                fit[:, 1] += o["smile"] * np.minimum((fit[:, 0] / 0.026) ** 2, 1.4) * c
            calm = src.copy()      # 收起笑容：嘴巴回到原樣，眼睛仍是放大的
            for n, w in o["face"].items():
                if n in p.get("all", {}) and not n.startswith("MTH"): i, use = p["all"][n]; calm = calm + m.acc(i)[use] * w
            p["t"]["Fcl_MTH_Calm"] = big(calm) + (np.array([0, o["brow"], -0.011]) if p["slot"] == "brow" else 0) - fit
            p["v"] = fit
        elif p["slot"].startswith("hair"):      # 瀏海往上收，長短錯落
            v = p["v"]; top = ey + 0.105
            k = (v[:, 2] < -0.045) & (np.abs(v[:, 0]) < 0.078) & (v[:, 1] < top) & (v[:, 1] > ey - 0.01)
            lift = o["bangs"] * (1 + 0.45 * np.sin(v[:, 0] * 150 + 0.6))
            v[k, 1] += (lift * np.clip((top - v[:, 1]) / (top - ey - 0.02), 0, 1.1) ** 1.3)[k]


def eyes(tex, o):
    """睫毛加深、眼睛亮點加大、臉頰紅潤"""
    from PIL import ImageDraw, ImageFilter
    for s in ("lash", "line"):
        a = np.asarray(tex[s]).astype(float).copy(); a[..., :3] = rgb(o["lash"]) * 255; a[..., 3] = np.clip(a[..., 3] * 1.45, 0, 255)
        tex[s] = Image.fromarray(a.astype(np.uint8), "RGBA")
    a = np.asarray(tex["iris"]).astype(float); H = a.shape[0]
    y = np.linspace(0, 1, H)[:, None, None]
    glow = np.clip((y - 0.42) / 0.3, 0, 1)      # 下半部發亮
    a[..., :3] = np.clip(a[..., :3] * (1.12 + 0.35 * glow) + rgb(o["glow"]) * 255 * 0.28 * glow, 0, 255)
    tex["iris"] = Image.fromarray(a.astype(np.uint8), "RGBA")
    im = tex["light"].copy(); W, H = im.size; d = ImageDraw.Draw(im)
    for cx in (0.18, 0.69): d.ellipse([(cx - 0.036) * W, 0.29 * H, (cx + 0.036) * W, 0.5 * H], fill=(255, 255, 255, 255))
    for cx in (0.325, 0.82): d.ellipse([(cx - 0.017) * W, 0.58 * H, (cx + 0.017) * W, 0.68 * H], fill=(255, 255, 240, 255))
    tex["light"] = im
    f = tex["face"]; W, H = f.size; g = Image.new("RGBA", f.size, (255, 120, 104, 0)); m = Image.new("L", f.size, 0); d = ImageDraw.Draw(m)
    for cx in (0.305, 0.695): d.ellipse([(cx - 0.07) * W, 0.6 * H, (cx + 0.07) * W, 0.685 * H], fill=int(255 * o["blush"]))
    g.putalpha(m.filter(ImageFilter.GaussianBlur(W * 0.022))); tex["face"] = Image.alpha_composite(f, g)


def slim(v, n, uv, tri, keep):
    """減面：保留外形、貼圖座標與法線（pip install meshoptimizer）"""
    import ctypes as C, meshoptimizer as mo, meshoptimizer.simplifier as ms
    U, F, Z = C.POINTER(C.c_uint), C.POINTER(C.c_float), C.c_size_t      # 套件沒有宣告參數型別
    ms.lib.meshopt_simplifyWithAttributes.argtypes = [U, U, Z, F, Z, Z, F, Z, F, Z, C.POINTER(C.c_ubyte), Z, C.c_float, C.c_uint, F]; ms.lib.meshopt_simplifyWithAttributes.restype = Z
    if len(tri) < 200: return tri
    i = np.ascontiguousarray(tri.reshape(-1).astype(np.uint32)); o = np.zeros_like(i)
    at = np.ascontiguousarray(np.concatenate([n, uv], 1).astype(np.float32))
    k = mo.simplify_with_attributes(o, i, np.ascontiguousarray(v.astype(np.float32)), at, np.array([0.15] * 3 + [1.0] * 2, np.float32), target_index_count=int(len(i) * keep) // 3 * 3, target_error=0.02)
    return o[:k].reshape(-1, 3).astype(tri.dtype)


def write(name, r, meshes, bones, pos, up, parent, atlas, hair):
    buf, views, accs = bytearray(), [], []
    def add(a, ty, target=None, mm=False):
        while len(buf) % 4: buf.append(0)
        views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": a.nbytes, **({"target": target} if target else {})}); buf.extend(a.tobytes())
        q = {"bufferView": len(views) - 1, "componentType": {np.dtype(np.float32): 5126, np.dtype(np.uint16): 5123, np.dtype(np.uint32): 5125, np.dtype(np.uint8): 5121}[a.dtype], "count": len(a), "type": ty}
        if mm: q["min"], q["max"] = a.min(0).tolist(), a.max(0).tolist()
        accs.append(q); return len(accs) - 1
    nodes, root = [], []
    for i, b in enumerate(bones):
        pa = up(parent[b]) if b != "J_Bip_C_Hips" else None
        nodes.append({"name": b.replace("J_Bip_C_", "").replace("J_Bip_", "").replace("J_Sec_", ""), "translation": (pos[b] - (pos[pa] if pa else 0)).tolist()})
        if pa: nodes[bones.index(pa)].setdefault("children", []).append(i)
    ibm = np.stack([np.eye(4) for _ in bones]).astype(np.float32)
    for i, b in enumerate(bones): ibm[i, 3, :3] = -pos[b]
    ib = add(ibm.reshape(-1, 16), "MAT4")
    out, total = [], 0
    for mn, L in meshes.items():
        o, V, T = 0, [], []
        for q in L: T.append(q[5] + o); V.append(q); o += len(q[0])
        v = np.concatenate([q[0] for q in V]); n = np.concatenate([q[1] for q in V]); uv = np.concatenate([q[2] for q in V]); j = np.concatenate([q[3] for q in V]); w = np.concatenate([q[4] for q in V]); t = np.concatenate(T)
        use, inv = np.unique(t.reshape(-1), return_inverse=True); total += len(t)
        w = w / np.maximum(w.sum(1, keepdims=True), 1e-6)
        p = {"attributes": {"POSITION": add(v[use].astype(np.float32), "VEC3", 34962, True), "NORMAL": add(n[use].astype(np.float32), "VEC3", 34962), "TEXCOORD_0": add(uv[use].astype(np.float32), "VEC2", 34962),
             "JOINTS_0": add(j[use].astype(np.uint16), "VEC4", 34962), "WEIGHTS_0": add(w[use].astype(np.float32), "VEC4", 34962)}, "indices": add(inv.astype(np.uint32), "SCALAR", 34963), "material": 0}
        m = {"name": mn, "primitives": [p]}
        if mn == "Face":
            keys = KEYS + (["Fcl_MTH_Calm"] if "mood" in r else [])
            p["targets"] = [{"POSITION": add(np.concatenate([q[6].get(k, np.zeros_like(q[0])) for q in V])[use].astype(np.float32), "VEC3", None, True)} for k in keys]
            m["extras"] = {"targetNames": [k.split("_", 1)[1] for k in keys]}
        out.append(m)
    b = io.BytesIO(); atlas.save(b, "PNG", optimize=True)
    while len(buf) % 4: buf.append(0)
    views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(b.getvalue())}); buf.extend(b.getvalue())
    nb = len(nodes)
    nodes += [{"name": m["name"], "mesh": i, "skin": 0} for i, m in enumerate(out)] + [{"name": name, "children": [0] + [nb + i for i in range(len(out))]}]
    g = {"asset": {"version": "2.0", "generator": "royal-forge people"}, "scene": 0, "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes, "skins": [{"joints": list(range(nb)), "inverseBindMatrices": ib, "skeleton": 0}],
         "meshes": out, "materials": [{"name": "people", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0}, "alphaMode": "MASK"}], "textures": [{"source": 0}], "images": [{"bufferView": len(views) - 1, "mimeType": "image/png", "name": name}],
         "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(buf)}]}
    js = json.dumps(g, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
    while len(buf) % 4: buf.append(0)
    with open(os.path.join(OUT, name + ".glb"), "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(buf)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(buf), 0x004E4942) + buf)
    print(name, "三角形", total, "骨頭", nb, "髮束", [len(c) for c in hair], "%d KB" % (os.path.getsize(os.path.join(OUT, name + ".glb")) // 1024))


if __name__ == "__main__":
    for n, r in RECIPES.items():
        if len(sys.argv) < 4 or n in sys.argv[3:]: build(n, r)
