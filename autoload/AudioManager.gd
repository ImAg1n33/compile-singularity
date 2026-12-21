extends Node

signal mute_changed(muted: bool)

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 16

var is_muted: bool = false

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_init_pool()
	_build_sfx_bank()


func _exit_tree() -> void:
	for p in _players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_players.clear()
	_streams.clear()


func _init_pool() -> void:
	for i in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_players.append(p)


func _build_sfx_bank() -> void:
	_streams[&"shoot_blank"] = _synth_tone(0.055, 760.0, 420.0, 0.16, &"square", 0.0)
	_streams[&"shoot_red"] = _synth_tone(0.11, 280.0, 95.0, 0.24, &"saw", 0.26)
	_streams[&"shoot_blue"] = _synth_tone(0.09, 1280.0, 520.0, 0.17, &"sine", 0.08)
	_streams[&"hit"] = _synth_tone(0.04, 340.0, 180.0, 0.14, &"noise_mix", 0.5)
	_streams[&"enemy_die"] = _synth_tone(0.13, 240.0, 68.0, 0.22, &"square", 0.45)
	_streams[&"pickup"] = _synth_tone(0.075, 580.0, 1140.0, 0.2, &"sine", 0.0)
	_streams[&"explode"] = _synth_tone(0.22, 185.0, 48.0, 0.34, &"saw", 0.55)
	_streams[&"detonate_empty"] = _synth_tone(0.08, 220.0, 165.0, 0.18, &"triangle", 0.05)
	_streams[&"evolve"] = _synth_arpeggio([392.0, 523.25, 659.25, 783.99, 1046.5], 0.075, 0.28)
	_streams[&"player_hit"] = _synth_tone(0.16, 150.0, 55.0, 0.34, &"saw", 0.45)
	_streams[&"shoot_purple"] = _synth_tone(0.065, 520.0, 290.0, 0.16, &"triangle", 0.14)
	_streams[&"virus_pop"] = _synth_tone(0.18, 310.0, 72.0, 0.28, &"saw", 0.42)
	_streams[&"hammer_slam"] = _synth_tone(0.2, 165.0, 42.0, 0.3, &"square", 0.5)
	_streams[&"boomerang"] = _synth_tone(0.11, 440.0, 880.0, 0.15, &"triangle", 0.08)
	_streams[&"shield_block"] = _synth_tone(0.14, 920.0, 620.0, 0.26, &"sine", 0.08)
	_streams[&"wave_clear"] = _synth_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.09, 0.26)
	_streams[&"victory"] = _synth_arpeggio([392.0, 523.25, 659.25, 783.99, 987.77, 1046.5], 0.11, 0.32)
	# M3 Boss / 奇点 / 失败音效
	_streams[&"singularity"] = _synth_tone(0.42, 120.0, 44.0, 0.42, &"saw", 0.35)
	_streams[&"boss_laser_warn"] = _synth_tone(0.14, 980.0, 1260.0, 0.2, &"square", 0.04)
	_streams[&"boss_laser_fire"] = _synth_tone(0.38, 420.0, 88.0, 0.36, &"saw", 0.52)
	_streams[&"boss_phase"] = _synth_arpeggio([196.0, 261.63, 185.0, 311.13], 0.09, 0.32)
	_streams[&"defeat"] = _synth_arpeggio([392.0, 311.13, 261.63, 196.0], 0.13, 0.3)


func set_muted(muted: bool) -> void:
	is_muted = muted
	var bus_idx: int = AudioServer.get_bus_index(&"Master")
	if bus_idx >= 0:
		AudioServer.set_bus_mute(bus_idx, is_muted)
	mute_changed.emit(is_muted)


func toggle_mute() -> bool:
	set_muted(not is_muted)
	return is_muted


func play_sfx(sfx_name: StringName, pitch_scale: float = 1.0, volume_db: float = -6.0) -> void:
	if is_muted or not _streams.has(sfx_name) or _players.is_empty():
		return
	var stream: AudioStreamWAV = _streams[sfx_name] as AudioStreamWAV
	if stream == null:
		return
	var player: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = stream
	player.pitch_scale = clampf(pitch_scale, 0.35, 2.5)
	player.volume_db = volume_db
	player.play()


func play_chain_explosion(chain_count: int) -> void:
	var pitch: float = minf(1.0 + float(maxi(chain_count - 1, 0)) * 0.08, 2.0)
	play_sfx(&"explode", pitch, -3.5)


func _synth_tone(
	duration: float,
	freq_start: float,
	freq_end: float,
	amplitude: float,
	waveform: StringName,
	noise_mix: float
) -> AudioStreamWAV:
	var sample_count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var phase: float = 0.0

	for i in range(sample_count):
		var t: float = float(i) / float(maxi(sample_count - 1, 1))
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)

		var env: float = (1.0 - t)
		if t < 0.04:
			env *= t / 0.04
		env = pow(maxf(env, 0.0), 1.35)

		var sample: float = 0.0
		match waveform:
			&"sine":
				sample = sin(phase)
			&"square":
				sample = 0.7 if sin(phase) >= 0.0 else -0.7
			&"saw":
				var norm: float = fmod(phase / TAU, 1.0)
				sample = (norm * 2.0 - 1.0) * 0.85
			&"triangle":
				var norm_t: float = fmod(phase / TAU, 1.0)
				sample = 1.0 - 4.0 * absf(norm_t - 0.5)
			_:
				sample = sin(phase) * 0.5

		if noise_mix > 0.0:
			var n: float = _rng.randf_range(-1.0, 1.0)
			sample = lerpf(sample, n, clampf(noise_mix, 0.0, 1.0))

		var pcm: int = clampi(int(sample * env * amplitude * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, pcm)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _synth_arpeggio(freqs: Array, step_duration: float, amplitude: float) -> AudioStreamWAV:
	var step_samples: int = maxi(int(step_duration * float(SAMPLE_RATE)), 1)
	var total_samples: int = step_samples * freqs.size() + int(0.18 * float(SAMPLE_RATE))
	var data: PackedByteArray = PackedByteArray()
	data.resize(total_samples * 2)
	var phase: float = 0.0

	for i in range(total_samples):
		var step_idx: int = mini(i / step_samples, freqs.size() - 1)
		var freq: float = float(freqs[step_idx])
		phase += TAU * freq / float(SAMPLE_RATE)

		var local_i: int = i - step_idx * step_samples
		var local_t: float = clampf(float(local_i) / float(step_samples), 0.0, 1.0)
		var overall_t: float = float(i) / float(maxi(total_samples - 1, 1))
		var env: float = (1.0 - overall_t * 0.72)
		if local_t < 0.08:
			env *= local_t / 0.08
		if i >= step_samples * freqs.size():
			var tail_t: float = float(i - step_samples * freqs.size()) / float(maxi(total_samples - step_samples * freqs.size(), 1))
			env *= (1.0 - tail_t)

		var s1: float = sin(phase)
		var s2: float = sin(phase * 2.0) * 0.35
		var pcm: int = clampi(int((s1 + s2) * 0.72 * env * amplitude * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, pcm)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
