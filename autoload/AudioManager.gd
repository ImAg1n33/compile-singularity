extends Node

signal mute_changed(muted: bool)

const Sounds := preload("res://autoload/InstrumentSounds.gd")
const AUDIO_DIR := "res://assets/audio/"
const WEAPON := &"SFX_Weapon"
const EXPLOSION := &"SFX_Explosion"
const UI := &"SFX_UI"
const EXPLOSION_LIMIT := 3
const RETRIGGER_MS := 50
const PLAYER_HIT_RETRIGGER_MS := 80
const WORM_FUSE_RETRIGGER_MS := 100
const FIRE := [&"shoot_blank", &"shoot_red", &"shoot_blue", &"shoot_purple", &"boomerang", &"hammer_slam"]
const DEBOUNCE := [&"hit", &"pickup", &"shield_block", &"enemy_die", &"virus_pop"]

var is_muted := false
var music := preload("res://autoload/MusicDirector.gd").new()
var _external_results: Array[StringName] = []
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _last_play_ms: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	music.name = "MusicDirector"
	add_child(music)
	_init_pool(WEAPON, 8)
	_init_pool(EXPLOSION, EXPLOSION_LIMIT)
	_init_pool(UI, 5)
	_build_sfx_bank()
	SettingsManager.apply_audio_buses()
	is_muted = SettingsManager.sfx_muted or SettingsManager.sfx_volume == 0


func _exit_tree() -> void:
	for player in _players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_players.clear()
	_streams.clear()


func _init_pool(bus: StringName, size: int) -> void:
	for i in size:
		var player := AudioStreamPlayer.new()
		player.bus = bus
		player.max_polyphony = 1
		if bus == EXPLOSION:
			player.finished.connect(_balance_explosions)
		add_child(player)
		_players.append(player)


func _build_sfx_bank() -> void:
	var synth := Sounds.new()
	var keys := Sounds.PULSES.keys() + Sounds.SEQUENCES.keys() + [&"explode", &"ui_click"]
	for key: StringName in keys:
		var stem := "explosion" if key == &"explode" else String(key)
		var external := _load_sound(stem)
		if external != null and key in [&"victory", &"defeat"]:
			_external_results.append(key)
		_streams[key] = external if external != null else synth.build(key)


func _load_sound(stem: String) -> AudioStream:
	for ext in [".ogg", ".wav"]:
		var path: String = AUDIO_DIR + stem + ext
		if not ResourceLoader.exists(path, "AudioStream"):
			continue
		var stream := ResourceLoader.load(path, "AudioStream", ResourceLoader.CACHE_MODE_IGNORE) as AudioStream
		if stream == null or stream.get_length() <= 0.0:
			continue
		# SFX must release their voice even when a source was imported with looping.
		if stream is AudioStreamOggVorbis:
			stream.loop = false
		elif stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		else:
			continue
		return stream
	return null


func _sync_sfx_mute_from_settings(muted: bool) -> void:
	if is_muted == muted:
		return
	is_muted = muted
	if muted:
		for player in _players:
			player.stop()
		_last_play_ms.clear()
	mute_changed.emit(is_muted)


func set_muted(muted: bool) -> void:
	is_muted = muted
	var sfx_idx := AudioServer.get_bus_index(&"SFX")
	if sfx_idx >= 0:
		AudioServer.set_bus_mute(sfx_idx, muted)
	for bus_name in [WEAPON, EXPLOSION, UI]:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx >= 0:
			AudioServer.set_bus_mute(idx, muted)
	if muted:
		for player in _players:
			player.stop()
		_last_play_ms.clear()
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null and bool(sm.get("sfx_muted")) != muted and not bool(sm.get("_applying_audio")):
		sm.call(&"set_sfx", int(sm.get("sfx_volume")), muted, false)
	mute_changed.emit(is_muted)


func toggle_mute() -> bool:
	set_muted(not is_muted)
	return is_muted


func _bus_for(key: StringName) -> StringName:
	if key in [&"explode", &"virus_pop", &"hammer_slam"]:
		return EXPLOSION
	if key in FIRE or key in [&"hit", &"enemy_die", &"shield_block", &"boss_laser_fire", &"worm_fuse"]:
		return WEAPON
	return UI


func _balance_explosions() -> void:
	var count := 0
	for p in _players:
		if p.bus == EXPLOSION and p.playing:
			count += 1
	if count == 0:
		return
	# Equal-power gain reduction applies to existing voices as well as new ones.
	var reduction := linear_to_db(1.0 / sqrt(float(count)))
	for p in _players:
		if p.bus == EXPLOSION and p.playing:
			p.volume_db = float(p.get_meta(&"base_db")) + reduction


func play_sfx(sfx_name: StringName, pitch_scale: float = 1.0, volume_db: float = -6.0) -> void:
	# End the battle transport even while muted. A user result sample takes
	# precedence over the music cue, never play both melodies.
	if sfx_name in [&"victory", &"defeat"]:
		var use_music := sfx_name not in _external_results
		music.finish(sfx_name, use_music)
		if use_music:
			return
	if is_muted or not _streams.has(sfx_name):
		return
	var bus := _bus_for(sfx_name)
	var now := Time.get_ticks_msec()
	var is_shot := sfx_name in FIRE
	var key := &"weapon_fire" if is_shot else sfx_name
	if is_shot or sfx_name in DEBOUNCE:
		if now - int(_last_play_ms.get(key, -RETRIGGER_MS)) < RETRIGGER_MS:
			return
	elif sfx_name == &"player_hit":
		if now - int(_last_play_ms.get(key, -PLAYER_HIT_RETRIGGER_MS)) < PLAYER_HIT_RETRIGGER_MS:
			return
	elif sfx_name == &"worm_fuse":
		if now - int(_last_play_ms.get(key, -WORM_FUSE_RETRIGGER_MS)) < WORM_FUSE_RETRIGGER_MS:
			return

	# Drop excess events rather than cutting a playing waveform or building a backlog.
	for player in _players:
		if player.bus != bus or player.playing:
			continue
		_last_play_ms[key] = now
		var gain := minf(volume_db, -8.0)
		if sfx_name == &"player_hit":
			gain = clampf(volume_db, -14.0, -6.0)
		elif sfx_name == &"boss_laser_warn":
			gain = clampf(volume_db, -12.0, -3.0)
		elif sfx_name == &"worm_fuse":
			gain = clampf(volume_db, -18.0, -12.0)
		elif is_shot:
			gain = clampf(volume_db - 8.0, -18.0, -14.0)
		elif sfx_name in DEBOUNCE:
			gain = minf(volume_db, -12.0)
		if bus == EXPLOSION:
			gain = minf(gain, -10.0)
			player.set_meta(&"base_db", gain)
		player.stream = _streams[sfx_name]
		player.pitch_scale = clampf(pitch_scale, 0.35, 1.45)
		player.volume_db = gain
		player.play()
		if bus == EXPLOSION:
			_balance_explosions()
			music.duck(3.0, 0.16)
		elif sfx_name == &"player_hit":
			music.duck(4.5, 0.20)
		elif sfx_name == &"boss_laser_warn":
			music.duck(6.0, 0.28)
		elif sfx_name == &"boss_laser_fire":
			music.duck(3.0, 0.18)
		return


func play_chain_explosion(chain_count: int) -> void:
	var pitch := minf(0.82 + float(maxi(chain_count - 1, 0)) * 0.055, 1.45)
	play_sfx(&"explode", pitch, -10.0)
