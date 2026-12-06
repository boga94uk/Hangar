extends Node

var _shot: AudioStreamPlayer
var _hit: AudioStreamPlayer
var _score: AudioStreamPlayer
var _engine: AudioStreamPlayer

func _ready() -> void:
	_shot = _make_player(_shot_stream(), -6.0)
	_hit = _make_player(_hit_stream(), -3.0)
	_score = _make_player(_score_stream(), -8.0)
	var engine := _engine_stream()
	_engine = _make_player(engine, -18.0)

func shot() -> void:
	_shot.play()

func hit() -> void:
	_hit.play()

func score() -> void:
	_score.play()

func engine(on: bool) -> void:
	if on and not _engine.playing:
		_engine.play()
	elif not on and _engine.playing:
		_engine.stop()

func engine_power(amount: float) -> void:
	_engine.pitch_scale = lerpf(0.72, 1.45, clampf(amount, 0.0, 1.0))

func _make_player(stream: AudioStreamWAV, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume
	add_child(player)
	return player

func _shot_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.09)
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1904
	for i in n:
		var t := float(i) / float(rate)
		var env := exp(-28.0 * t)
		var tone := sin(TAU * 210.0 * t) * 0.35
		var noise := rng.randf_range(-1.0, 1.0) * 0.65
		data[i] = (tone + noise) * env
	return _wav(data, rate, false)

func _hit_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.32)
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in n:
		var t := float(i) / float(rate)
		var env := exp(-7.5 * t)
		var body := sin(TAU * 68.0 * t) * 0.7 + sin(TAU * 41.0 * t) * 0.25
		var noise := rng.randf_range(-1.0, 1.0) * 0.2 * exp(-18.0 * t)
		data[i] = (body + noise) * env
	return _wav(data, rate, false)

func _score_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.42)
	var data := PackedFloat32Array()
	data.resize(n)
	for i in n:
		var t := float(i) / float(rate)
		var freq := 523.0 if t < 0.18 else 784.0
		var local := t if t < 0.18 else t - 0.18
		var env := exp(-8.0 * local)
		data[i] = sin(TAU * freq * t) * env * 0.45
	return _wav(data, rate, false)

func _engine_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := rate
	var data := PackedFloat32Array()
	data.resize(n)
	for i in n:
		var t := float(i) / float(rate)
		var trem := 0.75 + 0.25 * sin(TAU * 4.0 * t)
		var sample := sin(TAU * 55.0 * t) * 0.55 + sin(TAU * 82.0 * t) * 0.2
		data[i] = sample * trem * 0.35
	return _wav(data, rate, true)

func _wav(samples: PackedFloat32Array, rate: int, looped: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var s := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes[i * 2] = s & 255
		bytes[i * 2 + 1] = (s >> 8) & 255
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = bytes
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
