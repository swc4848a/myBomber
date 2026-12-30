extends Node
class_name SFXManager

## Procedural Arcade Sound Synthesizer using Godot 4 AudioStreamGenerator
## Zero external .wav dependencies required.

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _sample_rate: float = 22050.0
var _active_tones: Array = []
var enabled: bool = true

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = _sample_rate
	stream.buffer_length = 0.08
	_player.stream = stream
	_player.volume_db = -8.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(_delta: float) -> void:
	if _playback == null:
		return
	var frames_available := _playback.get_frames_available()
	if frames_available <= 0:
		return
	for _i in range(frames_available):
		var sample := 0.0
		for j in range(_active_tones.size() - 1, -1, -1):
			var t: Dictionary = _active_tones[j]
			t["elapsed"] += 1.0 / _sample_rate
			if t["elapsed"] >= t["dur"]:
				_active_tones.remove_at(j)
				continue
			var ratio: float = t["elapsed"] / t["dur"]
			var freq: float = lerpf(t["f0"], t["f1"], ratio)
			t["phase"] += TAU * freq / _sample_rate
			var env: float = (1.0 - ratio) * t["vol"]
			var wave := 0.0
			match t["wave"]:
				"square":
					wave = 1.0 if sin(t["phase"]) >= 0.0 else -1.0
				"saw":
					wave = 2.0 * (fmod(t["phase"] / TAU, 1.0)) - 1.0
				"noise":
					wave = randf_range(-1.0, 1.0)
				_:
					wave = sin(t["phase"])
			sample += wave * env
		sample = clampf(sample, -0.95, 0.95)
		_playback.push_frame(Vector2(sample, sample))

func _tone(f0: float, f1: float, dur: float, wave: String = "square", vol: float = 0.25) -> void:
	if not enabled:
		return
	_active_tones.append({
		"f0": f0, "f1": f1, "dur": dur,
		"wave": wave, "vol": vol,
		"elapsed": 0.0, "phase": 0.0
	})

func play_bomb() -> void:
	_tone(240.0, 120.0, 0.11, "sine", 0.25)

func play_explode() -> void:
	_tone(140.0, 34.0, 0.28, "noise", 0.32)
	_tone(110.0, 38.0, 0.22, "saw", 0.22)

func play_mine_blast() -> void:
	_tone(110.0, 22.0, 0.45, "noise", 0.45)
	_tone(160.0, 28.0, 0.38, "saw", 0.32)

func play_flag() -> void:
	_tone(520.0, 760.0, 0.08, "sine", 0.20)

func play_dash() -> void:
	_tone(320.0, 680.0, 0.10, "sine", 0.18)

func play_kick() -> void:
	_tone(180.0, 420.0, 0.09, "square", 0.20)

func play_gem() -> void:
	_tone(660.0, 1120.0, 0.14, "sine", 0.24)

func play_warn() -> void:
	_tone(880.0, 880.0, 0.07, "square", 0.18)

func play_hurt() -> void:
	_tone(190.0, 65.0, 0.25, "saw", 0.30)

func play_kill() -> void:
	_tone(420.0, 880.0, 0.16, "square", 0.22)

func play_win() -> void:
	_tone(523.0, 1046.0, 0.32, "sine", 0.28)
