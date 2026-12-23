extends RefCounted

# Mono one-shots. Keep the synth's random sequence separate from gameplay.
const RATE := 22050
# Duration, onset and release frequencies, level, transient texture.
const PULSES := {
	&"shoot_blank": [0.078, 465.0, 205.0, 0.46, 0.13],
	&"shoot_red": [0.132, 245.0, 105.0, 0.54, 0.31],
	&"shoot_blue": [0.106, 725.0, 285.0, 0.42, 0.06],
	&"shoot_purple": [0.098, 420.0, 192.0, 0.46, 0.12],
	&"boomerang": [0.156, 236.0, 517.0, 0.42, 0.12],
	&"hit": [0.059, 264.0, 132.0, 0.40, 0.38],
	&"enemy_die": [0.128, 194.0, 77.0, 0.40, 0.29],
	&"pickup": [0.106, 436.0, 662.0, 0.32, 0.05],
	&"detonate_empty": [0.09, 210.0, 139.0, 0.34, 0.20],
	&"player_hit": [0.184, 195.0, 76.0, 0.50, 0.28],
	&"virus_pop": [0.151, 292.0, 96.0, 0.49, 0.20],
	&"hammer_slam": [0.212, 174.0, 68.0, 0.64, 0.26],
	&"shield_block": [0.14, 566.0, 356.0, 0.38, 0.10],
	&"singularity": [0.49, 112.0, 58.0, 0.59, 0.16],
	&"boss_laser_warn": [0.208, 552.0, 824.0, 0.62, 0.025],
	&"boss_laser_fire": [0.38, 326.0, 90.0, 0.49, 0.22],
	&"worm_fuse": [0.068, 880.0, 1320.0, 0.24, 0.02]
}
const SEQUENCES := {
	&"evolve": [[293.66, 440.0, 554.37, 587.33], 0.083],
	&"wave_clear": [[293.66, 369.99, 440.0], 0.10],
	&"victory": [[220.0, 293.66, 369.99, 440.0, 587.33], 0.135],
	&"boss_phase": [[196.0, 233.08, 185.0, 220.0], 0.103],
	&"defeat": [[293.66, 220.0, 185.0, 146.83], 0.158]
}

var _noise := RandomNumberGenerator.new()


func _init() -> void:
	_noise.seed = 1984


func build(key: StringName) -> AudioStreamWAV:
	if key == &"explode":
		return _impact()
	if key == &"player_hit":
		return _player_hit()
	if key == &"worm_fuse":
		return _worm_fuse()
	if key == &"ui_click":
		return _relay()
	if SEQUENCES.has(key):
		return _chime(SEQUENCES[key][0], SEQUENCES[key][1])
	var params: Array = PULSES[key]
	return _pulse(params[0], params[1], params[2], params[3], params[4])


func _render(samples: PackedFloat32Array, cutoff: float) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(2 * samples.size())
	var low := 0.0
	var mix := 1.0 - exp(-TAU * cutoff / RATE)
	for i in samples.size():
		low += (samples[i] - low) * mix
		var release := minf(1.0, (samples.size() - 1 - i) / (0.008 * RATE))
		pcm.encode_s16(i * 2, roundi(clampf(low * release, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = pcm
	return wav


func _pulse(duration: float, start: float, end: float, level: float, texture: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(roundi(duration * RATE))
	var phase := 0.0
	for i in samples.size():
		var time := float(i) / RATE
		var t := time / duration
		phase += TAU * lerpf(start, end, 1.0 - pow(1.0 - t, 2.0)) / RATE
		var body := 0.81 * sin(phase) + 0.17 * sin(2.014 * phase) * exp(-t * 5.0)
		var transient := _noise.randf_range(-1.0, 1.0) * texture * exp(-time * 65.0)
		var envelope := smoothstep(0.0, 0.0035, time) * pow(maxf(0.0, 1.0 - t), 1.7)
		samples[i] = level * envelope * (body + transient)
	return _render(samples, 2700.0)


func _player_hit() -> AudioStreamWAV:
	var duration := 0.24
	var samples := PackedFloat32Array()
	samples.resize(roundi(duration * RATE))
	var phase := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		# Softened low-end thump (155 -> 46 Hz) + gentle analog signal dropout.
		var freq := 46.0 + 109.0 * exp(-t * 28.0)
		phase += TAU * freq / RATE
		var thump := 0.62 * sin(phase) * exp(-t * 11.0)
		var sub := 0.24 * sin(phase * 0.5) * exp(-t * 9.5)
		var glitch := 0.0
		if t >= 0.002 and t <= 0.068:
			var step_wave := signf(sin(TAU * (185.0 + 92.0 * floorf(t * 90.0)) * t))
			var crackle := _noise.randf_range(-1.0, 1.0) * 0.26
			glitch = (step_wave * 0.16 + crackle) * exp(-t * 32.0)
		var raw := tanh((thump + sub + glitch) * 1.08)
		# Mild analog carrier dropout notch (0.022s..0.030s) without harsh spike.
		var dropout := 0.28 if (t >= 0.022 and t <= 0.030) else 1.0
		var env := smoothstep(0.0, 0.0018, t) * minf(1.0, (duration - t) / 0.035)
		samples[i] = raw * dropout * env
	return _render(samples, 2500.0)


func _worm_fuse() -> AudioStreamWAV:
	var duration := 0.068
	var samples := PackedFloat32Array()
	samples.resize(roundi(duration * RATE))
	var phase := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		# Soft two-step oscilloscope chirp (880 -> 1320 Hz), low-passed to stay gentle in swarms.
		var freq := 880.0 if t < 0.028 else 1320.0
		phase += TAU * freq / RATE
		var env := smoothstep(0.0, 0.004, t) * exp(-t * 28.0) * minf(1.0, (duration - t) / 0.012)
		samples[i] = 0.26 * sin(phase) * env
	return _render(samples, 2200.0)


func _impact() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(roundi(0.285 * RATE))
	var phase := 0.0
	var rumble := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		# Falling drum head: 154 Hz attack, 84 Hz tail. A short filtered crack follows.
		phase += TAU * (84.0 + 70.0 * exp(-t * 23.0)) / RATE
		var noise := _noise.randf_range(-1.0, 1.0)
		rumble += 0.09 * (noise - rumble)
		var body := 0.60 * sin(phase) * exp(-t * 12.0)
		var skin := 0.135 * sin(phase * 1.81) * exp(-t * 37.0)
		var crack := 0.085 * noise * exp(-t * 84.0) + rumble * 0.43 * exp(-t * 17.0)
		samples[i] = smoothstep(0.0, 0.003, t) * (body + skin + crack)
	return _render(samples, 2150.0)


func _relay() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(roundi(0.065 * RATE))
	for i in samples.size():
		var time := float(i) / RATE
		# Separate the contact and its softer mechanical return.
		for contact in 2:
			var t := time - contact * 0.018
			if t < 0:
				continue
			var shell := sin(TAU * (584.0 - 163.0 * contact) * t) * exp(-t * 155.0)
			var tick := _noise.randf_range(-1.0, 1.0) * exp(-t * 465.0)
			samples[i] += smoothstep(0.0, 0.0006, t) * (shell * 0.32 + tick * 0.48) * (1.0 - 0.48 * contact)
	return _render(samples, 3500.0)


func _chime(notes: Array, step: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(roundi((notes.size() * step + 0.18) * RATE))
	for n in notes.size():
		var begin := roundi(n * step * RATE)
		for i in range(begin, mini(samples.size(), begin + roundi(0.28 * RATE))):
			var t := float(i - begin) / RATE
			var phase: float = TAU * notes[n] * t
			var bell := sin(phase) + 0.14 * sin(phase * 2.02) * exp(-t * 29.0)
			samples[i] += 0.31 * bell * smoothstep(0.0, 0.005, t) * exp(-t * 14.0)
	return _render(samples, 2500.0)
