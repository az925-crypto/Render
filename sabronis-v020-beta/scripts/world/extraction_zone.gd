extends Node3D
class_name SabronisExtractionZone

## Extraction Point landmark (ext_armored_van.glb + ext_radio_beacon.glb) with Area3D
## trigger and 8.0s extraction countdown (driven by DataManager rules).

@export var zone_name: String = "EVAC GATE — ARMORED VAN"
@export var zone_radius: float = 4.5
@export var landmark_glb: String = ""
@export var landmark_rot_deg: float = 0.0
@export var active_for_raid: bool = true

var _area: Area3D
var _beacon_light: OmniLight3D
var _smoke_particles: CPUParticles3D = null
var _status_lbl: Label3D
var _player_inside: Node = null
var _player_ref: Node3D = null
var _light_check_timer: float = 0.0
var _countdown: float = 0.0
var _hud: TacticalHUD = null


func _ready() -> void:
	_build_visuals_and_trigger()
	if not active_for_raid:
		set_process(false)
		return
	var cs := get_tree().current_scene
	if cs:
		_hud = cs.find_child("TacticalHUD", true, false) as TacticalHUD
		var pls := get_tree().get_nodes_in_group("player")
		if not pls.is_empty() and pls[0] is Node3D:
			_player_ref = pls[0] as Node3D


func _build_visuals_and_trigger() -> void:
	if not landmark_glb.is_empty():
		var lm_path: String = DataManager.get_glb_path(landmark_glb) if DataManager else ""
		if lm_path.is_empty():
			lm_path = "res://assets/environment/landmarks/%s" % landmark_glb
		var lm_packed: PackedScene = load(lm_path)
		if lm_packed:
			var lm := lm_packed.instantiate() as Node3D
			lm.rotation_degrees = Vector3(0.0, landmark_rot_deg, 0.0)
			add_child(lm)
			var is_vehicle_lm: bool = landmark_glb.contains("van") or landmark_glb.contains("veh") or landmark_glb.contains("truck")
			SabronisMeshOptimizer.optimize_static_prop(lm, "ext_lm:" + landmark_glb, 155.0, is_vehicle_lm)
	else:
		var van_packed: PackedScene = load("res://assets/environment/landmarks/ext_armored_van.glb")
		if van_packed:
			var van := van_packed.instantiate() as Node3D
			van.position = Vector3(-1.8, 0.0, 0.0)
			van.rotation_degrees = Vector3(0.0, 28.0, 0.0)
			add_child(van)
			SabronisMeshOptimizer.optimize_static_prop(van, "ext_lm:ext_armored_van.glb", 155.0, true)

		var beacon_packed: PackedScene = load("res://assets/environment/landmarks/ext_radio_beacon.glb")
		if beacon_packed:
			var beacon := beacon_packed.instantiate() as Node3D
			beacon.position = Vector3(2.2, 0.0, -1.2)
			add_child(beacon)
			SabronisMeshOptimizer.optimize_static_prop(beacon, "ext_lm:ext_radio_beacon.glb", 155.0, false)

	_beacon_light = OmniLight3D.new()
	_beacon_light.light_color = Color(0.28, 0.95, 0.42) if active_for_raid else Color(0.75, 0.55, 0.25)
	_beacon_light.light_energy = 2.6 if active_for_raid else 0.9
	_beacon_light.omni_range = 10.0 if active_for_raid else 5.0
	_beacon_light.position = Vector3(0.0, 3.0, 0.0)
	_beacon_light.visible = false
	add_child(_beacon_light)

	if active_for_raid:
		var beam := MeshInstance3D.new()
		var bmesh := CylinderMesh.new()
		bmesh.top_radius = 0.16
		bmesh.bottom_radius = 0.55
		bmesh.height = 32.0
		beam.mesh = bmesh
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.albedo_color = Color(0.24, 0.95, 0.42, 0.14)
		beam.material_override = bmat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position = Vector3(0.0, 16.0, 0.0)
		add_child(beam)

		# Tactical Green Smoke Beacon (#3CC67A) using vfx_smoke_puff.png
		var smoke := CPUParticles3D.new()
		smoke.name = "ExtractionGreenSmoke"
		smoke.amount = 14
		smoke.lifetime = 2.8
		smoke.preprocess = 1.5
		smoke.explosiveness = 0.0
		smoke.randomness = 0.35
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 0.45
		smoke.direction = Vector3(0.0, 1.0, 0.0)
		smoke.spread = 14.0
		smoke.gravity = Vector3(0.0, 1.6, 0.0)
		smoke.initial_velocity_min = 2.6
		smoke.initial_velocity_max = 4.2
		smoke.scale_amount_min = 1.2
		smoke.scale_amount_max = 3.4
		var grad := Gradient.new()
		grad.colors = PackedColorArray([
			Color(0.235, 0.776, 0.478, 0.0),
			Color(0.235, 0.776, 0.478, 0.78),
			Color(0.235, 0.776, 0.478, 0.45),
			Color(0.235, 0.776, 0.478, 0.0)
		])
		grad.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
		smoke.color_ramp = grad
		var sm_quad := QuadMesh.new()
		sm_quad.size = Vector2(1.0, 1.0)
		if SabronisVFX:
			sm_quad.material = SabronisVFX.get_extraction_smoke_material()
		smoke.mesh = sm_quad
		smoke.position = Vector3(0.0, 0.4, 0.0)
		smoke.visibility_range_end = 150.0
		add_child(smoke)
		_smoke_particles = smoke

	_status_lbl = Label3D.new()
	if active_for_raid:
		_status_lbl.text = "EXTRACTION POINT [ACTIVE]\n%s\nMasuk zona untuk Extract" % zone_name
		_status_lbl.modulate = Color(0.45, 0.98, 0.52)
	else:
		_status_lbl.text = "EXTRACTION [%s]\nLOCKED (Spawn Side)" % zone_name
		_status_lbl.modulate = Color(0.72, 0.65, 0.48)
	_status_lbl.position = Vector3(0.0, 4.0, 0.0)
	_status_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_lbl.pixel_size = 0.0065
	_status_lbl.font_size = 34
	_status_lbl.outline_size = 6
	_status_lbl.visibility_range_end = 55.0
	add_child(_status_lbl)

	# Visual floor marker ring
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = zone_radius
	cyl.bottom_radius = zone_radius
	cyl.height = 0.04
	pad.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.85, 0.35, 0.35) if active_for_raid else Color(0.55, 0.45, 0.25, 0.16)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.72, 0.30) if active_for_raid else Color(0.4, 0.3, 0.15)
	mat.emission_energy_multiplier = 0.65 if active_for_raid else 0.2
	pad.material_override = mat
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.position = Vector3(0.0, 0.03, 0.0)
	add_child(pad)

	if not active_for_raid:
		return

	_area = Area3D.new()
	_area.name = "ExtractTrigger"
	_area.collision_layer = 0
	_area.collision_mask = 1
	_area.monitoring = true
	var col := CollisionShape3D.new()
	var scyl := CylinderShape3D.new()
	scyl.radius = zone_radius
	scyl.height = 3.5
	col.shape = scyl
	col.position = Vector3(0.0, 1.5, 0.0)
	_area.add_child(col)
	add_child(_area)

	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body and body.is_in_group("player"):
		_player_inside = body
		var dur: float = GameState.extraction_countdown_sec if GameState else 8.0
		if GameState and GameState.session_mode == "firing_range":
			dur = 3.0
		_countdown = dur
		if not _hud and get_tree().current_scene:
			_hud = get_tree().current_scene.find_child("TacticalHUD", true, false) as TacticalHUD


func _on_body_exited(body: Node3D) -> void:
	if body == _player_inside:
		_player_inside = null
		_countdown = 0.0
		if _hud:
			_hud.show_extraction_countdown(false, 0.0)


func _process(delta: float) -> void:
	if _beacon_light:
		_light_check_timer -= delta
		if _light_check_timer <= 0.0:
			_light_check_timer = 0.35
			if not is_instance_valid(_player_ref):
				var pls := get_tree().get_nodes_in_group("player")
				if not pls.is_empty() and pls[0] is Node3D:
					_player_ref = pls[0] as Node3D
			var dist_sq: float = global_position.distance_squared_to(_player_ref.global_position) if is_instance_valid(_player_ref) else 1e9
			var near_p: bool = active_for_raid and dist_sq <= 1600.0
			_beacon_light.visible = near_p
			if is_instance_valid(_smoke_particles):
				var want_emit: bool = active_for_raid and dist_sq <= 25600.0
				if _smoke_particles.emitting != want_emit:
					_smoke_particles.emitting = want_emit
		if _beacon_light.visible:
			_beacon_light.light_energy = 2.0 + 1.0 * sin(Time.get_ticks_msec() * 0.005)

	if not _player_inside or (GameState and GameState.raid_ended):
		return

	_countdown -= delta
	if _hud:
		_hud.show_extraction_countdown(true, maxf(0.0, _countdown))

	if _countdown <= 0.0:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_extract_success", -1.0, 0.98, 1.02)
		if _hud:
			_hud.show_extraction_countdown(false, 0.0)
		if GameState:
			var summary: Dictionary = GameState.complete_extraction()
			if _player_inside is PlayerController:
				var p := _player_inside as PlayerController
				p.set_firing(false)
				p.set_ads(false)
				p.reset_touch_ids()
				p.external_ui_open = true
				if p.has_method("cancel_medical_action"):
					p.cancel_medical_action(true)
				if p.has_method("cancel_inspect_action"):
					p.cancel_inspect_action()
			if _hud:
				if _hud.has_method("play_extraction_sequence"):
					_hud.play_extraction_sequence(summary)
				else:
					_hud.show_raid_summary(summary)
		_player_inside = null
