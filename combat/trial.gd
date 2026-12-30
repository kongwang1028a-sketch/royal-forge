class_name Trial
extends Node
## 劍之試煉：一波一波的敵人，每波之後選一個祝福。倒下就醒來，不會損失任何東西。

signal cleared(wave: int)

const POOLS: Array = [["slime", "slime", "wolf"], ["wolf", "rock", "mosskin"], ["thornwolf", "mosskin", "wolf"], ["horner", "frostling", "thornwolf"], ["soldier", "emberling", "horner"]]
const BOSSES: Array = ["golem", "treant", "beast", "blackknight", "king"]
var stage: Stage
var wave: int = 0
var left: int = 0
var boons: Dictionary = {}
var wait: float = 1.2
var fighting: bool = false
var choosing: bool = false
var over: bool = false
var picks: Array = []


## 前面幾波從弱到強；已經打倒過的頭目才會在第 5、10、15… 波出現
func roster(n: int) -> Array:
	if n % 5 == 0:
		var known: Array = BOSSES.filter(func(b: String) -> bool: return Game.has("beat_" + b) or Game.has("ending"))
		var k: int = n / 5 - 1
		if k < known.size():
			return [known[k]]
		if not known.is_empty() and k % 2 == 1:
			return [known[k % known.size()]]
	var pool: Array = POOLS[mini((n - 1) / 3, POOLS.size() - 1)]
	var out: Array = []
	for i: int in mini(2 + n / 3, 5):
		out.append(pool[randi() % pool.size()])
	return out


static func strength(n: int) -> Array:
	return [1.0 + 0.09 * (n - 1), 1.0 + 0.045 * (n - 1)]


func step(dt: float) -> void:
	if over or stage.player.dead or choosing:
		return
	if fighting:
		if left <= 0:
			fighting = false
			wait = 1.3
			if wave > int(Game.st["trial_best"]):
				Game.st["trial_best"] = wave
			Audio.play("finish", -6.0)
			choosing = true
			picks = pick_boons()
			_offer()
		return
	wait -= dt
	if wait <= 0.0:
		spawn(wave + 1)


func _offer() -> void:
	await get_tree().create_timer(1.0).timeout
	if not over and is_inside_tree():
		cleared.emit(wave)


func spawn(n: int) -> void:
	wave = n
	fighting = true
	var list: Array = roster(n)
	left = list.size()
	stage.boss = null
	for i: int in list.size():
		var bossy: bool = Game.enemies[list[i]].has("boss")
		# 試煉裡的頭目血量較少，節奏才不會拖太久
		var hard: Array = strength(n)
		if bossy:
			hard = [0.6 * float(hard[0]), 0.75 * float(hard[1])]
		var title: Array = Plus.TITLES[randi() % 4] if n % 5 == 0 and not bossy and i == 0 else []
		var e: Enemy = Enemy.create(list[i], false, title, hard)
		var a: float = TAU * i / list.size() + randf() * 0.6
		var at: Vector3 = Vector3(cos(a) * 6.5, 0, sin(a) * 5.0 - 2.0) if not bossy else Vector3(0, 0, -6)
		if at.distance_to(stage.player.position) < 4.0:
			at = -at
		e.index = i
		e.stage = stage
		e.position = stage.resolve(at, e.radius)
		e.home = e.position
		stage.add_child(e)
		stage.enemies.append(e)
		stage.puff(e.position, 1.0, 8)
		if bossy:
			stage.boss = e
		e.alert = true
		e.wake()
	Audio.music("boss" if stage.boss else "wild")
	if stage.boss == null:
		Game.feat.emit("第 %d 波" % n, "boss")


func down(e: Enemy) -> void:
	left -= 1
	if e.boss:
		stage.shake = 0.6
		stage.reveal = 0.0
		stage.punch = 1.6
		for s: Dictionary in stage.shots:
			(s["n"] as Node3D).queue_free()
		stage.shots.clear()


func pick_boons() -> Array:
	var k: Array = Plus.data["boons"].keys()
	k.shuffle()
	return k.slice(0, 3)


func bless(k: String) -> void:
	boons[k] = int(boons.get(k, 0)) + 1
	var p: Player = stage.player
	if k == "potion":
		Game.st["potions"] = int(Game.st["potions"]) + 2
	if k == "hp":
		p.max_hp += 25.0
		p.hp += 25.0
	p.hp = minf(p.max_hp, p.hp + p.max_hp * 0.15)
	choosing = false
	wait = 0.8


## 離開時的獎勵：每波 12 G，突破紀錄的部分每波再加 30 G
func reward(best_before: int) -> int:
	var done: int = wave if not fighting else wave - 1
	return done * 12 + maxi(0, done - best_before) * 30
