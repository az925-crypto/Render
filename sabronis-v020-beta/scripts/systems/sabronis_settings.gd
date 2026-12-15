extends Node

## Persistent Game Settings Manager (Audio, Controls, Graphics, HUD Layout).
## Persists to user://settings.cfg (ConfigFile) and applies changes live in real-time
## across novigrad_map.tscn, base_hideout.tscn, and test_firing_range.tscn.

signal settings_changed
signal hud_layout_changed

const SETTINGS_CFG_PATH := "user://settings.cfg"
const LEGACY_JSON_PATH := "user://sabronis_settings.json"
const GRAPHICS_SCHEMA_VERSION := 4

const DEFAULTS := {
	"graphics_schema_version": GRAPHICS_SCHEMA_VERSION,
	"master_volume": 1.0,
	"sfx_volume": 1.0,
	"ambient_volume": 1.0,
	"lobby_music_volume": 0.85,
	"muted": false,
	"touch_sensitivity": 1.0,
	"ads_sensitivity_mult": 0.75,
	"fov": 75.0,
	"invert_y": false,
	"ads_hold_mode": false,
	"auto_sprint": true,
	"graphics_quality": "medium",
	"render_scale": 0.75,
	"shadow_quality": "off",
	"shadows_enabled": false,
	"aa_mode": "off",
	"bloom_enabled": false,
	"render_distance": "medium",
	"fog_enabled": true,
	"decal_limit": 30,
	"max_fps": 60,
	"tonemap_style": "agx",
	"bounce_light_enabled": true,
	"contact_shadows_enabled": true,
	"mesh_lod_bias": 4.0,
	"low_res_viewport": false,
	"show_fps": true,
	"headbob_enabled": true,
	"damage_vignette_enabled": true,
	"hud_layout": {}
}

# Tactical Novigrad overcast sky & horizon-matched fog palette (cool slate, zero purple/pink)
const NOVIGRAD_HORIZON_FOG_COLOR := Color(0.490196, 0.541176, 0.580392, 1.0) # #7D8A94
const NOVIGRAD_AMBIENT_COLOR := Color(0.486275, 0.552941, 0.607843, 1.0)     # #7C8D9B
const NOVIGRAD_SUN_COLOR := Color(0.955, 0.918, 0.865, 1.0)                 # Warm tactical daylight
const NOVIGRAD_BOUNCE_COLOR := Color(0.58, 0.54, 0.48, 1.0)                 # Fake GI ground bounce

var master_volume: float = 1.0
var sfx_volume: float = 1.0
var ambient_volume: float = 1.0
var lobby_music_volume: float = 0.85
var muted: bool = false

var touch_sensitivity: float = 1.0
var ads_sensitivity_mult: float = 0.75
var fov: float = 75.0
var invert_y: bool = false
var ads_hold_mode: bool = false
var auto_sprint: bool = true

var graphics_quality: String = "medium" # "low" | "medium" | "high" | "custom"
var render_scale: float = 0.75
var shadow_quality: String = "off" # "off" | "low" | "high"
var shadows_enabled: bool = false
var aa_mode: String = "off" # "off" | "fxaa" | "msaa2x"
var bloom_enabled: bool = false
var render_distance: String = "medium" # "near" | "medium" | "far"
var fog_enabled: bool = true
var decal_limit: int = 30
var max_fps: int = 60
var tonemap_style: String = "agx" # "agx" | "reinhardt"
var bounce_light_enabled: bool = true
var contact_shadows_enabled: bool = true
var mesh_lod_bias: float = 4.0
var low_res_viewport: bool = false

var show_fps: bool = true
var headbob_enabled: bool = true
var damage_vignette_enabled: bool = true
var hud_layout: Dictionary = {}

var _last_shadow_atlas_size: int = -1


func _ready() -> void:
	load_settings()
	call_deferred("apply_all")


func load_settings() -> void:
	_apply_dict(DEFAULTS)
	var loaded_from_cfg: bool = false
	var schema_v: int = 1

	var cfg := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS_CFG_PATH) and cfg.load(SETTINGS_CFG_PATH) == OK:
		var d: Dictionary = {}
		schema_v = int(cfg.get_value("meta", "graphics_schema_version", 1))
		for sec in ["audio", "controls", "graphics", "hud"]:
			if cfg.has_section(sec):
				for k in cfg.get_section_keys(sec):
					d[k] = cfg.get_value(sec, k)
		_apply_dict(d)
		loaded_from_cfg = true
	elif FileAccess.file_exists(LEGACY_JSON_PATH):
		var raw: String = FileAccess.get_file_as_string(LEGACY_JSON_PATH)
		if not raw.strip_edges().is_empty():
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				var jd := parsed as Dictionary
				schema_v = int(jd.get("graphics_schema_version", 1))
				_apply_dict(jd)

	if not loaded_from_cfg or schema_v < GRAPHICS_SCHEMA_VERSION:
		var target_preset: String = graphics_quality if graphics_quality in ["ultra_low", "low", "medium", "high"] else "medium"
		_set_preset_fields(target_preset)
		show_fps = true
		save_settings()
	elif graphics_quality in ["ultra_low", "low", "medium", "high"]:
		_set_preset_fields(graphics_quality)


func _apply_dict(d: Dictionary) -> void:
	master_volume = clampf(float(d.get("master_volume", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(d.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	ambient_volume = clampf(float(d.get("ambient_volume", ambient_volume)), 0.0, 1.0)
	lobby_music_volume = clampf(float(d.get("lobby_music_volume", lobby_music_volume)), 0.0, 1.0)
	muted = bool(d.get("muted", muted))

	touch_sensitivity = clampf(float(d.get("touch_sensitivity", touch_sensitivity)), 0.35, 2.5)
	ads_sensitivity_mult = clampf(float(d.get("ads_sensitivity_mult", ads_sensitivity_mult)), 0.30, 1.5)
	fov = clampf(float(d.get("fov", fov)), 65.0, 95.0)
	invert_y = bool(d.get("invert_y", invert_y))
	ads_hold_mode = bool(d.get("ads_hold_mode", ads_hold_mode))
	auto_sprint = bool(d.get("auto_sprint", auto_sprint))

	var q: String = str(d.get("graphics_quality", graphics_quality)).to_lower()
	if q == "ultra":
		q = "high"
	graphics_quality = q if q in ["ultra_low", "low", "medium", "high", "custom"] else "medium"
	render_scale = clampf(float(d.get("render_scale", render_scale)), 0.50, 1.0)
	if d.has("shadow_quality"):
		var sq: String = str(d.get("shadow_quality", shadow_quality)).to_lower()
		shadow_quality = sq if sq in ["off", "low", "high"] else "low"
		shadows_enabled = (shadow_quality != "off")
	else:
		shadows_enabled = bool(d.get("shadows_enabled", shadows_enabled))
		shadow_quality = "low" if shadows_enabled else "off"
	var aa: String = str(d.get("aa_mode", aa_mode)).to_lower()
	aa_mode = aa if aa in ["off", "fxaa", "msaa2x"] else "off"
	bloom_enabled = bool(d.get("bloom_enabled", bloom_enabled))
	var rd: String = str(d.get("render_distance", render_distance)).to_lower()
	if rd == "ultra":
		rd = "far"
	render_distance = rd if rd in ["near", "medium", "far"] else "medium"
	fog_enabled = bool(d.get("fog_enabled", fog_enabled))
	decal_limit = clampi(int(d.get("decal_limit", decal_limit)), 10, 60)
	var fps_val: int = int(d.get("max_fps", max_fps))
	max_fps = fps_val if fps_val in [30, 60, 0] else 60
	var tm: String = str(d.get("tonemap_style", tonemap_style)).to_lower()
	tonemap_style = tm if tm in ["agx", "reinhardt"] else "agx"
	bounce_light_enabled = bool(d.get("bounce_light_enabled", bounce_light_enabled))
	contact_shadows_enabled = bool(d.get("contact_shadows_enabled", contact_shadows_enabled))
	mesh_lod_bias = clampf(float(d.get("mesh_lod_bias", mesh_lod_bias)), 1.0, 10.0)
	low_res_viewport = bool(d.get("low_res_viewport", low_res_viewport))

	show_fps = bool(d.get("show_fps", show_fps))
	headbob_enabled = bool(d.get("headbob_enabled", headbob_enabled))
	damage_vignette_enabled = bool(d.get("damage_vignette_enabled", damage_vignette_enabled))

	var hl: Variant = d.get("hud_layout", hud_layout)
	if hl is Dictionary:
		hud_layout = (hl as Dictionary).duplicate(true)


func to_dict() -> Dictionary:
	return {
		"graphics_schema_version": GRAPHICS_SCHEMA_VERSION,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"ambient_volume": ambient_volume,
		"lobby_music_volume": lobby_music_volume,
		"muted": muted,
		"touch_sensitivity": touch_sensitivity,
		"ads_sensitivity_mult": ads_sensitivity_mult,
		"fov": fov,
		"invert_y": invert_y,
		"ads_hold_mode": ads_hold_mode,
		"auto_sprint": auto_sprint,
		"graphics_quality": graphics_quality,
		"render_scale": render_scale,
		"shadow_quality": shadow_quality,
		"shadows_enabled": shadows_enabled,
		"aa_mode": aa_mode,
		"bloom_enabled": bloom_enabled,
		"render_distance": render_distance,
		"fog_enabled": fog_enabled,
		"decal_limit": decal_limit,
		"max_fps": max_fps,
		"tonemap_style": tonemap_style,
		"bounce_light_enabled": bounce_light_enabled,
		"contact_shadows_enabled": contact_shadows_enabled,
		"mesh_lod_bias": mesh_lod_bias,
		"low_res_viewport": low_res_viewport,
		"show_fps": show_fps,
		"headbob_enabled": headbob_enabled,
		"damage_vignette_enabled": damage_vignette_enabled,
		"hud_layout": hud_layout.duplicate(true)
	}


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "graphics_schema_version", GRAPHICS_SCHEMA_VERSION)

	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "ambient_volume", ambient_volume)
	cfg.set_value("audio", "lobby_music_volume", lobby_music_volume)
	cfg.set_value("audio", "muted", muted)

	cfg.set_value("controls", "touch_sensitivity", touch_sensitivity)
	cfg.set_value("controls", "ads_sensitivity_mult", ads_sensitivity_mult)
	cfg.set_value("controls", "fov", fov)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("controls", "ads_hold_mode", ads_hold_mode)
	cfg.set_value("controls", "auto_sprint", auto_sprint)

	cfg.set_value("graphics", "graphics_quality", graphics_quality)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "shadow_quality", shadow_quality)
	cfg.set_value("graphics", "shadows_enabled", shadows_enabled)
	cfg.set_value("graphics", "aa_mode", aa_mode)
	cfg.set_value("graphics", "bloom_enabled", bloom_enabled)
	cfg.set_value("graphics", "render_distance", render_distance)
	cfg.set_value("graphics", "fog_enabled", fog_enabled)
	cfg.set_value("graphics", "decal_limit", decal_limit)
	cfg.set_value("graphics", "max_fps", max_fps)
	cfg.set_value("graphics", "tonemap_style", tonemap_style)
	cfg.set_value("graphics", "bounce_light_enabled", bounce_light_enabled)
	cfg.set_value("graphics", "contact_shadows_enabled", contact_shadows_enabled)
	cfg.set_value("graphics", "mesh_lod_bias", mesh_lod_bias)
	cfg.set_value("graphics", "low_res_viewport", low_res_viewport)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("graphics", "headbob_enabled", headbob_enabled)
	cfg.set_value("graphics", "damage_vignette_enabled", damage_vignette_enabled)

	cfg.set_value("hud", "hud_layout", hud_layout.duplicate(true))
	cfg.save(SETTINGS_CFG_PATH)

	var f := FileAccess.open(LEGACY_JSON_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict(), "\t"))
		f.close()


func set_setting(key: String, value: Variant, save_now: bool = true) -> void:
	var d := to_dict()
	d[key] = value
	if key == "shadow_quality":
		d["shadows_enabled"] = (str(value).to_lower() != "off")
	elif key == "shadows_enabled":
		d["shadow_quality"] = "low" if bool(value) else "off"
	if key in ["render_scale", "shadow_quality", "shadows_enabled", "aa_mode", "bloom_enabled", "render_distance", "fog_enabled", "decal_limit", "tonemap_style", "bounce_light_enabled", "contact_shadows_enabled", "mesh_lod_bias", "low_res_viewport"]:
		d["graphics_quality"] = "custom"
	_apply_dict(d)
	apply_all()
	if save_now:
		save_settings()


func _set_preset_fields(preset: String) -> void:
	match preset.to_lower():
		"ultra_low", "potato":
			graphics_quality = "ultra_low"
			render_scale = 0.55
			shadow_quality = "off"
			shadows_enabled = false
			aa_mode = "off"
			bloom_enabled = false
			render_distance = "near"
			fog_enabled = true
			decal_limit = 10
			tonemap_style = "agx"
			bounce_light_enabled = false
			contact_shadows_enabled = false
			mesh_lod_bias = 8.0
			low_res_viewport = true
		"low":
			graphics_quality = "low"
			render_scale = 0.65
			shadow_quality = "off"
			shadows_enabled = false
			aa_mode = "off"
			bloom_enabled = false
			render_distance = "near"
			fog_enabled = true
			decal_limit = 15
			tonemap_style = "agx"
			bounce_light_enabled = false
			contact_shadows_enabled = true
			mesh_lod_bias = 6.0
			low_res_viewport = false
		"high", "ultra":
			graphics_quality = "high"
			render_scale = 0.95
			shadow_quality = "high"
			shadows_enabled = true
			aa_mode = "msaa2x"
			bloom_enabled = true
			render_distance = "far"
			fog_enabled = true
			decal_limit = 50
			tonemap_style = "agx"
			bounce_light_enabled = true
			contact_shadows_enabled = false
			mesh_lod_bias = 2.0
			low_res_viewport = false
		_:
			graphics_quality = "medium"
			render_scale = 0.75
			shadow_quality = "off"
			shadows_enabled = false
			aa_mode = "off"
			bloom_enabled = false
			render_distance = "medium"
			fog_enabled = true
			decal_limit = 30
			tonemap_style = "agx"
			bounce_light_enabled = true
			contact_shadows_enabled = true
			mesh_lod_bias = 4.0
			low_res_viewport = false


func apply_graphics_preset(preset: String) -> void:
	_set_preset_fields(preset)
	apply_to_current_scene()
	save_settings()


func apply_to_current_scene(scene_override: Node = null) -> void:
	apply_all(scene_override)


func set_hud_layout(layout: Dictionary, save_now: bool = true) -> void:
	hud_layout = layout.duplicate(true)
	hud_layout_changed.emit()
	if save_now:
		save_settings()


func reset_hud_layout() -> void:
	hud_layout.clear()
	hud_layout_changed.emit()
	save_settings()


func reset_to_defaults() -> void:
	_apply_dict(DEFAULTS)
	hud_layout.clear()
	apply_all()
	hud_layout_changed.emit()
	save_settings()


func apply_all(scene_override: Node = null) -> void:
	_apply_audio()
	_apply_graphics(scene_override)
	settings_changed.emit()


func _apply_audio() -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, muted or master_volume <= 0.005)
		if master_volume > 0.005:
			AudioServer.set_bus_volume_db(master_idx, linear_to_db(master_volume))
	if SabronisAudio and SabronisAudio.has_method("apply_volume_settings"):
		SabronisAudio.call("apply_volume_settings", sfx_volume, ambient_volume, lobby_music_volume)


func _set_directional_shadow_atlas(target_size: int) -> void:
	if _last_shadow_atlas_size == target_size:
		return
	_last_shadow_atlas_size = target_size
	RenderingServer.directional_shadow_atlas_set_size(target_size, true)


func _apply_graphics(scene_override: Node = null) -> void:
	Engine.max_fps = max_fps

	var vp: Viewport = get_viewport()
	if vp:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = render_scale
		vp.mesh_lod_threshold = mesh_lod_bias
		var root_win := get_tree().root
		if root_win:
			root_win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if low_res_viewport else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		match aa_mode:
			"fxaa":
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			"msaa2x":
				vp.msaa_3d = Viewport.MSAA_2X
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			_:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

	var vfx_mgr := get_node_or_null("/root/SabronisVFX")
	if vfx_mgr and vfx_mgr.has_method("set_decal_limit"):
		vfx_mgr.call("set_decal_limit", decal_limit)

	var cs: Node = scene_override if is_instance_valid(scene_override) else get_tree().current_scene
	if not cs and get_tree() and get_tree().root and get_tree().root.get_child_count() > 0:
		var cand: Node = get_tree().root.get_child(get_tree().root.get_child_count() - 1)
		if cand.name in ["NovigradMap", "BaseHideout", "TestFiringRange"]:
			cs = cand
	if not cs:
		return

	# Exact Camera3D.far scaling per preset: LOW = 120m, MEDIUM = 180m, HIGH = 260m
	var target_far: float = 180.0
	match render_distance:
		"near":
			target_far = 120.0
		"far":
			target_far = 260.0
		_:
			target_far = 180.0

	var cam := cs.get_node_or_null("Player/CameraPivot/Camera3D") as Camera3D
	if not cam and vp:
		cam = vp.get_camera_3d()
	if not cam:
		cam = cs.find_child("Camera3D", true, false) as Camera3D
	if cam:
		cam.far = target_far if cs.name != "BaseHideout" else 48.0

	var we := cs.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we and we.environment:
		var env := we.environment
		env.glow_enabled = bloom_enabled
		if bloom_enabled:
			env.glow_intensity = 0.20
			env.glow_bloom = 0.03
			env.glow_hdr_threshold = 1.30
		var target_tm: Environment.ToneMapper = Environment.TONE_MAPPER_AGX if tonemap_style == "agx" else Environment.TONE_MAPPER_REINHARDT
		if cs.name == "NovigradMap":
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_color = NOVIGRAD_AMBIENT_COLOR
			env.ambient_light_energy = 0.58
			env.ambient_light_sky_contribution = 0.72
			env.tonemap_mode = target_tm
			env.tonemap_exposure = 1.05 if tonemap_style == "agx" else 1.0
			env.tonemap_white = 3.2 if tonemap_style == "agx" else 2.6
			env.adjustment_enabled = false
			env.fog_enabled = fog_enabled
			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_light_color = NOVIGRAD_HORIZON_FOG_COLOR
			env.fog_light_energy = 1.0
			env.fog_aerial_perspective = 0.65
			env.fog_sun_scatter = 0.18
			env.fog_sky_affect = 0.10
			env.fog_depth_curve = 1.15
			match render_distance:
				"near":
					env.fog_depth_begin = 36.0
					env.fog_depth_end = 115.0
				"far":
					env.fog_depth_begin = 108.0
					env.fog_depth_end = 252.0
				_:
					env.fog_depth_begin = 68.0
					env.fog_depth_end = 174.0
		elif cs.name == "TestFiringRange":
			env.fog_enabled = fog_enabled
			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_depth_begin = 40.0
			env.fog_depth_end = target_far - 5.0
		elif cs.name == "BaseHideout":
			env.fog_enabled = false
			env.tonemap_mode = target_tm
			env.tonemap_exposure = 1.04 if tonemap_style == "agx" else 1.0
			env.tonemap_white = 3.0 if tonemap_style == "agx" else 2.8
			env.adjustment_enabled = false

	if cs.name == "BaseHideout":
		var ceil_light := cs.find_child("CeilingLight_Center", true, false) as OmniLight3D
		if ceil_light:
			ceil_light.shadow_enabled = (shadows_enabled and shadow_quality == "high")
	else:
		var sun := cs.find_child("SunLight", true, false) as DirectionalLight3D
		if not sun:
			sun = cs.find_child("DirectionalLight3D", true, false) as DirectionalLight3D
		var stray_fill := cs.find_child("FillLight", true, false) as DirectionalLight3D
		if stray_fill:
			stray_fill.queue_free()
		if cs.name == "NovigradMap":
			var bounce := cs.get_node_or_null("GroundBounceLight") as DirectionalLight3D
			if bounce == null:
				bounce = DirectionalLight3D.new()
				bounce.name = "GroundBounceLight"
				bounce.rotation_degrees = Vector3(52.0, -142.0, 0.0)
				bounce.light_color = NOVIGRAD_BOUNCE_COLOR
				bounce.light_energy = 0.22
				bounce.light_specular = 0.0
				bounce.shadow_enabled = false
				cs.add_child(bounce)
			bounce.visible = bounce_light_enabled
		if sun:
			if cs.name == "NovigradMap":
				sun.light_color = NOVIGRAD_SUN_COLOR
				sun.light_energy = 1.32
			if not shadows_enabled or shadow_quality == "off":
				sun.shadow_enabled = false
			elif shadow_quality == "low":
				# MEDIUM: SHADOW_ORTHOGONAL, shadow atlas 1024, max_distance 65m, shadow_opacity 0.50
				_set_directional_shadow_atlas(1024)
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun.directional_shadow_max_distance = 65.0
				sun.directional_shadow_fade_start = 0.80
				sun.shadow_opacity = 0.50
				sun.shadow_blur = 0.45
				sun.shadow_bias = 0.025
				sun.shadow_normal_bias = 1.15
			else:
				# HIGH: SHADOW_PARALLEL_2_SPLITS, shadow size 2048, max_distance 105m, shadow_opacity 0.55
				_set_directional_shadow_atlas(2048)
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 105.0
				sun.directional_shadow_fade_start = 0.82
				sun.shadow_opacity = 0.55
				sun.shadow_blur = 0.75
				sun.shadow_bias = 0.025
				sun.shadow_normal_bias = 1.15

	if cs.name == "NovigradMap":
		var allow_tree_shadows: bool = (shadows_enabled and shadow_quality == "high")
		for batch_name in ["EnvironmentBatches", "BuildingsRoot"]:
			var batch := cs.get_node_or_null(batch_name)
			if batch:
				_apply_novigrad_vis_range(batch, allow_tree_shadows)
		var npc_root := cs.get_node_or_null("NovigradNPCs")
		if npc_root:
			var npc_cull: float = 52.0 if render_distance == "near" else (96.0 if render_distance == "far" else 72.0)
			for ch in npc_root.get_children():
				if "far_cull_distance" in ch:
					ch.set("far_cull_distance", npc_cull)


func _apply_novigrad_vis_range(node: Node, allow_tree_shadows: bool) -> void:
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		if gi.has_meta("_sab_tree_caster"):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_tree_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tier: String = str(gi.get_meta("_sab_vis_tier", ""))
		if gi.visibility_range_end > 0.0 or gi.has_meta("_sab_base_vis") or not tier.is_empty():
			if not gi.has_meta("_sab_base_vis"):
				gi.set_meta("_sab_base_vis", gi.visibility_range_end if gi.visibility_range_end > 0.0 else 175.0)
			var base_v: float = float(gi.get_meta("_sab_base_vis"))
			if tier.is_empty():
				tier = "macro"
			if tier == "grass":
				var hide_grass: bool = (graphics_quality == "low" or render_distance == "near")
				gi.visible = not hide_grass
				match render_distance:
					"near": gi.visibility_range_end = 20.0
					"far": gi.visibility_range_end = 72.0
					_: gi.visibility_range_end = 40.0
			elif tier == "clutter":
				gi.visible = true
				match render_distance:
					"near": gi.visibility_range_end = 38.0
					"far": gi.visibility_range_end = 125.0
					_: gi.visibility_range_end = 75.0
			elif tier == "prop" or tier == "vehicle":
				gi.visible = true
				match render_distance:
					"near": gi.visibility_range_end = 76.0
					"far": gi.visibility_range_end = 195.0
					_: gi.visibility_range_end = 128.0
			elif tier == "glass":
				gi.visible = true
				match render_distance:
					"near": gi.visibility_range_end = 26.0
					"far": gi.visibility_range_end = 62.0
					_: gi.visibility_range_end = 42.0
			else:
				gi.visible = true
				# Macro buildings/roads/rails stay tucked inside fog_depth_end & Camera3D.far (120m / 180m / 260m)
				if base_v < 100.0:
					var inner_mult: float = 0.65 if render_distance == "near" else (1.25 if render_distance == "far" else 0.92)
					gi.visibility_range_end = maxf(28.0, base_v * inner_mult)
				else:
					match render_distance:
						"near": gi.visibility_range_end = 116.0
						"far": gi.visibility_range_end = 254.0
						_: gi.visibility_range_end = 175.0
	for ch in node.get_children():
		_apply_novigrad_vis_range(ch, allow_tree_shadows)
