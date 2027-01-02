class_name Billet
extends RefCounted
## 一塊可以自由變形的鋼。沿長度切成 N 段，每段記錄左右寬度、厚度、彎曲、溫度、硬度、刃口。
## 敲打、裁切、淬火、研磨都只改這些數字；模型、分數、名字全部由它們算出來。
## 座標：x 沿刀身（0 是根部），y 是厚度方向，z 是寬度方向（負是左、正是右）。

const N: int = 40
const TANG: Dictionary = {"sword": 0.34, "dagger": 0.24, "spear": 0.24, "axe": 0.0, "pickaxe": 0.0}
const LENGTH: Dictionary = {"sword": 1.8, "dagger": 0.98, "spear": 0.72, "axe": 0.72, "pickaxe": 1.45}
const ENDS: Array = ["axe", "pickaxe"]      # 刃口在末端，不在兩側

var id: String = "sword"
var ds: PackedFloat32Array = PackedFloat32Array()      # 這一段的長度
var zl: PackedFloat32Array = PackedFloat32Array()      # 左緣、右緣
var zr: PackedFloat32Array = PackedFloat32Array()
var th: PackedFloat32Array = PackedFloat32Array()      # 半厚
var cv: PackedFloat32Array = PackedFloat32Array()      # 平面內的彎（弧度／段）
var wp: PackedFloat32Array = PackedFloat32Array()      # 上下翹曲
var gl: PackedFloat32Array = PackedFloat32Array()      # 左右刃口磨好的程度 0–1
var gr: PackedFloat32Array = PackedFloat32Array()
var al: PackedFloat32Array = PackedFloat32Array()      # 刃口角度
var ar: PackedFloat32Array = PackedFloat32Array()
var pol: PackedFloat32Array = PackedFloat32Array()     # 刀面磨亮 0–1
var scr: PackedFloat32Array = PackedFloat32Array()     # 磨痕方向 −1–1
var temp: PackedFloat32Array = PackedFloat32Array()
var hard: PackedFloat32Array = PackedFloat32Array()    # 淬硬比例
var tmp: PackedFloat32Array = PackedFloat32Array()     # 回火到過的最高溫
var dent: PackedFloat32Array = PackedFloat32Array()    # 鎚痕：兩面 × N × 3
var crack_at: int = -1
const KEEP: Array = ["ds", "zl", "zr", "th", "cv", "wp", "gl", "gr", "al", "ar", "pol", "scr", "temp", "hard", "tmp"]


## 圖紙：位置 t 的半寬與半厚
static func plan(w: String, t: float) -> Vector2:
	match w:
		"sword": return Vector2(0.1 * (1.0 - 0.2 * t) * _tip(t, 0.84), 0.021)
		"dagger": return Vector2(0.092 * (1.0 - 0.22 * t * t) * _tip(t, 0.62), 0.02)
		"spear": return Vector2(0.12 * minf(1.0, 0.45 + t * 2.4) * _tip(t, 0.3), 0.022)
		"axe": return Vector2(0.1 if t < 0.35 else lerpf(0.1, 0.235, pow((t - 0.35) / 0.65, 1.2)), lerpf(0.068, 0.018, smoothstep(0.1, 1.0, t)))
	var q: float = absf(t * 2.0 - 1.0)
	return Vector2(lerpf(0.082, 0.036, q * q), lerpf(0.062, 0.028, q * q))


static func _tip(t: float, from: float) -> float:
	return 1.0 if t < from else maxf(0.03, 1.0 - pow((t - from) / (1.0 - from), 1.5))


static func stock(w: String) -> Billet:
	var b: Billet = Billet.new()
	b.id = w
	var vol: float = 0.0
	for i: int in 50:
		var p: Vector2 = plan(w, i / 49.0)
		vol += 4.0 * p.x * p.y * float(LENGTH[w]) / 50.0
	var l: float = float(LENGTH[w]) * (0.74 if w == "axe" else 0.66)
	var h: float = sqrt(vol * 1.16 / (4.0 * l) / 1.25)
	for k: String in KEEP:
		var a: PackedFloat32Array = PackedFloat32Array()
		a.resize(N)
		a.fill({"ds": l / (N - 1), "zl": -h * 1.25, "zr": h * 1.25, "th": h, "temp": 25.0, "tmp": 25.0, "al": 20.0, "ar": 20.0}.get(k, 0.0))
		b.set(k, a)
	b.dent.resize(2 * N * 3)
	return b


func length() -> float:
	var s: float = 0.0
	for i: int in N - 1: s += ds[i]
	return s


func at(i: int) -> float:
	var s: float = 0.0
	for k: int in i: s += ds[k]
	return s


func ring_at(x: float) -> int:
	var s: float = 0.0
	for i: int in N - 1:
		if s + ds[i] * 0.5 >= x: return i
		s += ds[i]
	return N - 1


func volume() -> float:
	var s: float = 0.0
	for i: int in N - 1: s += (zr[i] - zl[i] + zr[i + 1] - zl[i + 1]) * (th[i] + th[i + 1]) / 2.0 * ds[i]
	return s


func mean(k: String) -> float:
	var s: float = 0.0
	for v: float in get(k): s += v
	return s / N


## 中心線：每圈的位置與平面內角度
func spine() -> Array:
	return spine_of(ds, cv, wp)


static func spine_of(d: PackedFloat32Array, c: PackedFloat32Array, w: PackedFloat32Array) -> Array:
	var p: Vector3 = Vector3.ZERO
	var a: float = 0.0
	var b: float = 0.0
	var out: Array = []
	for i: int in N:
		out.append([p, a])
		a += c[i]
		b += w[i]
		p += Vector3(cos(a) * cos(b), sin(b), sin(a)) * d[i]
	return out


# ---- 敲打 ----
## x：刀身位置；u：橫向 −1 左緣、1 右緣；face：0 正面、1 左緣朝上、2 背面、3 右緣朝上；peen：尖頭
## 回傳 {soft, temp}
func hit(x: float, u: float, power: float, face: int, peen: bool) -> Dictionary:
	var c: int = ring_at(x)
	var t0: float = temp[c]
	var soft: float = clampf((t0 - 680.0) / 370.0, 0.0, 1.0)
	var sig: float = 0.075 if peen else 0.115
	var s: float = -x
	var edge: bool = face % 2 == 1
	for i: int in N:
		var g: float = exp(-pow(s / sig, 2.0))
		s += ds[i]
		if g < 0.01: continue
		var loc: float = power * g * clampf((temp[i] - 680.0) / 370.0, 0.0, 1.0)
		var mid: float = (zl[i] + zr[i]) / 2.0
		var half: float = (zr[i] - zl[i]) / 2.0
		if edge:      # 立起來敲：變窄、變厚，往下彎
			var k: float = 0.2 * loc * clampf((half - 0.02) / 0.04, 0.0, 1.0)
			var side: float = -1.0 if face == 1 else 1.0
			var new_half: float = half * exp(-k)
			mid -= side * (half - new_half) * 0.5
			zl[i] = mid - new_half
			zr[i] = mid + new_half
			th[i] *= exp(k * 0.52)
			ds[i] *= exp(k * 0.48)      # 三個方向的真應變相加為零：體積不變
			cv[i] -= side * 0.011 * loc
		else:
			var k: float = (0.3 if peen else 0.27) * loc * clampf((th[i] - 0.01) / 0.016, 0.0, 1.0)
			var v: float = u if face == 0 else -u
			var wide: float = k * (0.16 if peen else 0.56)
			th[i] *= exp(-k)
			ds[i] *= exp(k - wide)
			zl[i] = mid - half * exp(wide * (1.0 - 0.7 * v))
			zr[i] = mid + half * exp(wide * (1.0 + 0.7 * v))
			cv[i] -= signf(v) * maxf(0.0, absf(v) - 0.28) * k * 0.1      # 敲哪一側，那一側就變長，刀身往另一側彎
			wp[i] *= 1.0 - 0.7 * g * power * maxf(0.25, soft)
			var f: int = (0 if face == 0 else 1) * N * 3
			for q: int in 3:
				var du: float = (q - 1) * 0.6 - v
				var m: float = exp(-du * du * 3.0) * g * soft
				dent[f + i * 3 + q] = clampf(dent[f + i * 3 + q] * (1.0 - 0.45 * m) - 0.17 * power * m * (1.0 - 1.6 * (1.0 - g)), -0.24, 0.14)
		gl[i] *= 1.0 - 0.8 * loc      # 重敲會把磨好的刃口敲掉
		gr[i] *= 1.0 - 0.8 * loc
	_relax(c)
	return {"soft": soft, "temp": t0}


func _relax(c: int) -> void:
	for a: PackedFloat32Array in [th, zl, zr, ds]:
		var o: PackedFloat32Array = a.duplicate()
		for i: int in range(maxi(1, c - 5), mini(N - 1, c + 6)):
			a[i] = lerpf(o[i], (o[i - 1] + o[i + 1]) / 2.0, 0.1)


## 熱切：點中間是切短，點兩側是斜斜切掉那一角
func cut(x: float, u: float) -> bool:
	if temp[ring_at(x)] < 750.0:
		return false
	var l: float = length()
	if x < l * (0.3 if absf(u) < 0.34 else 0.08):
		return false
	var end: float = l
	if absf(u) < 0.34:
		end = x
	else:
		var c: int = ring_at(x)
		var a: float = zr[c] if u > 0.0 else zl[c]
		var b: float = lerpf(a, zl[c] if u > 0.0 else zr[c], 0.62)      # 切過中線一點，兩側各切一刀就成尖端
		var s: float = 0.0
		for i: int in N:
			if s > x:
				var line: float = lerpf(a, b, pow((s - x) / maxf(l - x, 0.001), 1.25))
				if u > 0.0: zr[i] = minf(zr[i], line)
				else: zl[i] = maxf(zl[i], line)
			s += ds[i]
		s = 0.0
		for i: int in N:
			if zr[i] - zl[i] < 0.007:
				end = s
				break
			s += ds[i]
	_shorten(maxf(end, l * 0.3))
	return true


func _shorten(l: float) -> void:
	var old: float = length()
	if l >= old - 0.001:
		return
	var step: float = l / (N - 1)
	var src: Dictionary = {}
	for k: String in KEEP: src[k] = (get(k) as PackedFloat32Array).duplicate()
	var d0: PackedFloat32Array = dent.duplicate()
	var i: int = 0
	var s: float = 0.0
	for j: int in N:
		var x: float = j * step
		while i < N - 2 and s + src["ds"][i] < x:
			s += src["ds"][i]
			i += 1
		var f: float = clampf((x - s) / maxf(src["ds"][i], 0.0001), 0.0, 1.0)
		for k: String in KEEP:
			(get(k) as PackedFloat32Array)[j] = lerpf(src[k][i], src[k][i + 1], f) * (step / src["ds"][i] if k in ["cv", "wp"] else 1.0)
		ds[j] = step
		for m: int in 2:
			for q: int in 3: dent[(m * N + j) * 3 + q] = lerpf(d0[(m * N + i) * 3 + q], d0[(m * N + i + 1) * 3 + q], f)


# ---- 溫度 ----
## k：每段靠近火的程度（0 在空氣中），furnace 爐溫。回傳燒過頭的段數
func heat(dt: float, k: PackedFloat32Array, furnace: float, carbon: float) -> int:
	var burn: int = 0
	var crit: float = ForgeMath.critical_temp(carbon)
	var lim: float = ForgeMath.burn_temp(carbon)
	for i: int in N:
		var t: float = temp[i]
		if not k.is_empty() and k[i] > 0.04:
			var goal: float = 25.0 + (furnace - 25.0) * k[i]
			if goal > t: t += (goal - t) / (7.0 * clampf(th[i] / 0.036, 0.55, 1.3)) * dt
			else: t += (goal - t) * 0.06 * dt
		else:
			t = ForgeMath.cool_step(t, dt * (0.55 if t > 950.0 else 0.4) * clampf(0.034 / th[i], 0.75, 1.5)) - (0.03 if t < 500.0 else 0.012) * (t - 25.0) * dt
		temp[i] = t
		if t > crit:
			hard[i] = 0.0
			tmp[i] = 25.0
		elif tmp[i] < 0.0:      # 淬火中：冷透了才開始算回火
			if t < 200.0: tmp[i] = 25.0
		elif hard[i] > 0.0: tmp[i] = maxf(tmp[i], t)
		if t > 720.0:      # 重新燒紅會長回黑皮
			pol[i] = maxf(0.0, pol[i] - 0.5 * dt)
		if t > lim: burn += 1
	var a: float = clampf(dt * 3.0, 0.0, 0.4)
	var o: PackedFloat32Array = temp.duplicate()
	for i: int in range(1, N - 1): temp[i] = lerpf(o[i], (o[i - 1] + o[i + 1]) / 2.0, a)
	return burn


## 浸入液體：wet 每段是否在液面下。回傳這一格新淬硬的段數
func dip(dt: float, wet: PackedByteArray, medium: String, carbon: float) -> int:
	var crit: float = ForgeMath.critical_temp(carbon)
	var n: int = 0
	for i: int in N:
		if wet[i] == 0: continue
		if temp[i] > crit:
			hard[i] = clampf((temp[i] - crit + 12.0) / 20.0, 0.0, 1.0) * (1.0 if medium == "water" else 0.95)
			tmp[i] = -1.0
			n += 1
			temp[i] = crit - 1.0
		temp[i] = maxf(25.0, temp[i] - (1500.0 if medium == "water" else 800.0) * dt)
	return n


# ---- 研磨 ----
## side：−1 左刃、1 右刃、0 刀面；angle 角度；dir 移動方向 −1–1；move 手有沒有在動
func grind(dt: float, x: float, side: int, angle: float, dir: float, moving: float, fast: float = 1.0) -> void:
	var s: float = -x
	var sig: float = 0.13
	for i: int in N:
		var g: float = exp(-pow(s / sig, 2.0))
		s += ds[i]
		if g < 0.02: continue
		var r: float = g * dt * fast
		temp[i] += 42.0 * g * dt
		scr[i] = lerpf(scr[i], clampf(dir, -1.0, 1.0), minf(1.0, r * 2.5))
		if side == 0:
			pol[i] = minf(1.0, pol[i] + r * 0.9)
			th[i] = maxf(0.006, th[i] * (1.0 - 0.006 * r))
			for m: int in 2:
				for q: int in 3: dent[(m * N + i) * 3 + q] *= 1.0 - 0.5 * r
			continue
		var e: PackedFloat32Array = gl if side < 0 else gr
		var an: PackedFloat32Array = al if side < 0 else ar
		if id in ENDS:      # 斧頭、鎬的刃在末端
			var t: float = at(i) / length()
			if (t if id == "axe" else absf(t * 2.0 - 1.0)) < 0.72: continue
			th[i] = maxf(0.005, th[i] * (1.0 - 0.1 * r * (1.0 - gl[i])))
			gl[i] = minf(1.0, gl[i] + r * 0.75)
			gr[i] = gl[i]
			al[i] = lerpf(al[i], angle, minf(1.0, r * 2.0))
			ar[i] = al[i]
			continue
		var over: float = maxf(0.0, e[i] + r * 0.95 - 1.0)
		e[i] = minf(1.0, e[i] + r * 0.95)
		an[i] = lerpf(an[i], angle, minf(1.0, r * 2.2))
		var eat: float = (0.0025 * r + 0.016 * over) * (1.0 + 1.5 * (1.0 - moving))      # 停著不動會磨出缺口
		if zr[i] - zl[i] > 0.02:
			if side < 0: zl[i] += eat
			else: zr[i] -= eat


# ---- 評分 ----
func measure() -> Dictionary:
	var l: float = length()
	var lt: float = LENGTH[id]
	var wide: float = 0.0
	var thick: float = 0.0
	var rough: float = 0.0
	var ratio: float = 0.0
	var tr: float = 0.0
	var wsum: float = 0.0
	var s: float = 0.0
	var skew: float = 0.0
	for i: int in N:
		var p: Vector2 = plan(id, clampf(s / l, 0.0, 1.0))
		var half: float = (zr[i] - zl[i]) / 2.0
		wide += absf(half - p.x)
		wsum += p.x
		ratio += half
		thick += absf(log(th[i] / p.y))
		tr += log(th[i] / p.y)
		skew += absf(zl[i] + zr[i]) / 2.0
		if i > 1 and i < N - 2:
			rough += absf(half - (zr[i - 2] - zl[i - 2] + zr[i + 2] - zl[i + 2]) / 4.0) / maxf(p.x, 0.04)
			rough += absf(th[i] - (th[i - 2] + th[i + 2]) / 2.0) / p.y * 0.5
		s += ds[i]
	var sp: Array = spine()
	var e: Vector3 = sp[-1][0]
	var bend: float = 0.0      # 離開根尖連線的最大距離
	var warp: float = 0.0
	for a: Array in sp:
		var t: float = (a[0] as Vector3).x / maxf(e.x, 0.01)
		var dz: float = (a[0] as Vector3).z - e.z * t
		if absf(dz) > absf(bend): bend = dz
		warp = maxf(warp, absf((a[0] as Vector3).y - e.y * t))
	warp = maxf(warp, absf(e.y) * 0.5)
	var eh: float = (zr[N - 1] - zl[N - 1]) / 2.0
	var m: Dictionary = {"len": l / lt, "width": ratio / wsum, "wide_err": wide / wsum, "thick": exp(tr / N), "thick_err": thick / N,
		"rough": rough / (N - 4), "bend": bend / l, "warp": warp / l, "tip": eh / (ratio / N), "skew": skew / N / (wsum / N),
		"tip_side": (zr[N - 1] + zl[N - 1]) / maxf(ratio / N, 0.01)}
	var parts: Dictionary = {
		"len": _good(absf(log(m["len"])), 0.07, 0.5), "wide": _good(m["wide_err"], 0.13, 0.6), "thick": _good(m["thick_err"], 0.16, 0.95),
		"rough": _good(m["rough"], 0.05, 0.3), "warp": _good(m["warp"], 0.012, 0.09) * _good(absf(m["bend"]), 0.13, 0.3),
		"tip": 1.0 if id in ENDS else _good(m["tip"], 0.2, 1.0)}
	m["parts"] = parts
	m["shape"] = 100.0 * (0.18 * parts["len"] + 0.27 * parts["wide"] + 0.2 * parts["thick"] + 0.12 * parts["rough"] + 0.11 * parts["warp"] + 0.12 * parts["tip"])
	var cl: float = 0.0
	var cr: float = 0.0
	var fit: float = 0.0
	var fw: float = 0.0
	var cnt: float = 0.0
	s = 0.0
	for i: int in N:
		var t: float = s / l
		s += ds[i]
		if id in ENDS and (t if id == "axe" else absf(t * 2.0 - 1.0)) < 0.8: continue
		cnt += 1.0
		cl += gl[i]
		cr += gr[i]
		fit += gl[i] * _good(absf(al[i] - 20.0), 7.0, 32.0) + gr[i] * _good(absf(ar[i] - 20.0), 7.0, 32.0)
		fw += gl[i] + gr[i]
	cl /= maxf(cnt, 1.0)
	cr /= maxf(cnt, 1.0)
	m["edge_l"] = cl
	m["edge_r"] = cr
	m["single"] = not id in ENDS and maxf(cl, cr) > 0.55 and minf(cl, cr) < 0.2
	m["edge"] = maxf((cl + cr) / 2.0, maxf(cl, cr) * 0.94 if m["single"] else 0.0)
	m["angle"] = fit / maxf(fw, 0.01)
	m["pol"] = mean("pol")
	m["grind"] = 100.0 * clampf(m["edge"] * 1.06, 0.0, 1.0) * (0.55 + 0.45 * m["angle"]) * (0.88 + 0.12 * m["pol"])
	return m


static func _good(v: float, ok: float, bad: float) -> float:
	return 1.0 - smoothstep(ok, bad, v)


## 這一段屬於刃口嗎（斧頭、鎬只看末端）
func is_edge(i: int) -> bool:
	var t: float = i / float(N - 1)
	return not id in ENDS or (t if id == "axe" else absf(t * 2.0 - 1.0)) > 0.72


## 刃口最冷的一段：[溫度, 第幾段]
func coldest() -> Array:
	var o: Array = [9999.0, 0]
	for i: int in N:
		if is_edge(i) and temp[i] < float(o[0]): o = [temp[i], i]
	return o


## 依長相取名，最多兩個特徵
static func traits(m: Dictionary, w: String) -> String:
	var c: Array = []
	if absf(m["bend"]) > 0.035: c.append([absf(m["bend"]) * 18.0, "彎刃"])
	if m["single"]: c.append([1.1, "單刃"])
	if m["len"] > 1.12: c.append([m["len"] * 2.0 - 1.5, "長身"])
	if m["len"] < 0.86: c.append([2.6 - m["len"] * 2.2, "短身"])
	if m["width"] > 1.2: c.append([m["width"] - 0.4, "寬幅"])
	if m["width"] < 0.82: c.append([1.75 - m["width"], "細身"])
	if m["thick"] > 1.35: c.append([m["thick"] - 0.6, "厚重"])
	if m["thick"] < 0.75: c.append([1.6 - m["thick"], "輕薄"])
	if not w in ENDS and absf(m["tip_side"]) > 0.45 and m["tip"] < 0.5: c.append([1.05, "斜尖"])
	if m["tip"] > 0.72 and not w in ENDS: c.append([0.9, "方頭"])
	if m["pol"] < 0.12: c.append([0.45, "黑皮"])
	elif m["pol"] > 0.85: c.append([0.4, "鏡面"])
	c.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: String = ""
	for a: Array in c.slice(0, 2): out += a[1]
	return out


# ---- 存檔 ----
const SAVE: Array = [["ds", 0.0, 0.2], ["zl", -0.5, 0.5], ["zr", -0.5, 0.5], ["th", 0.0, 0.2], ["cv", -0.5, 0.5], ["wp", -0.5, 0.5],
	["gl", 0.0, 1.0], ["gr", 0.0, 1.0], ["al", 0.0, 60.0], ["ar", 0.0, 60.0], ["pol", 0.0, 1.0], ["scr", -1.0, 1.0], ["tmp", 0.0, 700.0]]


func pack() -> String:
	var b: PackedByteArray = PackedByteArray()
	b.resize(SAVE.size() * N * 2 + 2 * N * 3 + 1)
	var o: int = 0
	for s: Array in SAVE:
		for v: float in get(s[0]):
			b.encode_u16(o, roundi(clampf(inverse_lerp(s[1], s[2], v), 0.0, 1.0) * 65535.0))
			o += 2
	for v: float in dent:
		b.encode_u8(o, roundi(clampf((v + 0.25) / 0.5, 0.0, 1.0) * 255.0))
		o += 1
	b.encode_u8(o, crack_at + 1)
	return Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_DEFLATE))


static func unpack(w: String, text: String) -> Billet:
	var size: int = SAVE.size() * N * 2 + 2 * N * 3 + 1
	var b: PackedByteArray = Marshalls.base64_to_raw(text).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	if b.size() != size:
		return null
	var r: Billet = stock(w)
	var o: int = 0
	for s: Array in SAVE:
		var a: PackedFloat32Array = r.get(s[0])
		for i: int in N:
			a[i] = lerpf(s[1], s[2], b.decode_u16(o) / 65535.0)
			o += 2
	for i: int in 2 * N * 3:
		r.dent[i] = b.decode_u8(o) / 255.0 * 0.5 - 0.25
		o += 1
	r.crack_at = b.decode_u8(o) - 1
	return r


# ---- 模型 ----
## live：鍛造中（溫度與磨亮由狀態貼圖決定）；否則顏色直接寫進頂點，給手上、陳列架的武器用
func mesh(live: bool) -> ArrayMesh:
	var v: PackedVector3Array = PackedVector3Array()
	var nr: PackedVector3Array = PackedVector3Array()
	var col: PackedColorArray = PackedColorArray()
	var uv: PackedVector2Array = PackedVector2Array()
	var u2: PackedVector2Array = PackedVector2Array()
	var ix: PackedInt32Array = PackedInt32Array()
	var sp: Array = spine()
	var tang: float = TANG[id]
	var rows: Array = []
	var info: Array = []      # [t, 左刃, 右刃, 段]
	if tang > 0.0:
		for a: Array in [[-tang, 0.024, 0.015], [-0.03, 0.036, 0.018]]:
			rows.append(_row(Vector3(a[0], 0, 0), 0.0, -a[1], a[1], a[2], 0.0, 0.0, 20.0, 20.0, -1))
			info.append([0.0, 0.0, 0.0, 0])
	for i: int in N:
		var k: float = 0.55 if i == crack_at else 1.0
		rows.append(_row(sp[i][0], sp[i][1], zl[i] * k, zr[i], th[i], gl[i], gr[i], al[i], ar[i], i))
		info.append([i / float(N - 1), gl[i], gr[i], i])
	var n: int = rows.size()
	var cols: int = 7
	for f: int in 2:
		for c: int in cols - 1:
			var base: int = v.size()
			for r: int in n:
				var a: Vector3 = rows[r][f * cols + c]
				var b: Vector3 = rows[r][f * cols + c + 1]
				var p0: Array = rows[maxi(0, r - 1)]
				var p1: Array = rows[mini(n - 1, r + 1)]
				var along: Vector3 = p1[f * cols + c] + p1[f * cols + c + 1] - p0[f * cols + c] - p0[f * cols + c + 1]
				var nn: Vector3 = (b - a).cross(along).normalized() * (1.0 if f == 0 else -1.0)
				if nn == Vector3.ZERO: nn = Vector3.UP if f == 0 else Vector3.DOWN
				var bevel: float = info[r][1] if c == 0 else (info[r][2] if c == cols - 2 else 0.0)
				var i: int = info[r][3]
				var ang: float = scr[i] * 0.9
				for p: Vector3 in [a, b]:
					v.append(p)
					nr.append(nn)
					var q: Vector2 = Vector2(p.x, p.z).rotated(ang)      # 磨痕方向不同，紋理就跟著轉
					if live:
						uv.append(q)
						u2.append(Vector2(info[r][0], bevel))
						col.append(Color.WHITE)
					else:
						var shiny: float = maxf(bevel, pol[i])
						uv.append(Vector2(q.x, p.y))
						u2.append(Vector2(q.y, 2.0 if shiny > 0.45 else 1.0))
						var tint: Color = Color("#c9d2e0").lerp(SteelColor.temper(tmp[i]).lightened(0.25), 0.3 * (1.0 - bevel) if tmp[i] > 150.0 else 0.0)
						col.append(Color("#6d6a70").lerp(tint, smoothstep(0.1, 0.6, shiny)))
			for r: int in n - 1:
				var o: int = base + r * 2
				if f == 0: ix.append_array([o, o + 2, o + 1, o + 1, o + 2, o + 3])
				else: ix.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	for e: int in 2:      # 側邊與兩端封起來
		for side: int in [0, cols - 1]:
			var base: int = v.size()
			if e == 1: break
			for r: int in n:
				for f: int in 2:
					var p: Vector3 = rows[r][f * cols + side]
					v.append(p)
					nr.append(Vector3(0, 0, -1 if side == 0 else 1))
					uv.append(Vector2(p.x, p.y) if not live else Vector2(p.x, p.z))
					u2.append(Vector2(info[r][0], info[r][1 if side == 0 else 2]) if live else Vector2(p.z, 2.0 if info[r][1 if side == 0 else 2] > 0.45 else 1.0))
					col.append(Color.WHITE if live else Color("#dfe6f0") if info[r][1 if side == 0 else 2] > 0.45 else Color("#6d6a70"))
			for r: int in n - 1:
				var o: int = base + r * 2
				if side == 0: ix.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
				else: ix.append_array([o, o + 2, o + 1, o + 1, o + 2, o + 3])
		var r: Array = rows[0 if e == 0 else n - 1]
		var base: int = v.size()
		for f: int in 2:
			for c: int in cols:
				v.append(r[f * cols + c])
				nr.append(Vector3.LEFT if e == 0 else Vector3.RIGHT)
				uv.append(Vector2((r[f * cols + c] as Vector3).y, (r[f * cols + c] as Vector3).z))
				u2.append(Vector2(float(e), 0.0) if live else Vector2(0.0, 1.0))
				col.append(Color.WHITE if live else Color("#8a8890"))
		for c: int in cols - 1:
			ix.append_array([base + c, base + c + 1, base + cols + c, base + c + 1, base + cols + c + 1, base + cols + c])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = u2
	arr[Mesh.ARRAY_INDEX] = ix
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## 一圈的截面：正面 7 點、背面 7 點
func _row(p: Vector3, ang: float, l: float, r: float, h: float, el: float, er: float, a1: float, a2: float, i: int) -> Array:
	var half: float = maxf((r - l) / 2.0, 0.001)
	var out_end: bool = id in ENDS and i >= 0
	var bl: float = 0.16 if out_end else clampf(lerpf(0.14, h / tan(deg_to_rad(maxf(a1, 6.0))) / half, el), 0.08, 0.92)
	var br: float = 0.16 if out_end else clampf(lerpf(0.14, h / tan(deg_to_rad(maxf(a2, 6.0))) / half, er), 0.08, 0.92)
	if bl + br > 1.9:
		var q: float = 1.9 / (bl + br)
		bl *= q
		br *= q
	var x0: float = l + half * bl
	var x1: float = r - half * br
	var zs: Array = [l, x0, lerpf(x0, x1, 0.25), (x0 + x1) / 2.0, lerpf(x0, x1, 0.75), x1, r]
	var out: Array = []
	var dir: Vector3 = Vector3(-sin(ang), 0, cos(ang))
	for f: int in 2:
		var s: float = 1.0 if f == 0 else -1.0
		for c: int in 7:
			var y: float = h
			if c == 0: y = h * lerpf(0.66, 0.05, el) if not out_end else h * 0.7
			elif c == 6: y = h * lerpf(0.66, 0.05, er) if not out_end else h * 0.7
			elif c in [2, 3, 4] and i >= 0: y = h * (1.0 + dent[(f * N + i) * 3 + c - 2])
			if out_end and el > 0.0:      # 末端收成刃
				var t: float = i / float(N - 1)
				var q: float = t if id == "axe" else absf(t * 2.0 - 1.0)
				y *= lerpf(1.0, lerpf(1.0, 0.08, smoothstep(0.78, 1.0, q)), el)
			out.append(p + dir * zs[c] + Vector3(0, y * s, 0))
	return out
