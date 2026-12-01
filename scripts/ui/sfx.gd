# EchoSfx — synthesized sound effects for ECHO//RIVAL (Swarm C).
#
# Zero audio files: every sound is generated at runtime as an AudioStreamWAV
# (16-bit PCM, 22050 Hz) from sine/noise envelopes. No music, no voice
# (GDD §12, SCOPE-LOCK: SFX is the first cut if the schedule slips — the game
# is fully playable silent; every call here is safe to skip when muted or
# when audio is unavailable headless).
# Usage: add one EchoSfx node (or call the static helpers) and call play("slash").
# Mute is persisted in user://settings.save and applied to the Master bus.
class_name EchoSfx
extends Node

const MIX_RATE := 22050
const SETTINGS_PATH := "user://settings.save"

const SOUNDS := ["slash", "hit", "dodge", "trap", "parry", "round_start", "victory"]

var muted: bool = false
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}

static var _shared: EchoSfx = null


static func shared(parent: Node) -> EchoSfx:
	if _shared == null or not is_instance_valid(_shared):
		_shared = EchoSfx.new()
		_shared.name = "EchoSfx"
		parent.add_child(_shared)
	return _shared


func _ready() -> void:
	_load_mute()
	for i in range(4):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	for s in SOUNDS:
		_streams[s] = _build(s)


func play(sound_name: String) -> void:
	if muted or not _streams.has(sound_name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[sound_name]
			p.play()
			return
	_players[0].stream = _streams[sound_name]
	_players[0].play()


func set_muted(value: bool) -> void:
	muted = value
	AudioServer.set_bus_mute(0, muted)
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", muted)
	cfg.save(SETTINGS_PATH)


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func _load_mute() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		muted = bool(cfg.get_value("audio", "muted", false))
	AudioServer.set_bus_mute(0, muted)


# --- synthesis -------------------------------------------------------------
# Each builder returns an AudioStreamWAV. `tone` mixes sine partials with an
# exponential decay envelope; `noise` is white noise with a decay envelope.

func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _tone(freqs: Array, duration: float, volume: float, sweep_to: float = -1.0) -> AudioStreamWAV:
	var n := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(n)
	for i in range(n):
		var t := float(i) / MIX_RATE
		var f: float = float(freqs[0])
		if sweep_to > 0.0:
			f = lerpf(float(freqs[0]), sweep_to, t / duration)
		var env := exp(-5.0 * t / duration)
		var s := 0.0
		for k in range(freqs.size()):
			s += sin(TAU * float(freqs[k]) * (f / float(freqs[0])) * t) / float(freqs.size())
		samples[i] = s * env * volume
	return _make_wav(samples)


func _noise(duration: float, volume: float, lowpass: float = 1.0) -> AudioStreamWAV:
	var n := int(MIX_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var last := 0.0
	for i in range(n):
		var t := float(i) / MIX_RATE
		var env := exp(-6.0 * t / duration)
		var w := rng.randf_range(-1.0, 1.0)
		last = lerpf(last, w, clampf(lowpass, 0.05, 1.0))
		samples[i] = last * env * volume
	return _make_wav(samples)


func _melody(notes: Array, note_len: float, volume: float) -> AudioStreamWAV:
	var per := int(MIX_RATE * note_len)
	var samples := PackedFloat32Array()
	samples.resize(per * notes.size())
	for ni in range(notes.size()):
		for i in range(per):
			var t := float(i) / MIX_RATE
			var env := exp(-4.0 * t / note_len)
			samples[ni * per + i] = sin(TAU * float(notes[ni]) * t) * env * volume
	return _make_wav(samples)


func _build(sound_name: String) -> AudioStreamWAV:
	match sound_name:
		"slash":
			return _noise(0.14, 0.7, 0.35)
		"hit":
			return _tone([180.0, 90.0], 0.12, 0.8, 60.0)
		"dodge":
			return _noise(0.22, 0.5, 0.15)
		"trap":
			return _tone([110.0, 55.0], 0.35, 0.9, 40.0)
		"parry":
			return _tone([1244.0, 1865.0], 0.30, 0.6)
		"round_start":
			return _melody([440.0, 554.0, 659.0], 0.11, 0.6)
		"victory":
			return _melody([523.0, 659.0, 784.0, 1047.0], 0.16, 0.6)
	return _tone([440.0], 0.1, 0.5)
