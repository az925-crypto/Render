extends Node

signal sound_radar_event(world_pos: Vector3, kind: String, intensity: float, max_range: float)
signal bot_subtitle_emitted(speaker_tag: String, text: String, duration_sec: float)

## Real Recorded Audio Engine (46 SFX/Ambient) with 2D (8ch) & 3D (14ch) pooling,
## pitch micro-variation (0.95..1.05), round-robin non-repeating variants, and ambient loops.

const MANIFEST_PATH := "res://data/audio_manifest.json"
const VOICE_MANIFEST_PATH := "res://data/bot_voicelines.json"
const LOBBY_BGM_PATH := "res://assets/audio/music/lobby_hideout_theme.ogg"
const POOL_2D_COUNT := 8
const POOL_3D_COUNT := 14
const MAX_DISTANCE_3D := 140.0

const WEAPON_SHOT_MAP := {
	"wpn_sbr74m_base": "sfx_shot_sbr74m",
	"wpn_w416_base": "sfx_shot_w416",
	"wpn_dmr12_base": "sfx_shot_dmr12",
	"wpn_m92_base": "sfx_shot_m92",
	"wpn_k9_smg_base": "sfx_shot_k9_smg",
	"wpn_v870_shotgun_base": "sfx_shot_v870"
}

const WEAPON_RELOAD_MAP := {
	"wpn_sbr74m_base": "sfx_reload_ak",
	"wpn_w416_base": "sfx_reload_ar",
	"wpn_dmr12_base": "sfx_reload_dmr",
	"wpn_m92_base": "sfx_reload_pistol",
	"wpn_k9_smg_base": "sfx_reload_smg",
	"wpn_v870_shotgun_base": "sfx_reload_shotgun"
}

const WEAPON_BOLT_MAP := {
	"wpn_sbr74m_base": "sfx_rack_ak",
	"wpn_w416_base": "sfx_bolt_ar",
	"wpn_v870_shotgun_base": "sfx_pump_shell"
}

const FOOTSTEP_COUNTS := {
	"concrete": 4,
	"dirt": 4,
	"wood": 2,
	"metal": 2
}

var streams: Dictionary = {} # String -> AudioStream
var manifest_paths: Dictionary = {} # String -> String
var failed_loads: Array[String] = []

var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_2d_idx: int = 0
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_3d_idx: int = 0

var _amb_primary: AudioStreamPlayer
var _amb_secondary: AudioStreamPlayer
var _amb_primary_id: String = ""
var _amb_secondary_id: String = ""
var _amb_primary_base_db: float = -14.0
var _amb_secondary_base_db: float = -21.0
var _sfx_scale: float = 1.0
var _amb_scale: float = 1.0

var _last_variant_idx: Dictionary = {}
var _debounce_msec: Dictionary = {}
var _death_lpf_effect: AudioEffectLowPassFilter = null
var _death_lpf_idx: int = -1
var _death_muffle_tween: Tween = null
var _death_muffle_active: bool = false
var _death_base_master_db: float = 0.0


func _ready() -> void:
	_build_pools()
	_load_manifest_streams()
	_load_bot_voicelines()
	_setup_lobby_bgm()


func _build_pools() -> void:
	for i in range(POOL_2D_COUNT):
		var p := AudioStreamPlayer.new()
		p.name = "Sfx2D_%d" % i
		add_child(p)
		_pool_2d.append(p)

	for i in range(POOL_3D_COUNT):
		var p3 := AudioStreamPlayer3D.new()
		p3.name = "Sfx3D_%d" % i
		p3.max_distance = MAX_DISTANCE_3D
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.unit_size = 6.0
		p3.max_db = 3.0
		add_child(p3)
		_pool_3d.append(p3)

	_amb_primary = AudioStreamPlayer.new()
	_amb_primary.name = "AmbientPrimary"
	_amb_primary.finished.connect(_on_amb_primary_finished)
	add_child(_amb_primary)

	_amb_secondary = AudioStreamPlayer.new()
	_amb_secondary.name = "AmbientSecondary"
	_amb_secondary.finished.connect(_on_amb_secondary_finished)
	add_child(_amb_secondary)


func _load_manifest_streams() -> void:
	streams.clear()
	manifest_paths.clear()
	failed_loads.clear()

	if not FileAccess.file_exists(MANIFEST_PATH):
		push_warning("SabronisAudio: Missing manifest at %s" % MANIFEST_PATH)
		return

	var txt: String = FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		push_warning("SabronisAudio: Invalid JSON in %s" % MANIFEST_PATH)
		return

	manifest_paths = parsed as Dictionary
	for key_var in manifest_paths.keys():
		var key: String = str(key_var)
		var res_path: String = str(manifest_paths[key_var])
		var stream: AudioStream = ResourceLoader.load(res_path) as AudioStream
		if stream:
			if key.begins_with("amb_") and "loop" in stream:
				stream.set("loop", true)
			streams[key] = stream
		else:
			failed_loads.append(key)
			push_warning("SabronisAudio: Failed to load audio '%s' (%s)" % [key, res_path])

	print("[SabronisAudio] Loaded %d/%d audio streams from manifest." % [streams.size(), manifest_paths.size()])


func get_loaded_count() -> int:
	return streams.size()


func get_expected_count() -> int:
	return manifest_paths.size()


func _next_player_2d() -> AudioStreamPlayer:
	if _pool_2d.is_empty():
		return null
	for _i in range(_pool_2d.size()):
		var p: AudioStreamPlayer = _pool_2d[_pool_2d_idx]
		_pool_2d_idx = (_pool_2d_idx + 1) % _pool_2d.size()
		if not p.playing:
			return p
	var fallback: AudioStreamPlayer = _pool_2d[_pool_2d_idx]
	_pool_2d_idx = (_pool_2d_idx + 1) % _pool_2d.size()
	return fallback


func _next_player_3d() -> AudioStreamPlayer3D:
	if _pool_3d.is_empty():
		return null
	for _i in range(_pool_3d.size()):
		var p: AudioStreamPlayer3D = _pool_3d[_pool_3d_idx]
		_pool_3d_idx = (_pool_3d_idx + 1) % _pool_3d.size()
		if not p.playing:
			return p
	var fallback: AudioStreamPlayer3D = _pool_3d[_pool_3d_idx]
	_pool_3d_idx = (_pool_3d_idx + 1) % _pool_3d.size()
	return fallback


func _allow_debounced(key: String, debounce_ms: int) -> bool:
	if debounce_ms <= 0:
		return true
	var now: int = Time.get_ticks_msec()
	var prev: int = int(_debounce_msec.get(key, -100000))
	if now - prev < debounce_ms:
		return false
	_debounce_msec[key] = now
	return true


func _pick_variant_id(prefix: String, count: int) -> String:
	if count <= 1:
		return "%s_01" % prefix
	var prev_idx: int = int(_last_variant_idx.get(prefix, -1))
	var idx: int = randi_range(1, count)
	if idx == prev_idx:
		idx = (idx % count) + 1
	_last_variant_idx[prefix] = idx
	return "%s_%02d" % [prefix, idx]


func apply_volume_settings(sfx_vol: float, amb_vol: float, music_vol: float = -1.0) -> void:
	_sfx_scale = clampf(sfx_vol, 0.0, 1.0)
	_amb_scale = clampf(amb_vol, 0.0, 1.0)
	if music_vol >= 0.0:
		_lobby_music_scale = clampf(music_vol, 0.0, 1.0)
	if _amb_primary:
		_amb_primary.volume_db = -80.0 if _amb_scale <= 0.005 else (_amb_primary_base_db + linear_to_db(_amb_scale))
	if _amb_secondary:
		_amb_secondary.volume_db = -80.0 if _amb_scale <= 0.005 else (_amb_secondary_base_db + linear_to_db(_amb_scale))
	if _lobby_bgm_player and _lobby_bgm_player.playing and not _lobby_bgm_fading_out:
		_lobby_bgm_player.volume_db = _get_lobby_bgm_target_db()


func play_sfx(sfx_id: String, volume_db: float = 0.0, pitch_min: float = 0.95, pitch_max: float = 1.05, debounce_ms: int = 0) -> void:
	if _sfx_scale <= 0.005:
		return
	if not _allow_debounced(sfx_id, debounce_ms):
		return
	var stream: AudioStream = streams.get(sfx_id, null) as AudioStream
	if not stream:
		return
	var p := _next_player_2d()
	if not p:
		return
	p.stream = stream
	p.volume_db = volume_db + linear_to_db(_sfx_scale)
	p.pitch_scale = randf_range(pitch_min, pitch_max)
	p.play()


func play_sfx_3d(sfx_id: String, world_pos: Vector3, volume_db: float = 0.0, pitch_min: float = 0.95, pitch_max: float = 1.05, unit_sz: float = 6.0, debounce_ms: int = 0) -> void:
	if _sfx_scale <= 0.005:
		return
	if not _allow_debounced(sfx_id + "_3d", debounce_ms):
		return
	var stream: AudioStream = streams.get(sfx_id, null) as AudioStream
	if not stream:
		return
	var p3 := _next_player_3d()
	if not p3:
		return
	p3.stream = stream
	p3.global_position = world_pos
	p3.volume_db = volume_db + linear_to_db(_sfx_scale)
	p3.unit_size = unit_sz
	p3.max_distance = MAX_DISTANCE_3D
	p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p3.pitch_scale = randf_range(pitch_min, pitch_max)
	p3.play()


func play_variant_2d(prefix: String, count: int, volume_db: float = 0.0, pitch_min: float = 0.95, pitch_max: float = 1.05, debounce_ms: int = 0) -> void:
	var sfx_id: String = _pick_variant_id(prefix, count)
	play_sfx(sfx_id, volume_db, pitch_min, pitch_max, debounce_ms)


func play_variant_3d(prefix: String, count: int, world_pos: Vector3, volume_db: float = 0.0, pitch_min: float = 0.95, pitch_max: float = 1.05, unit_sz: float = 5.0, debounce_ms: int = 0) -> void:
	var sfx_id: String = _pick_variant_id(prefix, count)
	play_sfx_3d(sfx_id, world_pos, volume_db, pitch_min, pitch_max, unit_sz, debounce_ms)


func play_weapon_shot_2d(weapon_id: String, is_suppressed: bool = false) -> void:
	var sfx_id: String = "sfx_shot_suppressed" if is_suppressed else str(WEAPON_SHOT_MAP.get(weapon_id, "sfx_shot_sbr74m"))
	var vol: float = -3.5 if is_suppressed else -1.0
	play_sfx(sfx_id, vol, 0.95, 1.05)


func emit_sound_radar(world_pos: Vector3, kind: String, intensity: float = 1.0, max_range: float = 95.0) -> void:
	sound_radar_event.emit(world_pos, kind, intensity, max_range)


func play_weapon_shot_3d(weapon_id: String, world_pos: Vector3, is_suppressed: bool = false) -> void:
	var sfx_id: String = "sfx_shot_suppressed" if is_suppressed else str(WEAPON_SHOT_MAP.get(weapon_id, "sfx_shot_sbr74m"))
	var vol: float = -3.0 if is_suppressed else 0.0
	var unit_sz: float = 4.0 if is_suppressed else 8.5
	play_sfx_3d(sfx_id, world_pos, vol, 0.95, 1.05, unit_sz)
	emit_sound_radar(world_pos, "gunshot", 0.65 if is_suppressed else 1.0, 55.0 if is_suppressed else 95.0)


func play_bot_footstep_3d(world_pos: Vector3, is_sprinting: bool = false) -> void:
	var vol: float = -8.0 if is_sprinting else -13.0
	play_variant_3d("sfx_step_concrete", 4, world_pos, vol, 0.92, 1.08, 4.5, 120)
	emit_sound_radar(world_pos, "footstep", 1.0 if is_sprinting else 0.62, 28.0)


func get_reload_sfx_id(weapon_id: String) -> String:
	return str(WEAPON_RELOAD_MAP.get(weapon_id, "sfx_reload_ar"))


func get_bolt_sfx_id(weapon_id: String) -> String:
	return str(WEAPON_BOLT_MAP.get(weapon_id, ""))


func play_weapon_reload(weapon_id: String) -> void:
	var sfx_id: String = get_reload_sfx_id(weapon_id)
	play_sfx(sfx_id, -2.0, 0.95, 1.05)


func play_weapon_bolt(weapon_id: String) -> void:
	var sfx_id: String = get_bolt_sfx_id(weapon_id)
	if not sfx_id.is_empty():
		play_sfx(sfx_id, -2.0, 0.95, 1.05)


func play_footstep(surface: String, stance: String = "walk") -> void:
	# V22: Replace high-pitched metallic "ting" footstep on rails/metal with grounded muted step
	var is_metal: bool = (surface == "metal")
	var surf: String = "concrete" if is_metal else (surface if FOOTSTEP_COUNTS.has(surface) else "concrete")
	var count: int = int(FOOTSTEP_COUNTS.get(surf, 4))
	var vol: float = -6.5
	match stance:
		"crouch":
			vol = -15.0
		"sprint":
			vol = -2.5
		"land":
			vol = -1.5
		_:
			vol = -6.5
	var p_min: float = 0.84 if is_metal else 0.95
	var p_max: float = 0.94 if is_metal else 1.05
	play_variant_2d("sfx_step_%s" % surf, count, vol - (1.0 if is_metal else 0.0), p_min, p_max, 80)


func play_bullet_impact_3d(surface: String, world_pos: Vector3) -> void:
	match surface:
		"metal":
			# V22: Replace sharp metallic "ting ting" ricochet with heavy dull impact thud
			play_variant_3d("sfx_impact_concrete", 2, world_pos, -5.0, 0.78, 0.90, 5.5, 30)
		"glass":
			play_sfx_3d("sfx_impact_glass", world_pos, -3.5, 0.95, 1.05, 5.5, 30)
		_:
			play_variant_3d("sfx_impact_concrete", 2, world_pos, -4.5, 0.95, 1.05, 5.5, 30)


func play_ambient(primary_id: String, primary_db: float = -14.0, secondary_id: String = "", secondary_db: float = -21.0) -> void:
	_amb_primary_id = primary_id
	_amb_primary_base_db = primary_db
	_amb_secondary_base_db = secondary_db
	if _amb_primary:
		var s1: AudioStream = streams.get(primary_id, null) as AudioStream
		if s1:
			if "loop" in s1:
				s1.set("loop", true)
			_amb_primary.volume_db = -80.0 if _amb_scale <= 0.005 else (primary_db + linear_to_db(_amb_scale))
			if _amb_primary.stream != s1 or not _amb_primary.playing:
				_amb_primary.stream = s1
				_amb_primary.play()
		else:
			_amb_primary.stop()

	_amb_secondary_id = secondary_id
	if _amb_secondary:
		if secondary_id.is_empty():
			_amb_secondary.stop()
		else:
			var s2: AudioStream = streams.get(secondary_id, null) as AudioStream
			if s2:
				if "loop" in s2:
					s2.set("loop", true)
				_amb_secondary.volume_db = -80.0 if _amb_scale <= 0.005 else (secondary_db + linear_to_db(_amb_scale))
				if _amb_secondary.stream != s2 or not _amb_secondary.playing:
					_amb_secondary.stream = s2
					_amb_secondary.play()
			else:
				_amb_secondary.stop()


func stop_ambient() -> void:
	_amb_primary_id = ""
	_amb_secondary_id = ""
	if _amb_primary:
		_amb_primary.stop()
	if _amb_secondary:
		_amb_secondary.stop()


func _on_amb_primary_finished() -> void:
	if not _amb_primary_id.is_empty() and _amb_primary and _amb_primary.stream:
		_amb_primary.play()


func _on_amb_secondary_finished() -> void:
	if not _amb_secondary_id.is_empty() and _amb_secondary and _amb_secondary.stream:
		_amb_secondary.play()


static func classify_surface(collider: Object) -> String:
	if collider == null:
		return "concrete"
	if collider is Node:
		var node := collider as Node
		if node.has_meta("surface_type"):
			return str(node.get_meta("surface_type"))
		var n: String = node.name.to_lower()
		var p: String = node.get_parent().name.to_lower() if node.get_parent() else ""
		var combined: String = n + " " + p
		if "glass" in combined or "window" in combined:
			return "glass"
		if "terrain" in combined or "dirt" in combined or "grass" in combined or "ground" in combined:
			return "dirt"
		if "metal" in combined or "steel" in combined or "vehicle" in combined or "rail" in combined or "door" in combined or "container" in combined or "target" in combined or "generator" in combined or "workbench" in combined or "rack" in combined or "catwalk" in combined or "gate" in combined:
			return "metal"
		if "wood" in combined or "counter" in combined or "radiodesk" in combined or "plank" in combined:
			return "wood"
	return "concrete"


func _find_or_create_death_lpf(bus_idx: int, create_if_missing: bool) -> int:
	if bus_idx < 0:
		return -1
	if _death_lpf_idx >= 0 and _death_lpf_idx < AudioServer.get_bus_effect_count(bus_idx):
		var existing := AudioServer.get_bus_effect(bus_idx, _death_lpf_idx)
		if existing is AudioEffectLowPassFilter:
			_death_lpf_effect = existing as AudioEffectLowPassFilter
			return _death_lpf_idx
	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		var eff := AudioServer.get_bus_effect(bus_idx, i)
		if eff is AudioEffectLowPassFilter:
			_death_lpf_effect = eff as AudioEffectLowPassFilter
			_death_lpf_idx = i
			return i
	if not create_if_missing:
		return -1
	var lpf := AudioEffectLowPassFilter.new()
	lpf.cutoff_hz = 18000.0
	lpf.resonance = 0.55
	AudioServer.add_bus_effect(bus_idx, lpf)
	_death_lpf_idx = AudioServer.get_bus_effect_count(bus_idx) - 1
	_death_lpf_effect = lpf
	return _death_lpf_idx


func set_death_muffle(enabled: bool, duration: float = 1.6) -> void:
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx < 0:
		return
	if _death_muffle_tween and _death_muffle_tween.is_valid():
		_death_muffle_tween.kill()
		_death_muffle_tween = null

	if enabled:
		if not _death_muffle_active:
			_death_base_master_db = AudioServer.get_bus_volume_db(bus_idx)
		_death_muffle_active = true
		var idx: int = _find_or_create_death_lpf(bus_idx, true)
		if idx < 0 or _death_lpf_effect == null:
			return
		_death_lpf_effect.cutoff_hz = 18000.0
		_death_lpf_effect.resonance = 0.55
		AudioServer.set_bus_effect_enabled(bus_idx, idx, true)
		var dur: float = maxf(0.05, duration)
		var target_db: float = _death_base_master_db - 4.5
		if is_inside_tree():
			_death_muffle_tween = create_tween()
			_death_muffle_tween.set_parallel(true)
			_death_muffle_tween.tween_property(_death_lpf_effect, "cutoff_hz", 380.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_death_muffle_tween.tween_method(func(v: float) -> void:
				AudioServer.set_bus_volume_db(bus_idx, v)
			, AudioServer.get_bus_volume_db(bus_idx), target_db, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			_death_lpf_effect.cutoff_hz = 380.0
			AudioServer.set_bus_volume_db(bus_idx, target_db)
	else:
		var idx: int = _find_or_create_death_lpf(bus_idx, false)
		if idx >= 0:
			if _death_lpf_effect:
				_death_lpf_effect.cutoff_hz = 20500.0
			AudioServer.set_bus_effect_enabled(bus_idx, idx, false)
		if _death_muffle_active:
			AudioServer.set_bus_volume_db(bus_idx, _death_base_master_db)
		_death_muffle_active = false


# ==============================================================================
# PHASE 16.5 — 42 SPATIAL BOT VOICE LINES (SHUFFLE-BAG) + LOBBY HIDEOUT BGM
# ==============================================================================
var voice_streams: Dictionary = {}       # clip_id -> AudioStream
var voice_meta: Dictionary = {}          # clip_id -> Dictionary
var voice_categories: Dictionary = {}    # "faction:category" -> Array[Dictionary]
var voice_chat_pairs: Array = []         # Array[Dictionary] (6 pairs = 12 clips)
var voice_cooldowns_sec: Dictionary = {
	"spot": 8.0, "alert": 7.0, "search": 10.0, "combat": 6.0,
	"taunt": 12.0, "flank": 9.0, "heal": 10.0, "reload": 6.0,
	"kill": 5.0, "chatter_pair": 20.0
}
var _voice_shuffle_bags: Dictionary = {} # key -> Array[String] (clip_ids)
var _chat_pair_bag: Array = []           # Array[int] (indices into voice_chat_pairs)
var _combat_shout_times_ms: Array[int] = []
var _last_cat_voice_ms: Dictionary = {}

var _lobby_bgm_player: AudioStreamPlayer = null
var _lobby_bgm_stream: AudioStream = null
var _lobby_bgm_tween: Tween = null
var _lobby_bgm_base_db: float = -7.0
var _lobby_music_scale: float = 0.85
var _lobby_bgm_fading_out: bool = false


func _load_bot_voicelines() -> void:
	voice_streams.clear()
	voice_meta.clear()
	voice_categories.clear()
	voice_chat_pairs.clear()
	_voice_shuffle_bags.clear()
	_chat_pair_bag.clear()
	if not FileAccess.file_exists(VOICE_MANIFEST_PATH):
		return
	var raw_txt: String = FileAccess.get_file_as_string(VOICE_MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(raw_txt)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed as Dictionary
	if data.get("cooldowns_sec") is Dictionary:
		for ck in (data["cooldowns_sec"] as Dictionary).keys():
			voice_cooldowns_sec[str(ck)] = float(data["cooldowns_sec"][ck])

	var voices_dict: Dictionary = data.get("voices", {}) as Dictionary
	for fac_key in voices_dict.keys():
		var fac: String = str(fac_key)
		var cat_dict: Dictionary = voices_dict[fac_key] as Dictionary
		for cat_key in cat_dict.keys():
			var cat: String = str(cat_key)
			var arr: Array = cat_dict[cat_key] as Array
			var bag_key: String = "%s:%s" % [fac, cat]
			var items_out: Array = []
			for entry in arr:
				if not (entry is Dictionary):
					continue
				var ed: Dictionary = entry as Dictionary
				var cid: String = str(ed.get("id", ""))
				var cpath: String = str(ed.get("path", ""))
				if cid == "" or cpath == "":
					continue
				var st: AudioStream = _load_ogg_stream(cpath, false)
				if st != null:
					voice_streams[cid] = st
				var meta_copy: Dictionary = ed.duplicate()
				meta_copy["faction"] = fac
				meta_copy["category"] = cat
				voice_meta[cid] = meta_copy
				items_out.append(meta_copy)
			voice_categories[bag_key] = items_out

	var pairs_arr: Array = data.get("chat_pairs", []) as Array
	for p_item in pairs_arr:
		if not (p_item is Dictionary):
			continue
		var pd: Dictionary = (p_item as Dictionary).duplicate(true)
		for role_k in ["opener", "reply"]:
			if pd.get(role_k) is Dictionary:
				var rd: Dictionary = pd[role_k] as Dictionary
				var cid: String = str(rd.get("id", ""))
				var cpath: String = str(rd.get("path", ""))
				var st: AudioStream = _load_ogg_stream(cpath, false)
				if st != null:
					voice_streams[cid] = st
				rd["faction"] = str(pd.get("faction", "scav"))
				rd["category"] = "chat_pairs"
				voice_meta[cid] = rd
		voice_chat_pairs.append(pd)
	print("[SabronisAudio] Loaded %d/42 bot voice clips (%d chat pairs)." % [voice_streams.size(), voice_chat_pairs.size()])


func _load_ogg_stream(res_path: String, enable_loop: bool) -> AudioStream:
	var st: AudioStream = null
	if ResourceLoader.exists(res_path):
		st = load(res_path) as AudioStream
	if st == null and FileAccess.file_exists(res_path):
		var abs_p: String = ProjectSettings.globalize_path(res_path)
		st = AudioStreamOggVorbis.load_from_file(abs_p)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = enable_loop
	return st


func _setup_lobby_bgm() -> void:
	if _lobby_bgm_player == null:
		_lobby_bgm_player = AudioStreamPlayer.new()
		_lobby_bgm_player.name = "LobbyBGMPlayer"
		add_child(_lobby_bgm_player)
	_lobby_bgm_stream = _load_ogg_stream(LOBBY_BGM_PATH, true)
	if _lobby_bgm_stream != null:
		_lobby_bgm_player.stream = _lobby_bgm_stream


func _get_lobby_bgm_target_db() -> float:
	if _lobby_music_scale <= 0.005:
		return -80.0
	return _lobby_bgm_base_db + linear_to_db(_lobby_music_scale)


func is_lobby_bgm_playing() -> bool:
	return _lobby_bgm_player != null and _lobby_bgm_player.playing and not _lobby_bgm_fading_out


func get_lobby_bgm_stream() -> AudioStream:
	return _lobby_bgm_stream


func play_lobby_bgm(fade_sec: float = 1.2) -> void:
	if _lobby_bgm_player == null or _lobby_bgm_stream == null:
		_setup_lobby_bgm()
	if _lobby_bgm_player == null or _lobby_bgm_stream == null:
		return
	var target_db: float = _get_lobby_bgm_target_db()
	# Never restart from 0 when already playing in Main Menu <-> Hideout or Viktor/Stash tabs
	if _lobby_bgm_player.playing and not _lobby_bgm_fading_out:
		_lobby_bgm_player.volume_db = target_db
		return
	_lobby_bgm_fading_out = false
	if _lobby_bgm_tween and _lobby_bgm_tween.is_valid():
		_lobby_bgm_tween.kill()
	if not _lobby_bgm_player.playing:
		_lobby_bgm_player.stream = _lobby_bgm_stream
		_lobby_bgm_player.volume_db = -42.0
		_lobby_bgm_player.play()
	if fade_sec <= 0.05:
		_lobby_bgm_player.volume_db = target_db
		return
	_lobby_bgm_tween = create_tween()
	_lobby_bgm_tween.tween_property(_lobby_bgm_player, "volume_db", target_db, fade_sec)


func stop_lobby_bgm(fade_sec: float = 1.0) -> void:
	if _lobby_bgm_player == null or not _lobby_bgm_player.playing:
		_lobby_bgm_fading_out = false
		return
	_lobby_bgm_fading_out = true
	if _lobby_bgm_tween and _lobby_bgm_tween.is_valid():
		_lobby_bgm_tween.kill()
	if fade_sec <= 0.05:
		_lobby_bgm_player.stop()
		_lobby_bgm_fading_out = false
		return
	_lobby_bgm_tween = create_tween()
	_lobby_bgm_tween.tween_property(_lobby_bgm_player, "volume_db", -46.0, fade_sec)
	_lobby_bgm_tween.tween_callback(func() -> void:
		if _lobby_bgm_player and _lobby_bgm_fading_out:
			_lobby_bgm_player.stop()
		_lobby_bgm_fading_out = false
	)


func get_voice_stream(clip_id: String) -> AudioStream:
	return voice_streams.get(clip_id, null) as AudioStream


func pick_voice_clip(faction: String, category: String, preferred_id: String = "") -> Dictionary:
	var bag_key: String = "%s:%s" % [faction, category]
	var items: Array = voice_categories.get(bag_key, []) as Array
	if items.is_empty():
		return {}
	var bag: Array = _voice_shuffle_bags.get(bag_key, []) as Array
	if bag.is_empty():
		for it in items:
			bag.append(str((it as Dictionary).get("id", "")))
		bag.shuffle()
	var chosen_id: String = ""
	if preferred_id != "":
		var p_idx: int = bag.find(preferred_id)
		if p_idx >= 0:
			chosen_id = str(bag[p_idx])
			bag.remove_at(p_idx)
	if chosen_id == "":
		chosen_id = str(bag.pop_back())
	_voice_shuffle_bags[bag_key] = bag
	return voice_meta.get(chosen_id, {}) as Dictionary


func pick_chat_pair() -> Dictionary:
	if voice_chat_pairs.is_empty():
		return {}
	if _chat_pair_bag.is_empty():
		for i in range(voice_chat_pairs.size()):
			_chat_pair_bag.append(i)
		_chat_pair_bag.shuffle()
	var idx: int = int(_chat_pair_bag.pop_back())
	return voice_chat_pairs[idx] as Dictionary


func allow_bot_voice(category: String, is_combat_shout: bool = true) -> bool:
	var now_ms: int = Time.get_ticks_msec()
	if is_combat_shout:
		# Global limiter: max 2 simultaneous combat shouts within 1.5s
		var kept: Array[int] = []
		for t_ms in _combat_shout_times_ms:
			if now_ms - t_ms < 1500:
				kept.append(t_ms)
		_combat_shout_times_ms = kept
		if _combat_shout_times_ms.size() >= 2:
			return false
		_combat_shout_times_ms.append(now_ms)
	_last_cat_voice_ms[category] = now_ms
	return true


func notify_bot_voice_played(faction: String, category: String, clip_meta: Dictionary, world_pos: Vector3) -> void:
	if category in ["spot", "combat", "flank", "taunt"]:
		emit_sound_radar(world_pos, "footstep", 0.92, 30.0)
	var sub_txt: String = str(clip_meta.get("subtitle", ""))
	var dur: float = float(clip_meta.get("duration_sec", 2.5))
	if sub_txt == "":
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null or cam.global_position.distance_to(world_pos) <= 28.0:
		var tag: String = "[PMC]" if faction == "pmc" else "[SCAV]"
		bot_subtitle_emitted.emit(tag, sub_txt, dur)
