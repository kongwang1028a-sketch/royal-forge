extends Node
## 音效播放。全部音檔由程式合成，來源見 CREDITS.md。

const LOOPS: Array[String] = ["fire_loop", "bellows_loop", "grind_loop"]
var _streams: Dictionary = {}
var _loops: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []


func _ready() -> void:
	for n: String in ["hit_perfect", "hit_good", "hit_miss", "hit_cold", "tick", "click", "magnet", "quench", "crack", "finish", "fail",
			"swing", "hit_flesh", "hit_heavy", "hurt", "roll", "step", "warn", "slam", "roar", "stagger", "kill", "shot", "skill", "block", "heal", "coin", "page", "mine", "door"]:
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


var _music: AudioStreamPlayer
var _track: String = ""


func music(track: String) -> void:
	if track == _track:
		return
	_track = track
	if _music:
		var old: AudioStreamPlayer = _music
		var tw: Tween = create_tween()
		tw.tween_property(old, "volume_db", -50.0, 1.2)
		tw.tween_callback(old.queue_free)
		_music = null
	if track == "":
		return
	_music = AudioStreamPlayer.new()
	var st: AudioStreamOggVorbis = load("res://assets/audio/music_%s.ogg" % track)
	st.loop = true
	_music.stream = st
	_music.volume_db = -50.0
	add_child(_music)
	_music.play()
	create_tween().tween_property(_music, "volume_db", linear_to_db(maxf(0.0001, float(Settings.values["music"]) * 0.55)), 1.5)


## 瀏覽器會在第一次播放時把整首音樂解開，畫面會停住。載入時先做完
func prepare() -> void:
	if not OS.has_feature("web"):
		return
	var all: Array = _streams.values()
	for f: String in ["town", "field", "wild", "boss", "king"]:
		var path: String = "res://assets/audio/music_%s.ogg" % f
		if ResourceLoader.exists(path):
			var st: AudioStreamOggVorbis = load(path)
			st.loop = true
			_kept.append(st)
			all.append(st)
	var t: int = Time.get_ticks_msec()
	for st: AudioStream in all:
		if not AudioServer.is_stream_registered_as_sample(st):
			AudioServer.register_stream_as_sample(st)
			if Time.get_ticks_msec() - t > 30:      # 一次做一小批，載入動畫才不會停住
				await get_tree().process_frame
				t = Time.get_ticks_msec()

var _kept: Array = []


func music_volume() -> void:
	if _music:
		_music.volume_db = linear_to_db(maxf(0.0001, float(Settings.values["music"]) * 0.55))


## 每幀呼叫，level 0 到 1，音量平滑變化
func loop_level(sound: String, level: float, dt: float) -> void:
	var p: AudioStreamPlayer = _loops[sound]
	if level > 0.01 and not p.playing:
		p.play()
	p.volume_db = linear_to_db(lerpf(db_to_linear(p.volume_db), maxf(level, 0.0001), 1.0 - exp(-8.0 * dt)))
	if level <= 0.01 and p.playing and p.volume_db < -50.0:
		p.stop()
