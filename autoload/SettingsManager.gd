extends Node

signal settings_changed()
signal audio_settings_changed()
signal language_changed(locale: String)

const SETTINGS_PATH: String = "user://settings.cfg"
const LEGACY_MUSIC_PATH: String = "user://music.cfg"
const DEFAULT_MASTER_VOLUME: int = 100
const DEFAULT_BGM_VOLUME: int = 80
const DEFAULT_SFX_VOLUME: int = 100

var master_volume: int = DEFAULT_MASTER_VOLUME
var master_muted: bool = false
var bgm_volume: int = DEFAULT_BGM_VOLUME
var bgm_muted: bool = false
var sfx_volume: int = DEFAULT_SFX_VOLUME
var sfx_muted: bool = false
var language: String = "zh"

var _applying_audio: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		# Deterministic defaults for headless CI and automated gate tests.
		master_volume = DEFAULT_MASTER_VOLUME
		master_muted = false
		bgm_volume = DEFAULT_BGM_VOLUME
		bgm_muted = false
		sfx_volume = DEFAULT_SFX_VOLUME
		sfx_muted = false
		language = "zh"
		apply_audio_buses()
		return

	if not FileAccess.file_exists(SETTINGS_PATH):
		_init_first_run_defaults()
		apply_audio_buses()
	else:
		load_settings(SETTINGS_PATH)


func _init_first_run_defaults() -> void:
	master_volume = DEFAULT_MASTER_VOLUME
	master_muted = false
	bgm_volume = DEFAULT_BGM_VOLUME
	bgm_muted = false
	sfx_volume = DEFAULT_SFX_VOLUME
	sfx_muted = false
	# Migrate legacy BGM config if present.
	var legacy: ConfigFile = ConfigFile.new()
	if FileAccess.file_exists(LEGACY_MUSIC_PATH) and legacy.load(LEGACY_MUSIC_PATH) == OK:
		bgm_volume = clampi(int(legacy.get_value("bgm", "level", DEFAULT_BGM_VOLUME)), 0, 100)
		bgm_muted = bool(legacy.get_value("bgm", "muted", false))
	var os_lang: String = OS.get_locale_language().to_lower()
	language = "zh" if os_lang.begins_with("zh") else "en"


func normalize_language(locale: String) -> String:
	return "en" if locale.to_lower().begins_with("en") else "zh"


func set_master(volume: int, muted: bool, persist: bool = true) -> void:
	var new_vol: int = clampi(volume, 0, 100)
	var changed: bool = (new_vol != master_volume or muted != master_muted)
	master_volume = new_vol
	master_muted = muted
	apply_audio_buses()
	if persist:
		save_settings(SETTINGS_PATH)
	if changed:
		audio_settings_changed.emit()
		settings_changed.emit()


func set_bgm(volume: int, muted: bool, persist: bool = true) -> void:
	var new_vol: int = clampi(volume, 0, 100)
	var changed: bool = (new_vol != bgm_volume or muted != bgm_muted)
	bgm_volume = new_vol
	bgm_muted = muted
	apply_audio_buses()
	if persist:
		save_settings(SETTINGS_PATH)
	if changed:
		audio_settings_changed.emit()
		settings_changed.emit()


func set_sfx(volume: int, muted: bool, persist: bool = true) -> void:
	var new_vol: int = clampi(volume, 0, 100)
	var changed: bool = (new_vol != sfx_volume or muted != sfx_muted)
	sfx_volume = new_vol
	sfx_muted = muted
	apply_audio_buses()
	if persist:
		save_settings(SETTINGS_PATH)
	if changed:
		audio_settings_changed.emit()
		settings_changed.emit()


func set_language(locale: String, persist: bool = true) -> void:
	var norm: String = normalize_language(locale)
	var changed: bool = (norm != language)
	language = norm
	if persist:
		save_settings(SETTINGS_PATH)
	if changed:
		language_changed.emit(language)
		settings_changed.emit()


func apply_audio_buses() -> void:
	if _applying_audio:
		return
	_applying_audio = true

	var master_idx: int = AudioServer.get_bus_index(&"Master")
	if master_idx >= 0:
		var m_db: float = linear_to_db(maxf(float(master_volume) / 100.0, 0.0001))
		AudioServer.set_bus_volume_db(master_idx, m_db)
		AudioServer.set_bus_mute(master_idx, master_muted or master_volume == 0)

	var sfx_db: float = linear_to_db(maxf(float(sfx_volume) / 100.0, 0.0001))
	var sfx_effective_mute: bool = sfx_muted or sfx_volume == 0
	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, sfx_db)
		AudioServer.set_bus_mute(sfx_idx, sfx_effective_mute)
		# Keep child buses unmuted when parent SFX bus carries mute & gain.
		for child_bus in [&"SFX_Weapon", &"SFX_Explosion", &"SFX_UI"]:
			var c_idx: int = AudioServer.get_bus_index(child_bus)
			if c_idx >= 0:
				AudioServer.set_bus_mute(c_idx, sfx_effective_mute)
	else:
		for child_bus in [&"SFX_Weapon", &"SFX_Explosion", &"SFX_UI"]:
			var c_idx: int = AudioServer.get_bus_index(child_bus)
			if c_idx >= 0:
				AudioServer.set_bus_volume_db(c_idx, sfx_db)
				AudioServer.set_bus_mute(c_idx, sfx_effective_mute)

	var audio_mgr: Node = get_node_or_null("/root/AudioManager")
	if audio_mgr != null:
		if audio_mgr.has_method(&"_sync_sfx_mute_from_settings"):
			audio_mgr.call(&"_sync_sfx_mute_from_settings", sfx_effective_mute)
		var music_node: Node = audio_mgr.get("music") as Node
		if music_node != null and is_instance_valid(music_node) and music_node.has_method(&"configure"):
			music_node.call(&"configure", bgm_volume, bgm_muted)

	_applying_audio = false


func save_settings(path: String = SETTINGS_PATH) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "master_muted", master_muted)
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "bgm_muted", bgm_muted)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "sfx_muted", sfx_muted)
	cfg.set_value("ui", "language", language)
	var err: Error = cfg.save(path)
	if err != OK:
		push_warning("Unable to save settings to %s (err=%d)" % [path, err])
	return err


func load_settings(path: String = SETTINGS_PATH) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK:
		_init_first_run_defaults()
		apply_audio_buses()
		audio_settings_changed.emit()
		language_changed.emit(language)
		settings_changed.emit()
		return err

	master_volume = clampi(int(cfg.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)), 0, 100)
	master_muted = bool(cfg.get_value("audio", "master_muted", false))
	bgm_volume = clampi(int(cfg.get_value("audio", "bgm_volume", DEFAULT_BGM_VOLUME)), 0, 100)
	bgm_muted = bool(cfg.get_value("audio", "bgm_muted", false))
	sfx_volume = clampi(int(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0, 100)
	sfx_muted = bool(cfg.get_value("audio", "sfx_muted", false))

	var saved_lang: Variant = cfg.get_value("ui", "language", null)
	if saved_lang == null or String(saved_lang).strip_edges().is_empty():
		var os_lang: String = OS.get_locale_language().to_lower()
		language = "zh" if os_lang.begins_with("zh") else "en"
	else:
		language = normalize_language(String(saved_lang))

	apply_audio_buses()
	audio_settings_changed.emit()
	language_changed.emit(language)
	settings_changed.emit()
	return OK
