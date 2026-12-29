extends Node
## 音效播放。全部音檔由程式合成，來源見 CREDITS.md。

const LOOPS: Array[String] = ["fire_loop", "bellows_loop", "grind_loop"]
var _streams: Dictionary = {}
var _loops: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []


func _ready() -> void:
	for n: String in ["hit_perfect", "hit_good", "hit_miss", "hit_cold", "tick", "click", "magnet", "quench", "crack", "finish", "fail"]:
		_streams[n] = load("res://assets/audio/%s.wav" % n)
	for n: String in LOOPS:
		var w: AudioStreamWAV = (load("res://assets/audio/%s.wav" % n) as AudioStreamWAV).duplicate()
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = int(w.get_length() * w.mix_rate)
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.stream = w
		p.volume_db = -60.0
		add_child(p)
		_loops[n] = p
	for i: int in 8:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	for p: AudioStreamPlayer in _pool:
		if not p.playing:
			p.stream = _streams[sound]
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


## 每幀呼叫，level 0 到 1，音量平滑變化
func loop_level(sound: String, level: float, dt: float) -> void:
	var p: AudioStreamPlayer = _loops[sound]
	if level > 0.01 and not p.playing:
		p.play()
	p.volume_db = linear_to_db(lerpf(db_to_linear(p.volume_db), maxf(level, 0.0001), 1.0 - exp(-8.0 * dt)))
	if level <= 0.01 and p.playing and p.volume_db < -50.0:
		p.stop()
