class_name NovelAudio
extends Node
## Local audio only: bounded interrupted BGM fades, independent voice and cues.

const MUSIC_LEVEL := -19.0
const CUE_LEVEL := -15.0
const VOICE_LEVEL := -8.0
const FLOOR_DB := -80.0
const MUSIC_DECKS := 3
const CUE_VOICES := 4

var music_fade_seconds := 0.55
var _themes: Dictionary = {}
var _tones: Dictionary = {}
var _voices: Dictionary = {}
var _decks: Array[Dictionary] = []
var _cues: Array[AudioStreamPlayer] = []
var _cue_slot := 0
var _voice: AudioStreamPlayer
var _voice_budget := 0.0
var _music_id := "none"
var _front := -1
var _fade: Tween
var _paused := false
var _voice_suspended := false

func _ready() -> void:
	for _i in MUSIC_DECKS:
		_decks.append({"player":_new_channel(FLOOR_DB),"id":"","gain":0.0})
	for _i in CUE_VOICES:
		_cues.append(_new_channel(CUE_LEVEL))
	_voice = _new_channel(VOICE_LEVEL)

func _new_channel(db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.volume_db = db
	add_child(player)
	return player

func configure(themes: Dictionary, cues: Dictionary, voices: Dictionary = {}) -> void:
	_themes = themes.duplicate()
	_tones = cues.duplicate()
	_voices = voices.duplicate()

func has_music(id: String) -> bool:
	return id == "none" or _themes.get(id) is AudioStream

## No-op if the active track is requested again. Unknown IDs never stop music.
func music(id: String, seconds: float = -1.0) -> bool:
	if not has_music(id):
		return false
	if id == _music_id and (id == "none" or _decks[_front].player.stream == _themes[id]):
		return true
	_kill_fade()
	var target := -1
	if id != "none":
		var stream: AudioStream = _themes[id]
		for i in _decks.size():
			var deck := _decks[i]
			if deck.id == id and deck.player.stream == stream and _active(deck.player):
				target = i
				break
		if target == -1:
			target = _choose_deck()
			_release_deck(target)
			var next := _decks[target]
			var next_player: AudioStreamPlayer = next.player
			next.id = id
			next_player.stream = stream
			next_player.play()
			next_player.stream_paused = _paused
	_front = target
	_music_id = id
	var from := PackedFloat32Array()
	for deck: Dictionary in _decks:
		from.append(deck.gain)
	var duration := music_fade_seconds if seconds < 0.0 else seconds
	if duration <= 0.0:
		_mix(1.0,from,target)
		_finish_mix(target)
		return true
	_fade = create_tween()
	_fade.tween_method(_mix.bind(from,target),0.0,1.0,duration)
	_fade.tween_callback(_finish_mix.bind(target))
	if _paused:
		_fade.pause()
	return true

func _choose_deck() -> int:
	var cheapest := 0
	for i in _decks.size():
		if not _active(_decks[i].player):
			return i
		if _decks[i].gain < _decks[cheapest].gain:
			cheapest = i
	return cheapest

func _active(player: AudioStreamPlayer) -> bool:
	# In Godot a paused stream may not report playing, but keeps its deck.
	return player.playing or (player.stream != null and player.stream_paused)

func _mix(progress: float, from: PackedFloat32Array, target: int) -> void:
	for i in _decks.size():
		# Interpolate power, so two tracks don't dip in level at midpoint.
		var gain := sqrt(lerpf(from[i] * from[i],1.0 if i == target else 0.0,progress))
		var deck := _decks[i]
		deck.gain = gain
		deck.player.volume_db = MUSIC_LEVEL + linear_to_db(gain) if gain > 0.0001 else FLOOR_DB

func _finish_mix(target: int) -> void:
	for i in _decks.size():
		if i != target:
			_release_deck(i)
	_fade = null

func _kill_fade() -> void:
	if _fade and _fade.is_valid():
		_fade.kill()
	_fade = null

func _release_deck(i: int) -> void:
	var deck := _decks[i]
	var player: AudioStreamPlayer = deck.player
	player.stop()
	player.stream = null
	player.volume_db = FLOOR_DB
	deck.id = ""
	deck.gain = 0.0

func reset() -> void:
	_kill_fade()
	_front = -1
	_music_id = "none"
	for i in _decks.size():
		_release_deck(i)
	stop_transients()

func cue(id: String) -> bool:
	var stream: Variant = _tones.get(id)
	if not stream is AudioStream:
		return false
	var next := _cue_slot
	for n in _cues.size():
		var i := (_cue_slot + n) % _cues.size()
		if not _active(_cues[i]):
			next = i
			break
	var player := _cues[next]
	_cue_slot = (next + 1) % _cues.size()
	player.stop()
	player.stream = stream
	player.play()
	player.stream_paused = _paused
	return true

func voice(id: String) -> bool:
	stop_voice()
	var stream: Variant = _voices.get(id)
	if not stream is AudioStream:
		return false
	var duration: float = stream.get_length()
	if duration <= 0.0 or not is_finite(duration):
		return false
	_voice_budget = duration + 0.18
	_voice.stream = stream
	_voice.play()
	_update_voice_pause()
	return true

func voice_active() -> bool:
	return _voice_budget > 0.0 and _active(_voice)

func stop_voice() -> void:
	_voice.stop()
	_voice.stream = null
	_voice_budget = 0.0

func stop_transients() -> void:
	stop_voice()
	for player: AudioStreamPlayer in _cues:
		player.stop()
		player.stream = null

func set_paused(paused: bool) -> void:
	if _paused == paused:
		return
	_paused = paused
	for deck: Dictionary in _decks:
		deck.player.stream_paused = paused
	for player: AudioStreamPlayer in _cues:
		player.stream_paused = paused
	_update_voice_pause()
	if _fade and _fade.is_valid():
		if paused:
			_fade.pause()
		else:
			_fade.play()

func suspend_voice(suspended: bool) -> void:
	if _voice_suspended != suspended:
		_voice_suspended = suspended
		_update_voice_pause()

func _update_voice_pause() -> void:
	_voice.stream_paused = _paused or _voice_suspended

func _process(delta: float) -> void:
	if _voice_budget > 0.0 and not (_paused or _voice_suspended):
		_voice_budget -= delta
		if _voice_budget <= 0.0 or not _voice.playing:
			stop_voice()

static func make_wave(notes: Array, step: float, looping: bool) -> AudioStreamWAV:
	const RATE := 22050
	var count := int(step * RATE)
	var pcm := PackedByteArray()
	pcm.resize(count * notes.size() * 2)
	for n in notes.size():
		var hz := 440.0 * pow(2.0, (notes[n] - 69) / 12.0)
		for i in count:
			var t := float(i) / RATE
			var env := minf(t * 100.0, 1.0) * pow(1.0 - float(i) / count, 1.8)
			var value := (sin(TAU * hz * t) + sin(TAU * hz * 2.0 * t) * 0.16) * env
			pcm.encode_s16((n * count + i) * 2, int(value * 14000.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = pcm
	if looping:
		wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wave.loop_end = count * notes.size()
	return wave
