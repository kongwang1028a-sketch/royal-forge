"""每個角色的組成。body：身體與臉；hair：髮型；wear：改用別人的服裝貼圖；paint：重新上色"""
import numpy as np
from PIL import Image, ImageDraw

ALL = (0, 360)


def dirndl(main, apron, blouse=None, trim="#d8a050"):
    """圍裙洋裝：綠色換成 main，白圍裙換成 apron"""
    def f(im, t):
        W, H = im.size
        o = t.rehue(im, [(60, 170, 0.12, 2, (main, "v"))] + ([(20, 60, 0.05, 0.4, (blouse, "v"))] if blouse else []))
        a = np.asarray(o).copy(); src = np.asarray(im).astype(float) / 255
        y, x = np.mgrid[0:H, 0:W]; y = y / H; x = x / W
        sat = (src[..., :3].max(-1) - src[..., :3].min(-1)) / np.maximum(src[..., :3].max(-1), 1e-3)
        white = (sat < 0.16) & (src[..., :3].mean(-1) > 0.55) & (y > 0.42) & (y < 0.87)
        l = src[..., :3].mean(-1); c = t.rgb(apron) * 255
        for k in range(3): a[..., k] = np.where(white, np.clip(c[k] * (0.35 + 0.68 * l), 0, 255), a[..., k])
        return Image.fromarray(a, "RGBA")
    return f


def plain(c, lo=0.45):
    return lambda im, t: t.tint(im, c, lo=lo)


def gown(main, skirt=None, trim=None, sleeve=None, panel=None):
    """白洋裝當底稿：上身、裙子、袖子、裙襬滾邊、前片各自上色"""
    def f(im, t):
        W, H = im.size
        a = np.asarray(t.tint(im, main)).copy()
        y, x = np.mgrid[0:H, 0:W]; y = y / H; x = x / W
        def put(m, c):
            b = np.asarray(t.tint(im, c)); a[m] = b[m]
        if skirt: put(y > 0.515, skirt)
        if sleeve: put((y < 0.515) & ((x < 0.26) | (x > 0.74)), sleeve)
        if panel: put((y > 0.24) & (abs(x - 0.5) < 0.075 + 0.05 * np.clip(y - 0.52, 0, 1)), panel)
        if trim:
            put((y > 0.905) & (y < 0.925), trim); put((y > 0.5) & (y < 0.535), trim); put((y > 0.465) & (y < 0.49) & ((x < 0.26) | (x > 0.74)), trim)
            if panel: put((y > 0.24) & (abs(abs(x - 0.5) - 0.08 - 0.05 * np.clip(y - 0.52, 0, 1)) < 0.006), trim)
        return Image.fromarray(a, "RGBA")
    return f


def vest(body, shirt, tie):
    """學生背心改成騎裝：藍色換領巾，深色換背心，白色換襯衫"""
    def f(im, t):
        a = np.asarray(im).astype(float) / 255; l = a[..., :3].mean(-1); mx = a[..., :3].max(-1); sat = (mx - a[..., :3].min(-1)) / np.maximum(mx, 1e-3)
        H = a.shape[0]; y = np.mgrid[0:H, 0:a.shape[1]][0] / H
        blue = (a[..., 2] > 0.5) & (sat > 0.45); white = ~blue & (l > 0.42) & (y < 0.55)
        o = a.copy()
        dk = np.clip((l - 0.05) / 0.28, 0, 1)
        for k in range(3):
            o[..., k] = t.rgb(body)[k] * (0.5 + 0.62 * dk)
            o[..., k] = np.where(white, t.rgb(shirt)[k] * (0.45 + 0.6 * l), o[..., k]); o[..., k] = np.where(blue, t.rgb(tie)[k] * (0.45 + 0.6 * mx), o[..., k])
        return Image.fromarray((np.clip(o, 0, 1) * 255).astype(np.uint8), "RGBA")
    return f


def cloth(c):
    """深色褲裙：把皺褶拉亮再染色"""
    def f(im, t):
        a = np.asarray(im).astype(float) / 255; l = a[..., :3].mean(-1); m = a[..., 3] > 0.5; hi = np.percentile(l[m], 97)
        k = np.clip(l / hi, 0, 1)
        for i in range(3): a[..., i] = t.rgb(c)[i] * (0.5 + 0.55 * k)
        return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA")
    return f


V, S, D, F, M, K = "Victoria_Rubin", "Sendagaya_Shino", "Darkness_Shibu", "HairSample_Female", "HairSample_Male", "Sakurada_Fumiriya"
DIRNDL = {"tops": ("Vivi", "tops"), "shoes": ("Vivi", "shoes")}
RECIPES = {
    "lien": {"body": V, "wear": DIRNDL, "paint": {"tops": dirndl("#8a4f2e", "#5f3a26")}, "swatch": {"glove": "#6a4228", "tights": "#4a342c"}, "color": {"hair": "#c8372c", "tip": "#e8623c", "eye": "#46c878", "brow": "#8a2a22"},
             "mood": {"face": {"MTH_Fun": 0.5, "MTH_Joy": 0.3, "BRW_Joy": 0.6}, "eye": (1.1, 1.24), "brow": 0.002, "smile": 0.0055, "bangs": 0.032, "lash": "#4a1a1c", "glow": "#a8f070", "blush": 0.34}},
    "mother": {"body": D, "hair": "Vivi", "wear": DIRNDL, "paint": {"tops": dirndl("#a8657a", "#f4e9dc")}, "swatch": {"tights": "#6a4a4e"}, "color": {"hair": "#96583c", "tip": "#b87850", "eye": "#7a9a52"}},
    "ada": {"body": "Sendagaya_Shibu", "sleeve": "short", "wear": {"shoes": ("Vivi", "shoes")}, "paint": {"tops": vest("#6d7c3c", "#efe2c4", "#c8563a"), "bottoms": cloth("#7a5434")}, "swatch": {"glove": "#6a4630", "tights": "#4a3a30"}, "color": {"hair": "#5a3424", "tip": "#8a5234", "eye": "#e09a34", "skin": "#f6d2b4"}},
    "sia": {"body": D, "hair": S, "wear": {"tops": (F, "tops"), "shoes": ("Vivi", "shoes")}, "paint": {"tops": gown("#7a4a9a", "#6a3f8c", "#f0cd6e", "#9a6cb8", "#f2e6f4")}, "swatch": {"tights": "#efe4f4"}, "color": {"hair": "#f0d488", "tip": "#fbeebc", "eye": "#8a6ae0"}},
    "mila": {"collar": 0.02, "body": F, "hair": S, "paint": {"tops": gown("#fbf8f2", "#f4f1ee", "#dcb95e", "#fbf8f2", "#6f96d0")}, "swatch": {"tights": "#f4f1ee"}, "color": {"hair": "#b4cfee", "tip": "#e2effc", "eye": "#5a8ae0"}},
    "baker": {"body": F, "hair": "Vivi", "wear": DIRNDL, "paint": {"tops": dirndl("#e09048", "#fff6e6")}, "swatch": {"tights": "#7a4a30"}, "color": {"hair": "#b4703c", "tip": "#d89858", "eye": "#8a6a34"}},
    "kai": {"hem": True, "body": K, "sleeve": "short", "legs": "pants", "paint": {"tops": vest("#3c4f86", "#dfe6f2", "#e0bb5c"), "bottoms": cloth("#2f3a58"), "shoes": cloth("#59647a")}, "swatch": {"arm": "#2f3f70", "glove": "#59647a"}, "color": {"hair": "#e4b84e", "tip": "#f8e09a", "eye": "#4a8ae0"}},
    "noa": {"hem": True, "body": M, "hood": False, "legs": "pants", "paint": {"tops": plain("#3f7a6c"), "bottoms": cloth("#5a4a3a"), "shoes": cloth("#5a4030")}, "color": {"hair": "#c4ccd4", "tip": "#eef2f6", "eye": "#3fb090"}},
    "baro": {"hem": True, "body": M, "hood": False, "legs": "pants", "paint": {"tops": plain("#8a4634"), "bottoms": cloth("#4f3e36"), "shoes": cloth("#4a3020")}, "swatch": {"glove": "#5a3c28"}, "color": {"hair": "#6e5040", "eye": "#8a6a44", "skin": "#eec29c"}},
    "glen": {"hem": True, "body": K, "hair": M, "sleeve": "short", "legs": "pants", "paint": {"tops": vest("#5a3f78", "#efe6f0", "#d8b050"), "bottoms": cloth("#2c2636"), "shoes": cloth("#2a2430")}, "swatch": {"arm": "#4a3464", "glove": "#f0ecf0"}, "color": {"hair": "#3c3444", "tip": "#5c4c6c", "eye": "#a06ad0"}},
    "messenger": {"hem": True, "body": K, "hair": M, "sleeve": "short", "legs": "pants", "paint": {"tops": vest("#b03c3a", "#f4ead4", "#e8c25a"), "bottoms": cloth("#cdb894"), "shoes": cloth("#5a3c2a")}, "swatch": {"arm": "#8a302e", "glove": "#6a4630"}, "color": {"hair": "#6a4630", "eye": "#8a6030"}},
    "guard": {"hem": True, "body": K, "hair": M, "sleeve": "short", "legs": "pants", "paint": {"tops": vest("#6a7288", "#9aa4b4", "#8a3a34"), "bottoms": cloth("#3f4658"), "shoes": cloth("#4a4038")}, "swatch": {"arm": "#5a6278", "glove": "#4a4038"}, "color": {"hair": "#5a4636", "eye": "#5a8ab0"}},
    "kid": {"body": M, "boots": False, "hood": False, "legs": "pants", "paint": {"tops": plain("#e8c04e"), "bottoms": cloth("#4a6a9a"), "shoes": cloth("#6a4630")}, "color": {"hair": "#8a5230", "tip": "#b07848", "eye": "#6aa048"}},
    "king": {"hem": True, "body": M, "hood": False, "hair": S, "legs": "pants", "paint": {"tops": plain("#4a3a5c"), "bottoms": cloth("#2c2236"), "shoes": cloth("#2a2030")}, "swatch": {"glove": "#2a2030"}, "color": {"hair": "#dcd8e8", "tip": "#ffffff", "eye": "#e83a4a", "skin": "#eadcdc"}},
    "merc": {"hem": True, "body": K, "sleeve": "short", "legs": "pants", "paint": {"tops": vest("#8a4a38", "#e8d4b4", "#c89a5a"), "bottoms": cloth("#4a3c38"), "shoes": cloth("#4a3020")}, "swatch": {"arm": "#e0c8a4", "glove": "#5a3c28"}, "color": {"hair": "#6a4a30", "tip": "#9a7048", "eye": "#7a8a4a"}},
    "ranger": {"hem": True, "body": M, "hood": False, "legs": "pants", "paint": {"tops": plain("#6a7a44"), "bottoms": cloth("#5a4632"), "shoes": cloth("#6a4630")}, "swatch": {"glove": "#6a4630"}, "color": {"hair": "#5a3a28", "tip": "#7a543a", "eye": "#7a6a3a"}},
    "noble": {"hem": True, "body": K, "sleeve": "short", "legs": "pants", "paint": {"tops": vest("#5a6ab0", "#ffffff", "#f0d080"), "bottoms": cloth("#3a3a58"), "shoes": cloth("#2a2a38")}, "swatch": {"arm": "#4a5aa0", "glove": "#f4f2f0"}, "color": {"hair": "#e0c878", "tip": "#f8ecb8", "eye": "#5a7ad8"}},
    "nun": {"collar": 0.02, "body": F, "hair": D, "paint": {"tops": gown("#5a6484", "#4a5474", "#dfe4f0", "#5a6484", "#f4f4f6")}, "swatch": {"tights": "#3a4258"}, "color": {"hair": "#d8b090", "tip": "#eccdb0", "eye": "#6a8ab0"}},
    "rover": {"body": "Sendagaya_Shibu", "hair": V, "sleeve": "short", "wear": {"shoes": ("Vivi", "shoes")}, "paint": {"tops": vest("#a04a5a", "#f0dcc4", "#e0b050"), "bottoms": cloth("#4a3a48")}, "swatch": {"glove": "#5a3a30", "tights": "#3a2e38"}, "color": {"hair": "#7a4ab0", "tip": "#b07ad8", "eye": "#d05a80"}},
}
