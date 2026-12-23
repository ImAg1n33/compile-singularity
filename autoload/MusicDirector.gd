extends Node

# One transport per scene. Even inaudible stems run on the same audio clock.
signal settings_changed

const SETTINGS := "user://music.cfg"
const BUS := &"BGM"
const BANKS := {
	&"menu": ["menu"],
	&"combat": ["base", "drive", "lead", "surge", "boost"],
	&"boss": ["b1", "b2", "b3", "boss_boost"],
	&"bay": ["compile", "port"],
}
const TRIM_DB := {&"menu": -11.0, &"combat": -14.0, &"boss": -15.0, &"bay": -11.5}
const FADE_OUT := 0.28
# Music landmarks only. The default continuous spawner has no scripted pincers.
const LANDMARKS := {
	4: [12.5, 15.5, 32.5, 36.0],
	5: [12.5, 16.0, 28.5, 32.0, 44.0, 48.0, 52.0],
}

class Deck:
	var voices: Array[AudioStreamPlayer] = []
	var gains := PackedFloat32Array()
	var targets := PackedFloat32Array()
	var fade := 0.0

	func retire() -> void:
		for voice in voices:
			voice.stop()
			voice.queue_free()

	func apply_gain() -> void:
		for i in voices.size():
			voices[i].volume_db = linear_to_db(maxf(0.00001, fade * gains[i]))


var volume := 80
var muted := false
var scene: StringName = &""
var wave := 0
var phase := 1
var elapsed := 0.0
var _duration := 0.0
var _bus: int
var _filter: AudioEffectLowPassFilter
var _deck := Deck.new()
var _tail := Deck.new()
var _cue: AudioStreamPlayer
var _hero: Node
var _low_hp := false
var _accent_end := 0.0
var _accent := 0.0
var _landmark := 0
var _phase_age := 0.0
var _duck_db := 0.0
var _duck_hold := 0.0
var _reduction := 0.0
var _result_delay := 0.0
var _pending: StringName = &""
var _bank_cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bus = AudioServer.get_bus_index(BUS)
	if _bus >= 0 and AudioServer.get_bus_effect_count(_bus) > 0:
		_filter = AudioServer.get_bus_effect(_bus, 0) as AudioEffectLowPassFilter
	else:
		_filter = null
	_cue = _voice()
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null:
		volume = clampi(int(sm.get("bgm_volume")), 0, 100)
		muted = bool(sm.get("bgm_muted"))
	_apply_settings()
	SignalBus.wave_started.connect(_wave_started)
	SignalBus.wave_time_updated.connect(_wave_time)
	SignalBus.formation_queued.connect(_formation)
	SignalBus.boss_phase_changed.connect(_phase_changed)
	SignalBus.player_hp_changed.connect(_health)
	SignalBus.intermission_started.connect(_intermission)


func _voice() -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = BUS
	voice.volume_db = -100.0
	add_child(voice)
	return voice


func _exit_tree() -> void:
	for voice in get_children():
		voice.stop()
		voice.stream = null
	_bank_cache.clear()


func configure(level: int, silent: bool) -> void:
	volume = clampi(level, 0, 100)
	muted = silent
	_apply_settings()
	settings_changed.emit()


func save_settings() -> void:
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method(&"set_bgm"):
		sm.call(&"set_bgm", volume, muted, true)
		return
	var prefs := ConfigFile.new()
	prefs.set_value("bgm", "level", volume)
	prefs.set_value("bgm", "muted", muted)
	if prefs.save(SETTINGS) != OK:
		push_warning("Unable to persist music volume")


func _apply_settings() -> void:
	if _bus < 0:
		return
	AudioServer.set_bus_mute(_bus, muted or volume == 0)
	AudioServer.set_bus_volume_db(_bus, linear_to_db(maxi(volume, 1) / 80.0) - _reduction)


func _stream(key: String, looping: bool) -> AudioStreamOggVorbis:
	if not _bank_cache.has(key):
		# Loop flags belong to this transport, not the global resource cache.
		var path := "res://assets/audio/music/" + key + ".ogg"
		if not ResourceLoader.exists(path, "AudioStream"):
			push_warning("Missing music stream: " + path)
			return null
		var stream := ResourceLoader.load(path, "AudioStream", ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamOggVorbis
		if stream == null:
			push_warning("Failed to load music stream: " + path)
			return null
		stream.loop = looping
		_bank_cache[key] = stream
	return _bank_cache[key]


func _switch(next: StringName) -> void:
	_tail.retire()
	_tail = _deck
	if _tail.fade == 0.0:
		_tail.retire()
		_tail = Deck.new()
	_deck = Deck.new()
	_cue.stop()
	_pending = &""
	scene = next
	_accent = 0.0
	_landmark = 0
	_accent_end = 0.0
	_duck_hold = 0.0
	_duck_db = 0.0
	if not BANKS.has(scene):
		return
	# Load the complete bank before starting a single voice. No delayed starts
	# when a pattern becomes audible, including on a cold Web cache.
	for key: String in BANKS[scene]:
		var voice := _voice()
		var s := _stream(key, true)
		if s == null:
			voice.queue_free()
			continue
		voice.stream = s
		_deck.voices.append(voice)
		_deck.gains.append(0.0)
		_deck.targets.append(0.0)
	if _deck.voices.is_empty():
		return
	# Keep the mixer from consuming a block between the first and last start.
	# All resource I/O and node setup must remain outside this critical section.
	AudioServer.lock()
	for voice in _deck.voices:
		voice.play()
	AudioServer.unlock()


func menu() -> void:
	_hero = null
	_low_hp = false
	_switch(&"menu")
	_deck.targets[0] = 1.0


func _wave_started(index: int, duration: float, _port: String) -> void:
	wave = index
	phase = 1
	_phase_age = 0.0
	elapsed = 0.0
	_duration = duration
	_hero = get_tree().get_first_node_in_group(&"player")
	_switch(&"boss" if index == GameState.MAX_WAVES else &"combat")
	_arrange()


func _intermission(_index: int) -> void:
	_switch(&"bay")
	_deck.targets[0] = 1.0


func choose_port() -> void:
	if scene == &"bay":
		_deck.targets[0] = 0.62
		_deck.targets[1] = 1.0


func _wave_time(index: int, remaining: float, _cap: int) -> void:
	if scene == &"combat" and index == wave:
		elapsed = _duration - remaining
		_arrange()


func _health(current: float, maximum: float) -> void:
	var ratio := current / maxf(maximum, 1.0)
	_low_hp = ratio <= 0.25 or (_low_hp and ratio < 0.32)


func _phase_changed(index: int) -> void:
	if scene != &"boss" or index <= phase:
		return
	phase = index
	_phase_age = 0.0
	_arrange()
	if phase == 3:
		_sweep()


func _formation(index: int, kind: StringName, at: float) -> void:
	if scene != &"combat" or wave != index:
		return
	elapsed = at
	# On the continuous plan, wait for the first actual batch in a window.
	# Discard missed windows rather than replaying old accents after a cap.
	if kind == &"regular":
		if not LANDMARKS.has(index):
			return
		var marks: Array = LANDMARKS[index]
		while _landmark < marks.size() and at - float(marks[_landmark]) >= 2.0:
			_landmark += 1
		if _landmark >= marks.size() or at < float(marks[_landmark]):
			return
		var mark := float(marks[_landmark])
		_landmark += 1
		if index == 4:
			kind = &"pincer_2" if mark < 18.0 else &"focus_push"
		else:
			kind = &"combo_line" if mark >= 28.0 and mark < 36.0 else &"pincer_3"
	match kind:
		&"pincer_2":
			_accent = 0.48
			_accent_end = at + 2.35
		&"focus_push":
			_accent = 0.8 if at < 35.0 else 1.0
			_accent_end = minf(at + 3.5, 40.0)
		&"combo_line":
			_accent = 0.84
			_accent_end = at + 3.4
		&"pincer_3":
			if at < 40.0:
				_accent = 0.62
				_accent_end = at + 3.1
			else:
				# 44 / 48 / 52 s. A skipped spawn never triggers a musical hit.
				_accent = 0.50 if at < 48.0 else (0.75 if at < 52.0 else 1.0)
				_accent_end = 56.0
	_arrange()
	if kind == &"focus_push" or (kind == &"pincer_3" and at >= 44.0 and at < 46.0):
		_sweep()


func _sweep() -> void:
	var s := _stream("sweep", false)
	if s == null:
		return
	_cue.stream = s
	_cue.volume_db = -19.0
	_cue.play()


func _arrange() -> void:
	if scene == &"boss":
		if _deck.targets.size() < 3:
			return
		# Let the firewall close before the final brass and gallop take over.
		var drop := phase == 3 and _phase_age < 0.5
		_deck.targets[0] = 0.38 if drop else 1.0
		_deck.targets[1] = 0.0 if phase == 1 else (0.42 if drop else 1.0)
		_deck.targets[2] = 1.0 if phase == 3 and not drop else 0.0
		return
	if _deck.targets.size() < 4:
		return
	var wi := clampi(wave - 1, 0, 4)
	var drive: float = [0.35, 0.75, 0.92, 1.0, 1.0][wi]
	var lead: float = [0.0, 0.26, 0.66, 0.92, 1.0][wi]
	var surge := _accent if elapsed < _accent_end else 0.0
	if wave == 4:
		if elapsed >= 40.0 and elapsed < 44.0:
			drive = 0.48
			lead = 0.25
		elif elapsed >= 44.0:
			surge = 0.72 * (1.0 - smoothstep(51.0, 55.0, elapsed))
	elif wave == 5:
		if elapsed >= 36.0 and elapsed < 43.0:
			drive = 0.34
			lead = 0.22
		elif elapsed >= 56.0:
			lead = 0.26
			drive = 0.66
	_deck.targets[0] = 1.0
	_deck.targets[1] = drive
	_deck.targets[2] = lead
	_deck.targets[3] = surge


func duck(depth: float, hold: float) -> void:
	if scene != &"combat" and scene != &"boss":
		return
	if depth >= _duck_db or _duck_hold <= 0.0:
		_duck_db = depth
		_duck_hold = hold


func finish(result: StringName, use_music: bool) -> void:
	if scene == result:
		return
	_switch(result)
	_hero = null
	_low_hp = false
	if use_music:
		_pending = result
		_result_delay = 0.55 if result == &"victory" else 0.13


func _process(delta: float) -> void:
	var dt := minf(delta / maxf(0.001, Engine.time_scale), 0.15)
	var fighting := scene == &"combat" or scene == &"boss"
	var paused := fighting and get_tree().paused
	if not _pending.is_empty():
		_result_delay -= dt
		if _result_delay <= 0.0:
			var cue_stream := _stream(_pending, false)
			if cue_stream != null:
				_cue.stream = cue_stream
				_cue.volume_db = -10.5
				_cue.play()
			_pending = &""
	if scene == &"boss" and phase == 3 and not paused and _phase_age < 0.5:
		_phase_age += delta
		if _phase_age >= 0.5:
			_arrange()
	if _tail.fade > 0.0:
		_tail.fade = maxf(0.0, _tail.fade - dt / FADE_OUT)
		_tail.apply_gain()
		if _tail.fade <= 0.0:
			_tail.retire()
			_tail = Deck.new()
	_mix(dt, fighting, paused)
	_duck_hold -= dt
	var ducking := _duck_db if _duck_hold > 0.0 else 0.0
	var target := (8.0 if paused else 0.0) + ducking
	_reduction = move_toward(_reduction, target, dt * (360.0 if target > _reduction else 18.0))
	var cutoff := 1300.0 if paused else (3200.0 if fighting and _low_hp else 19000.0)
	if _filter != null:
		_filter.cutoff_hz = lerpf(_filter.cutoff_hz, cutoff, 1.0 - exp(-dt * 16.0))
	_apply_settings()


func _mix(dt: float, fighting: bool, paused: bool) -> void:
	if _deck.voices.is_empty():
		return
	_deck.fade = minf(1.0, _deck.fade + dt / 0.36)
	var trim := db_to_linear(float(TRIM_DB[scene]))
	if fighting:
		# Follow gameplay time through hit-stop, refresh, intermission and pause.
		var remaining := 0.0
		if is_instance_valid(_hero) and _hero.has_method(&"get_singularity_overclock_remaining"):
			remaining = _hero.get_singularity_overclock_remaining()
		_deck.targets[-1] = smoothstep(0.0, 0.20, remaining) if not paused else 0.0
	for i in _deck.gains.size():
		var boost := fighting and i == _deck.gains.size() - 1
		var scale := db_to_linear(-17.5) if boost else trim
		var speed := 24.0 if boost else (6.0 if scene == &"boss" else 3.8)
		var dest := _deck.targets[i] * scale
		_deck.gains[i] = move_toward(_deck.gains[i], dest, dt * speed * scale)
	_deck.apply_gain()
