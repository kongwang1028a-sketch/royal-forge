class_name ForgeReport
extends RefCounted
## 用一句話告訴玩家，這把武器損失最多品質的原因，以及下次怎麼改。


static func diagnose(s: ForgeSession) -> Dictionary:
	var r: Dictionary = s.result
	var losses: Array = [
		{"loss": 1.0 - s.integrity / 100.0, "msg": _integrity(s)},
		{"loss": 0.65 * (1.0 - float(r["fit"])), "msg": _fit(s)},
		{"loss": 0.45 * (1.0 - s.shape_score() / 100.0), "msg": (s as CraftSession).shape_note() if s is CraftSession else ["shape", "形狀不夠俐落", "跟著收縮的圓環敲，圓環貼合的瞬間落鎚。"]},
		{"loss": 0.25 * (1.0 - s.grind_score() / 100.0), "msg": (s as CraftSession).grind_note() if s is CraftSession else ["grind", "刃口角度不穩", "研磨時小幅修正，不要一直按住同一邊。"]},
		{"loss": 0.30 * (1.0 - s.purity), "msg": ["purity", "鋼裡的雜質太多", "冶煉風量抓在 0.55 附近；敲打時保持亮橘色，也能擠出雜質。"]},
	]
	losses.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["loss"] > b["loss"])
	if float(losses[0]["loss"]) < 0.05:
		return {"id": "fine", "title": "幾乎挑不出毛病", "tip": "祖父看到，大概會假裝咳嗽，然後點點頭。"}
	var m: Array = losses[0]["msg"]
	return {"id": m[0], "title": m[1], "tip": m[2]}


static func _integrity(s: ForgeSession) -> Array:
	if s.crack_loss >= s.burn_loss and s.crack_loss >= s.cold_loss:
		if s.medium == "water":
			return ["crack", "淬火時裂了", "水冷得太急。改用油，或多做幾次正火，裂開的機率會低很多。"]
		return ["crack", "淬火時裂了", "多做幾次正火，並避免把刀身燒得太熱才下油。"]
	if s.burn_loss >= s.cold_loss:
		return ["burn", "鋼材燒過頭了", "冒出白色火花，就是鋼正在燃燒。在淡黃色之前就要夾出來。"]
	return ["cold", "太冷還在敲", "鋼變成暗紅色就敲不動了，硬敲會產生裂痕。早點送回爐裡。"]


static func _fit(s: ForgeSession) -> Array:
	var r: Dictionary = s.result
	var hrc: float = r["hrc"]
	var hardened: float = ForgeMath.hardened_ratio(s.carbon, s.medium, s.quench_t)
	if hardened < 0.8:
		return ["cold_quench", "淬火溫度不足，鋼沒有變硬",
				"這塊鋼要超過約 %d°C 才會轉變。磁鐵吸不住後，再加熱一點才下水。" % roundi(ForgeMath.critical_temp(s.carbon) + 20.0)]
	if s.temper_peak < 150.0:
		return ["no_temper", "忘了回火，這把%s一碰就斷" % s.recipe["name"],
				"剛淬火的鋼又硬又脆。回火會犧牲一點硬度，換回韌性。"]
	if hrc > float(s.recipe["hrc_max"]):
		return ["under_temper", "回火不足，硬但是脆", "回火再久一點，等表面變成%s色。" % s.recipe["temper_hint"]]
	if hrc < float(s.recipe["hrc_min"]):
		var full: float = 15.0 + hardened * (minf(66.0, 16.0 + 60.0 * sqrt(s.carbon)) - 15.0)
		if full - 6.0 < float(s.recipe["hrc_min"]):
			return ["low_carbon", "含碳量太低，再怎麼淬火都不夠硬", "冶煉時多加木炭，或把風量調小。"]
		return ["over_temper", "回火過頭，變軟了", "表面一到%s色，就要立刻取出。" % s.recipe["temper_hint"]]
	if s.quench_t - ForgeMath.critical_temp(s.carbon) > 90.0:
		return ["overheat", "淬火前燒太熱，晶粒變粗", "磁鐵剛吸不住時，再升溫 20–70°C 就夠了。"]
	if s.carbon > 0.95:
		return ["high_carbon", "含碳量太高，鋼變脆了", "冶煉時少放一點木炭，或把風量調大。"]
	return ["brittle", "韌性略低", "回火再深一點，並減少鋼裡的雜質。"]
