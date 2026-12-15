extends CharacterBody3D
class_name PlayerController

## Android Multi-Touch FPS Controller with anti-diagonal drift (root rotation stays ZERO),
## dynamic ADS, procedural viewmodel physics, operator stress/tremor, procedural reload,
## player condition (HP/Stamina), and InteractionRay loot/container pickup.

signal ammo_changed(current: int, capacity: int)
signal weapon_switched(weapon_id: String, stats: Dictionary)
signal target_hit(damage: float, distance: float, hit_pos: Vector3, is_headshot: bool)
signal target_killed(is_headshot: bool)
signal player_damaged(amount: float)
signal ads_changed(is_ads: bool)
signal scope_overlay_changed(active: bool, zoom_factor: float)
signal crouch_changed(is_crouching: bool)
signal prone_changed(is_prone: bool)
signal med_action_progress(active: bool, item_name: String, progress: float)
signal sprint_changed(is_sprinting: bool)
signal lean_changed(lean_dir: int)
signal condition_changed(hp: float, max_hp: float, stamina: float, max_stamina: float)
signal interactable_focused(prompt: String, has_target: bool)
signal interact_target_changed(info: Dictionary)
signal interact_feedback(message: String, ok: bool)
signal container_opened(container: SabronisLootContainer)
signal station_ui_requested(ui_name: String)
signal kia_triggered(summary: Dictionary)
signal death_cinematic_started(duration: float)
signal inspect_banner_changed(active: bool, display_name: String)
signal stim_flash_triggered()

const MAX_STEP_HEIGHT := 0.50
const STAND_COLLIDER_HEIGHT := 1.75
const CROUCH_COLLIDER_HEIGHT := 1.15
const PRONE_COLLIDER_HEIGHT := 0.62
const MIN_STEP_HEIGHT := 0.03
const LEAN_MAX_OFFSET := 0.35
const LEAN_MAX_ROLL_DEG := 12.0
const LEAN_LERP_SPEED := 10.0

@export var safe_zone_mode: bool = false
@export var walk_speed: float = 3.6
@export var crouch_speed: float = 2.1
@export var sprint_speed: float = 6.0
@export var ads_speed: float = 1.8
@export var jump_velocity: float = 5.4
@export var gravity: float = 18.0
@export var touch_sensitivity: float = 0.0042
@export var mouse_sensitivity: float = 0.0024
@export var base_fov: float = 75.0
@export var max_hp: float = 440.0
@export var max_stamina: float = 100.0

@onready var body_collider: CollisionShape3D = $CollisionShape3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var interaction_ray: RayCast3D = $CameraPivot/Camera3D/InteractionRay
@onready var loot_shape_cast: ShapeCast3D = $CameraPivot/Camera3D/LootShapeCast
@onready var viewmodel_pivot: Node3D = $CameraPivot/Camera3D/ViewmodelPivot
@onready var viewmodel_motion: SabronisViewmodelPhysics = $CameraPivot/Camera3D/ViewmodelPivot/ViewmodelMotion
@onready var weapon_assembler: WeaponAssembler = $CameraPivot/Camera3D/ViewmodelPivot/ViewmodelMotion/WeaponAssembler
@onready var operator_stress: SabronisOperatorStress = $OperatorStress

var joystick: SabronisVirtualJoystick = null
var tactical_hud: TacticalHUD = null
var gunsmith_open: bool = false
var inventory_open: bool = false
var external_ui_open: bool = false

var hp: float = 440.0
var stamina: float = 100.0

var _yaw: float = 0.0
var _pitch: float = 0.0
var joystick_touch_id: int = -1
var fire_touch_id: int = -1
var ads_touch_id: int = -1
var look_touch_id: int = -1
var _frame_look_delta: Vector2 = Vector2.ZERO
var _recoil_offset: Vector2 = Vector2.ZERO
var _cam_punch: Vector3 = Vector3.ZERO
var _step_dist_accum: float = 0.85

const LimbHealthSystemScript := preload("res://scripts/player/limb_health_system.gd")
var limb_health: LimbHealthSystemScript = null
const PlayerDeathCinematicScript := preload("res://scripts/player/player_death_cinematic.gd")
const POVHandActionControllerScript := preload("res://scripts/player/pov_hand_action_controller.gd")
var death_cinematic: PlayerDeathCinematicScript = null
var pov_hand_controller: POVHandActionControllerScript = null
var _is_dying: bool = false
var _last_hit_direction: Vector3 = Vector3.ZERO
var _inspect_active: bool = false
var _pending_kia_reason: String = ""
var _last_combat_damage_time: float = -10.0
var _fullbody_root: Node3D = null
var _fullbody_skeleton: Skeleton3D = null
var _fullbody_hide_bone_ids: PackedInt32Array = PackedInt32Array()
var _fullbody_anim: AnimationPlayer = null
var _fullbody_cur_anim: String = ""
var _hit_react_timer: float = 0.0
var _aim_shoot_timer: float = 0.0

var _is_crouching: bool = false
var is_prone: bool = false

# Timed medical action state
var _med_active: bool = false
var _med_item_id: String = ""
var _med_grid_name: String = ""
var _med_uid: String = ""
var _med_item_name: String = ""
var _med_elapsed: float = 0.0
var _med_duration: float = 3.0
var _arms_disabled_unequipped: bool = false
var _is_ads: bool = false
var _ads_progress: float = 0.0
var _scope_overlay_active: bool = false
var _is_firing: bool = false
var _sprint_held: bool = false
var _is_sprinting: bool = false
var _sprint_exhausted: bool = false
var _fire_cooldown: float = 0.0
var _semi_lock: bool = false

var _was_on_floor: bool = true
var _coyote_floor_frames: int = 0
var _step_cam_offset_y: float = 0.0
var _last_fall_speed: float = 0.0
var _focused_interactable: Node = null
var _focused_prompt: String = ""
var _focused_info: Dictionary = {}
var _base_eye_y: float = 1.62
var _headbob_time: float = 0.0
var _bob_amp_cur: float = 0.0
var _bob_x: float = 0.0
var _bob_y: float = 0.0

var _invert_y: bool = false
var _ads_sens_mult: float = 0.75
var _auto_sprint_enabled: bool = true
var _headbob_enabled: bool = true

var lean_dir: int = 0
var _lean_current: float = 0.0
var _lean_shape: SphereShape3D = null
var _step_motion_params := PhysicsTestMotionParameters3D.new()
var _step_motion_res := PhysicsTestMotionResult3D.new()
var _lean_shape_query := PhysicsShapeQueryParameters3D.new()
var _loot_los_query := PhysicsRayQueryParameters3D.new()
var _interact_ray_flip: bool = false

var _weapon_index: int = 0
var _weapon_states: Dictionary = {} # weapon_id -> { "ammo": int, "attachments": Dictionary }
var _slot_ammo: Dictionary = {} # slot_key ("slot_primary:uid" or weapon_id) -> int
var _current_ammo_key: String = ""
var _current_weapon_atts: Dictionary = {}
var _slot_reserve_mags: Dictionary = {} # slot_key -> int reserve mags
const DEFAULT_RESERVE_MAGS := 4


var _perf_core: Object = null
var _ground_ray_query := PhysicsRayQueryParameters3D.new()

func _ready() -> void:
	process_priority = 20
	add_to_group("player")
	collision_mask = 1 | 16
	rotation = Vector3.ZERO
	hp = max_hp
	stamina = max_stamina
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	floor_stop_on_slope = true
	floor_block_on_wall = true
	safe_margin = 0.008
	_lean_shape = SphereShape3D.new()
	_lean_shape.radius = 0.18
	_lean_shape_query.shape = _lean_shape
	_lean_shape_query.collision_mask = 1 | 16
	_lean_shape_query.exclude = [get_rid()]
	_loot_los_query.collision_mask = 1 | 16
	_loot_los_query.exclude = [get_rid()]
	if camera_pivot:
		_base_eye_y = camera_pivot.position.y
	if camera:
		camera.near = 0.02
	if interaction_ray:
		interaction_ray.add_exception(self)
		if absf(interaction_ray.target_position.z) < 3.1:
			interaction_ray.target_position = Vector3(0.0, 0.0, -3.1)
	if loot_shape_cast:
		loot_shape_cast.add_exception(self)
		if absf(loot_shape_cast.target_position.z) < 3.1:
			loot_shape_cast.target_position = Vector3(0.0, 0.0, -3.1)
	_focused_info = _empty_interact_info()

	_init_weapon_states()
	if weapon_assembler:
		weapon_assembler.reload_finished.connect(_on_reload_finished)
		weapon_assembler.stats_updated.connect(_on_stats_updated)
	if operator_stress:
		operator_stress.tier_changed.connect(_on_stress_tier_changed)
	if InventoryManager:
		InventoryManager.item_used.connect(_on_item_used)
	if GameState:
		var cs_name: String = get_tree().current_scene.name if get_tree().current_scene else ""
		if cs_name == "NovigradMap":
			if not GameState.deployed_explicitly:
				GameState.session_mode = "raid"
			safe_zone_mode = false
		elif cs_name == "TestFiringRange":
			if not GameState.deployed_explicitly:
				GameState.session_mode = "firing_range"
			safe_zone_mode = false
		elif cs_name == "BaseHideout" or GameState.session_mode == "base":
			safe_zone_mode = true
		if not GameState.loadout_changed.is_connected(_on_gamestate_loadout_changed):
			GameState.loadout_changed.connect(_on_gamestate_loadout_changed)

	if GameState and GameState.session_mode != "firing_range":
		sync_from_gamestate_loadout()
	else:
		equip_weapon_by_index(0)
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if s_mgr:
		if not s_mgr.settings_changed.is_connected(_apply_settings):
			s_mgr.settings_changed.connect(_apply_settings)
		_apply_settings()
	if ClassDB.class_exists(&"SabronisPerfCore"):
		_perf_core = ClassDB.instantiate(&"SabronisPerfCore")
	_setup_limb_health_system()
	_setup_fullbody_operator()
	_setup_death_cinematic()
	_setup_pov_hand_controller()
	if SabronisAudio:
		SabronisAudio.set_death_muffle(false)
	_update_viewmodel_visibility()
	_sync_armor_broken_indicator()
	condition_changed.emit(hp, max_hp, stamina, max_stamina)


func _apply_settings() -> void:
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if not s_mgr:
		return
	touch_sensitivity = 0.0042 * float(s_mgr.get("touch_sensitivity"))
	base_fov = float(s_mgr.get("fov"))
	_invert_y = bool(s_mgr.get("invert_y"))
	_ads_sens_mult = float(s_mgr.get("ads_sensitivity_mult"))
	_auto_sprint_enabled = bool(s_mgr.get("auto_sprint"))
	_headbob_enabled = bool(s_mgr.get("headbob_enabled"))
	if camera and _ads_progress <= 0.01:
		camera.fov = base_fov


func set_initial_look_yaw(yaw_rad: float) -> void:
	_yaw = yaw_rad
	if camera_pivot:
		camera_pivot.rotation = Vector3(0.0, _yaw, 0.0)


func is_ui_blocking() -> bool:
	return gunsmith_open or inventory_open or external_ui_open


func _init_weapon_states() -> void:
	for w in WeaponCatalog.get_all_weapons():
		var cap: int = w.base_mag_capacity
		if w.default_attachments.has("mag"):
			var mag_att := WeaponCatalog.get_attachment(w.default_attachments["mag"])
			if mag_att and mag_att.mag_capacity_override > 0:
				cap = mag_att.mag_capacity_override
		_weapon_states[w.id] = {
			"ammo": cap,
			"attachments": w.default_attachments.duplicate()
		}


func _input(event: InputEvent) -> void:
	if is_ui_blocking():
		if look_touch_id != -1 or fire_touch_id != -1 or ads_touch_id != -1 or joystick_touch_id != -1:
			reset_touch_ids()
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			if tactical_hud and tactical_hud.claims_touch_at(touch.position):
				return
			if touch.index == joystick_touch_id or touch.index == fire_touch_id or touch.index == ads_touch_id:
				return
			if look_touch_id == -1:
				look_touch_id = touch.index
		else:
			if touch.index == look_touch_id:
				look_touch_id = -1
			if touch.index == fire_touch_id:
				fire_touch_id = -1
			if touch.index == ads_touch_id:
				ads_touch_id = -1
			if touch.index == joystick_touch_id:
				joystick_touch_id = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == joystick_touch_id or drag.index == fire_touch_id or drag.index == ads_touch_id:
			return
		if tactical_hud and tactical_hud.is_non_aim_button_touch(drag.index):
			return
		# Auto-recovery: immediately adopt any non-joystick, non-button drag for camera look
		if look_touch_id == -1:
			var in_joy: bool = tactical_hud != null and tactical_hud.is_in_joystick_zone(drag.position)
			if not in_joy or joystick_touch_id != -1:
				look_touch_id = drag.index
		if drag.index == look_touch_id:
			_apply_look_delta(drag.relative, touch_sensitivity)
	elif event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			_apply_look_delta(event.relative, mouse_sensitivity)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			trigger_jump()
		elif event.keycode == KEY_Q or event.physical_keycode == KEY_Q:
			toggle_lean(-1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_E or event.physical_keycode == KEY_E:
			toggle_lean(1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_1 or event.physical_keycode == KEY_1:
			switch_weapon_slot("slot_primary")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_2 or event.physical_keycode == KEY_2:
			switch_weapon_slot("slot_secondary")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_3 or event.physical_keycode == KEY_3:
			switch_weapon_slot("slot_pistol")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Z or event.physical_keycode == KEY_Z:
			toggle_prone()
			get_viewport().set_input_as_handled()


func reset_touch_ids() -> void:
	joystick_touch_id = -1
	fire_touch_id = -1
	ads_touch_id = -1
	look_touch_id = -1


func set_joystick_touch_id(tid: int) -> void:
	joystick_touch_id = tid
	if tid != -1 and look_touch_id == tid:
		look_touch_id = -1


func set_fire_touch_id(tid: int) -> void:
	fire_touch_id = tid
	if tid != -1 and look_touch_id == tid:
		look_touch_id = -1


func set_ads_touch_id(tid: int) -> void:
	ads_touch_id = tid
	if tid != -1 and look_touch_id == tid:
		look_touch_id = -1


func apply_touch_aim_delta(delta: Vector2) -> void:
	if is_ui_blocking():
		return
	_apply_look_delta(delta, touch_sensitivity)


func _apply_look_delta(delta: Vector2, sens: float) -> void:
	var target_ads_scale: float = clampf(camera.fov / maxf(1.0, base_fov), 0.35, 0.75)
	var ads_scale: float = lerpf(1.0, target_ads_scale, clampf(_ads_progress, 0.0, 1.0))
	var ads_extra: float = lerpf(1.0, _ads_sens_mult, clampf(_ads_progress, 0.0, 1.0))
	var y_sign: float = -1.0 if _invert_y else 1.0
	_yaw -= delta.x * sens * ads_scale * ads_extra
	_pitch = clampf(_pitch - (delta.y * y_sign) * sens * ads_scale * ads_extra, deg_to_rad(-80.0), deg_to_rad(80.0))
	_frame_look_delta += delta


func _exit_tree() -> void:
	if SabronisAudio:
		SabronisAudio.set_death_muffle(false)


func _process(_delta: float) -> void:
	if _is_dying:
		return
	_apply_fullbody_fp_bone_mask()


func _physics_process(delta: float) -> void:
	if _is_dying:
		return
	# Enforce zero rotation on CharacterBody3D root to prevent diagonal drift
	rotation = Vector3.ZERO
	var blocked: bool = is_ui_blocking()

	_recoil_offset = _recoil_offset.lerp(Vector2.ZERO, clampf(delta * 9.0, 0.0, 1.0))
	_cam_punch = _cam_punch.lerp(Vector3.ZERO, clampf(delta * 14.0, 0.0, 1.0))

	var broken_legs: int = limb_health.get_broken_leg_count() if limb_health else 0
	var pk_active: bool = limb_health.is_painkiller_active() if limb_health else false
	if broken_legs >= 2 and not is_prone:
		set_prone(true)

	var target_eye_y: float = 0.42 if is_prone else (1.05 if _is_crouching else 1.62)
	_base_eye_y = lerpf(_base_eye_y, target_eye_y, clampf(delta * 10.0, 0.0, 1.0))
	if body_collider and body_collider.shape is CapsuleShape3D:
		var cap_shape := body_collider.shape as CapsuleShape3D
		var target_col_h: float = PRONE_COLLIDER_HEIGHT if is_prone else (CROUCH_COLLIDER_HEIGHT if _is_crouching else STAND_COLLIDER_HEIGHT)
		cap_shape.height = lerpf(cap_shape.height, target_col_h, clampf(delta * 12.0, 0.0, 1.0))
		body_collider.position.y = cap_shape.height * 0.5

	var move_input := Vector2.ZERO
	if joystick and not blocked:
		move_input = joystick.output_vector
	if not blocked:
		var kb := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		if kb.length() > 0.05:
			move_input = kb

	var auto_sprint: bool = _auto_sprint_enabled and (move_input.y <= -0.92 and absf(move_input.x) < 0.45)
	var kb_sprint: bool = Input.is_key_pressed(KEY_SHIFT) and move_input.y < -0.2
	var can_sprint: bool = (
		not blocked
		and not _sprint_exhausted
		and stamina > 1.0
		and not _is_ads
		and not _is_firing
		and not _is_crouching
		and not is_prone
		and not _med_active
		and broken_legs == 0
		and not weapon_assembler.is_reloading()
		and not weapon_assembler.is_equipping()
		and is_on_floor()
		and move_input.length() > 0.35
	)
	var next_sprint: bool = can_sprint and (_sprint_held or auto_sprint or kb_sprint)
	if next_sprint != _is_sprinting:
		_is_sprinting = next_sprint
		sprint_changed.emit(_is_sprinting)
	if _is_sprinting and lean_dir != 0:
		set_lean(0)

	_update_stamina(delta)

	var basis: Basis = camera_pivot.global_transform.basis
	var forward: Vector3 = -basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = basis.x
	right.y = 0.0
	right = right.normalized()

	var wish_dir: Vector3 = (right * move_input.x) + (forward * -move_input.y)
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	var is_ads_move: bool = _is_ads or _ads_progress > 0.5
	var spd: float = ads_speed if is_ads_move else (sprint_speed if _is_sprinting else (crouch_speed if _is_crouching else walk_speed))
	if is_prone:
		if broken_legs >= 2:
			spd = walk_speed * (0.50 if pk_active else 0.35)
		else:
			spd = walk_speed * 0.42
	elif broken_legs == 1:
		spd *= (0.85 if pk_active else 0.55)
	if _med_active:
		spd = minf(spd, walk_speed * 0.55)
	if blocked:
		wish_dir = Vector3.ZERO

	var target_vx: float = wish_dir.x * spd
	var target_vz: float = wish_dir.z * spd
	var accel_k: float = (10.0 if wish_dir.length_squared() > 0.01 else 12.0) if is_on_floor() else 2.5
	var alpha: float = 1.0 - exp(-accel_k * delta)
	velocity.x = lerpf(velocity.x, target_vx, alpha)
	velocity.z = lerpf(velocity.z, target_vz, alpha)

	if not is_on_floor():
		velocity.y -= gravity * delta
		if velocity.y < 0.0:
			_last_fall_speed = maxf(_last_fall_speed, -velocity.y)
	else:
		if not _was_on_floor and _last_fall_speed > 1.2:
			var weight: float = float(weapon_assembler.final_stats.get("total_weight", 3.0))
			if viewmodel_motion:
				viewmodel_motion.trigger_landing_impact(_last_fall_speed, weight)
			if SabronisAudio:
				SabronisAudio.play_footstep(_detect_ground_surface(), "land")
			_notify_bots_footstep("land")
		_last_fall_speed = 0.0
		if velocity.y < 0.0:
			velocity.y = 0.0

	_coyote_floor_frames = 2 if is_on_floor() else maxi(0, _coyote_floor_frames - 1)
	_try_step_up(delta, wish_dir)

	_was_on_floor = is_on_floor()
	move_and_slide()

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	_update_footsteps(delta, horiz_speed, blocked)
	_update_lean(delta)
	_update_headbob(delta, horiz_speed, is_ads_move, blocked)
	_update_ads_and_viewmodel(delta, move_input, horiz_speed)
	_step_cam_offset_y = lerpf(_step_cam_offset_y, 0.0, clampf(delta * 20.0, 0.0, 1.0))

	var aim_jitter: Vector2 = viewmodel_motion.get_aim_jitter_rad() if viewmodel_motion else Vector2.ZERO
	camera_pivot.rotation = Vector3(0.0, _yaw + _recoil_offset.x + aim_jitter.x + _cam_punch.y, 0.0)
	var right_local: Vector3 = camera_pivot.basis.x
	var lateral_offset: float = _lean_current * LEAN_MAX_OFFSET + _bob_x
	camera_pivot.position = Vector3(
		right_local.x * lateral_offset,
		_base_eye_y + _step_cam_offset_y + _bob_y - absf(_lean_current) * 0.04,
		right_local.z * lateral_offset
	)
	var lean_roll: float = -deg_to_rad(LEAN_MAX_ROLL_DEG) * _lean_current
	camera.rotation = Vector3(clampf(_pitch + _recoil_offset.y + aim_jitter.y + _cam_punch.x, deg_to_rad(-82.0), deg_to_rad(82.0)), 0.0, lean_roll + _cam_punch.z)

	_frame_look_delta = Vector2.ZERO

	_update_medical_action(delta)
	_update_fullbody_operator(delta, horiz_speed)
	_process_firing(delta)
	_process_interaction_ray(blocked)


func _update_stamina(delta: float) -> void:
	var prev_stamina: float = stamina
	if _is_sprinting:
		stamina = maxf(0.0, stamina - 14.0 * delta)
		if stamina <= 0.1:
			_sprint_exhausted = true
			_is_sprinting = false
			sprint_changed.emit(false)
	else:
		var regen: float = 18.0 if _is_crouching else 12.0
		stamina = minf(max_stamina, stamina + regen * delta)
		if _sprint_exhausted and stamina >= 15.0:
			_sprint_exhausted = false

	if absf(stamina - prev_stamina) > 0.01:
		condition_changed.emit(hp, max_hp, stamina, max_stamina)


func _try_step_up(delta: float, wish_dir: Vector3) -> void:
	if (not is_on_floor() and _coyote_floor_frames <= 0) or wish_dir.length_squared() <= 0.0025:
		return
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var probe_dir: Vector3 = horiz_vel.normalized() if horiz_vel.length() > 0.05 else Vector3(wish_dir.x, 0.0, wish_dir.z).normalized()
	if probe_dir.length_squared() < 0.001:
		return
	var probe_len: float = maxf(horiz_vel.length() * delta + 0.18, 0.25)
	var m: Vector3 = probe_dir * probe_len

	var params := _step_motion_params
	var res := _step_motion_res
	var body_rid: RID = get_rid()

	# Check if horizontal movement hits a curb / step / oblique ledge
	params.from = global_transform
	params.motion = m
	if not PhysicsServer3D.body_test_motion(body_rid, params, res):
		return
	if res.get_collision_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return

	# Stage 1: Test upward by MAX_STEP_HEIGHT + 0.02m (fallback 0.30m if ceiling hit)
	var try_h: float = MAX_STEP_HEIGHT + 0.02
	params.from = global_transform
	params.motion = Vector3(0.0, try_h, 0.0)
	if PhysicsServer3D.body_test_motion(body_rid, params, res):
		try_h = 0.30
		params.motion = Vector3(0.0, try_h, 0.0)
		if PhysicsServer3D.body_test_motion(body_rid, params, res):
			return

	# Stage 2: From top position, test forward past step lip
	var xf_up: Transform3D = global_transform.translated(Vector3(0.0, try_h, 0.0))
	params.from = xf_up
	params.motion = m
	if PhysicsServer3D.body_test_motion(body_rid, params, res):
		return

	# Stage 3: Test downward to find walkable floor surface
	params.from = xf_up.translated(m)
	params.motion = Vector3(0.0, -(MAX_STEP_HEIGHT + 0.05), 0.0)
	if not PhysicsServer3D.body_test_motion(body_rid, params, res):
		return

	var floor_norm: Vector3 = res.get_collision_normal()
	var step_h: float = try_h + res.get_travel().y
	if floor_norm.angle_to(Vector3.UP) <= floor_max_angle and step_h >= MIN_STEP_HEIGHT and step_h <= MAX_STEP_HEIGHT:
		global_position.y += step_h
		var nudge: Vector3 = probe_dir * 0.02
		params.from = global_transform
		params.motion = nudge
		if not PhysicsServer3D.body_test_motion(body_rid, params, res):
			global_position += nudge
		reset_physics_interpolation()
		_step_cam_offset_y = maxf(-MAX_STEP_HEIGHT, _step_cam_offset_y - step_h)


func _update_lean(delta: float) -> void:
	if _is_sprinting and lean_dir != 0:
		set_lean(0)
	var target_frac: float = float(lean_dir)
	var check_dir: int = lean_dir if lean_dir != 0 else (1 if _lean_current > 0.005 else (-1 if _lean_current < -0.005 else 0))
	if check_dir != 0 and _lean_shape != null and get_world_3d() != null:
		var head_origin: Vector3 = global_position + Vector3(0.0, _base_eye_y, 0.0)
		var right_xz: Vector3 = Basis(Vector3.UP, _yaw).x
		right_xz.y = 0.0
		if right_xz.length_squared() > 0.0001:
			right_xz = right_xz.normalized()
			var cast_dir: Vector3 = right_xz * float(check_dir)
			var max_probe: float = LEAN_MAX_OFFSET + 0.14
			_lean_shape_query.transform = Transform3D(Basis.IDENTITY, head_origin)
			_lean_shape_query.motion = cast_dir * max_probe
			var hit: PackedFloat32Array = get_world_3d().direct_space_state.cast_motion(_lean_shape_query)
			var safe_frac_motion: float = hit[0] if hit.size() >= 1 else 1.0
			var safe_dist: float = safe_frac_motion * max_probe
			var max_safe_frac: float = clampf((safe_dist - 0.10) / LEAN_MAX_OFFSET, 0.0, 1.0)
			if lean_dir != 0:
				target_frac = float(lean_dir) * max_safe_frac
			else:
				_lean_current = clampf(_lean_current, -max_safe_frac, max_safe_frac)
	_lean_current = lerpf(_lean_current, target_frac, clampf(delta * LEAN_LERP_SPEED, 0.0, 1.0))
	if lean_dir == 0 and absf(_lean_current) < 0.001:
		_lean_current = 0.0


func _update_headbob(delta: float, horiz_speed: float, is_ads_move: bool, blocked: bool) -> void:
	if not camera_pivot:
		return
	var target_amp: float = 0.0
	if _headbob_enabled and is_on_floor() and horiz_speed > 0.25 and not blocked and not is_ads_move:
		var hb_broken_legs: int = limb_health.get_broken_leg_count() if limb_health else 0
		var hb_pk: bool = limb_health.is_painkiller_active() if limb_health else false
		if is_prone:
			target_amp = 0.010
		elif _is_sprinting:
			target_amp = 0.05
		elif hb_broken_legs == 1 and not hb_pk:
			target_amp = 0.058
		elif _is_crouching:
			target_amp = 0.012
		else:
			target_amp = 0.028
	_bob_amp_cur = lerpf(_bob_amp_cur, target_amp, clampf(delta * 10.0, 0.0, 1.0))
	if _bob_amp_cur > 0.0005 and horiz_speed > 0.15:
		_headbob_time += delta * (horiz_speed / maxf(0.1, walk_speed)) * 1.8 * TAU
		_bob_x = cos(_headbob_time * 0.5) * (_bob_amp_cur * 0.55)
		_bob_y = sin(_headbob_time) * _bob_amp_cur
	else:
		_bob_x = lerpf(_bob_x, 0.0, clampf(delta * 12.0, 0.0, 1.0))
		_bob_y = 0.0


func _empty_interact_info() -> Dictionary:
	return {
		"kind": "",
		"prompt": "",
		"display_name": "",
		"item_id": "",
		"quantity": 0,
		"node": null
	}


func get_focused_interact_info() -> Dictionary:
	return _focused_info.duplicate()


func _build_interact_info(target: Node, prompt: String) -> Dictionary:
	if target == null:
		return _empty_interact_info()
	if target.has_method("get_interact_info"):
		var raw: Variant = target.call("get_interact_info")
		if raw is Dictionary:
			var info: Dictionary = (raw as Dictionary).duplicate()
			if not info.has("kind"):
				info["kind"] = "other"
			if not info.has("prompt"):
				info["prompt"] = prompt
			if not info.has("display_name"):
				info["display_name"] = prompt
			if not info.has("item_id"):
				info["item_id"] = ""
			if not info.has("quantity"):
				info["quantity"] = 0
			if not info.has("node"):
				info["node"] = target
			return info
	var kind: String = "other"
	var item_id_str: String = ""
	var qty: int = 0
	var disp: String = prompt
	if target is SabronisLootObject:
		kind = "loot"
		var lo := target as SabronisLootObject
		item_id_str = lo.item_id
		qty = lo.quantity
		var item_d: ItemData = ItemCatalog.get_item(item_id_str)
		disp = item_d.display_name if item_d else item_id_str
	elif target is SabronisLootContainer:
		kind = "container"
		disp = (target as SabronisLootContainer).display_name
	elif target is SabronisHideoutStation:
		kind = "station"
	elif target is SabronisInteractProxy:
		kind = "npc"
	return {
		"kind": kind,
		"prompt": prompt,
		"display_name": disp,
		"item_id": item_id_str,
		"quantity": qty,
		"node": target
	}


func _get_loot_node_center(node: Node) -> Vector3:
	if node is SabronisLootObject:
		var lo := node as SabronisLootObject
		if lo._col_shape and is_instance_valid(lo._col_shape):
			return lo._col_shape.global_position
		return lo.global_position + Vector3(0.0, 0.1, 0.0)
	if node is Node3D:
		return (node as Node3D).global_position
	return Vector3.ZERO


func _is_pickup_proxy(node: Node) -> bool:
	return node is SabronisInteractProxy and not (node as SabronisInteractProxy).pickup_item_id.is_empty()


func _find_best_loot_target() -> Node:
	if not loot_shape_cast or not camera:
		return null
	var cam_origin: Vector3 = camera.global_position
	var cam_fwd: Vector3 = -camera.global_transform.basis.z.normalized()
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	var candidates: Array = []
	var seen: Dictionary = {}
	loot_shape_cast.force_shapecast_update()
	if loot_shape_cast.is_colliding():
		for i in range(loot_shape_cast.get_collision_count()):
			var col: Object = loot_shape_cast.get_collider(i)
			if not (col is Node) or not is_instance_valid(col):
				continue
			var cnode := col as Node
			var is_valid_loot: bool = (cnode is SabronisLootObject) or _is_pickup_proxy(cnode)
			if not is_valid_loot:
				continue
			if seen.has(cnode.get_instance_id()):
				continue
			seen[cnode.get_instance_id()] = true
			var center: Vector3 = _get_loot_node_center(cnode)
			var to_loot: Vector3 = center - cam_origin
			var along: float = to_loot.dot(cam_fwd)
			if along < 0.05 or along > 3.4:
				continue
			var perp_dist: float = (to_loot - cam_fwd * along).length()
			candidates.append({"loot": cnode, "center": center, "perp": perp_dist})

	# Also scan dropped enemy weapon proxies directly so overlapping CorpseInteractProxy never shadows LootShapeCast
	for wp_node in get_tree().get_nodes_in_group("sabronis_dropped_weapon_proxy"):
		if not is_instance_valid(wp_node) or not _is_pickup_proxy(wp_node):
			continue
		if seen.has(wp_node.get_instance_id()):
			continue
		seen[wp_node.get_instance_id()] = true
		var wp_center: Vector3 = _get_loot_node_center(wp_node)
		var to_wp: Vector3 = wp_center - cam_origin
		var wp_along: float = to_wp.dot(cam_fwd)
		if wp_along < 0.05 or wp_along > 3.4:
			continue
		var wp_perp: float = (to_wp - cam_fwd * wp_along).length()
		if wp_perp <= 0.42:
			candidates.append({"loot": wp_node, "center": wp_center, "perp": wp_perp})

	if candidates.is_empty():
		return null

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["perp"]) < float(b["perp"])
	)

	for cand in candidates:
		var lo: Node = cand["loot"] as Node
		var center: Vector3 = cand["center"] as Vector3
		_loot_los_query.from = cam_origin
		_loot_los_query.to = center
		var hit: Dictionary = space_state.intersect_ray(_loot_los_query)
		var los_tol: float = 1.25 if _is_pickup_proxy(lo) else 0.95
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(center) <= los_tol:
			return lo
	return null


func _process_interaction_ray(blocked: bool, force_now: bool = false) -> void:
	if blocked or not interaction_ray:
		if _focused_interactable != null or not _focused_prompt.is_empty():
			_focused_interactable = null
			_focused_prompt = ""
			_focused_info = _empty_interact_info()
			interactable_focused.emit("", false)
			interact_target_changed.emit(_focused_info)
		return

	if not force_now:
		_interact_ray_flip = not _interact_ray_flip
		if _interact_ray_flip:
			return

	var target: Node = null
	var prompt: String = ""

	# Direct crosshair raycast takes priority for containers, safes, stash stations, doors & corpses
	var ray_target: Node = null
	var ray_dist: float = 999.0
	interaction_ray.force_raycast_update()
	if interaction_ray.is_colliding():
		var col: Object = interaction_ray.get_collider()
		if col is Node and (col as Node).has_method("interact"):
			ray_target = col as Node
			if camera:
				ray_dist = camera.global_position.distance_to(interaction_ray.get_collision_point())

	var best_loot: Node = _find_best_loot_target()
	if ray_target != null:
		var prefer_loose: bool = false
		var ray_is_corpse_proxy: bool = (ray_target is SabronisInteractProxy and (ray_target as SabronisInteractProxy).pickup_item_id.is_empty())
		if best_loot != null and best_loot != ray_target and not (ray_target is SabronisLootObject) and not _is_pickup_proxy(ray_target) and camera:
			var lo_center: Vector3 = _get_loot_node_center(best_loot)
			var to_lo: Vector3 = lo_center - camera.global_position
			var cam_fwd: Vector3 = -camera.global_transform.basis.z.normalized()
			var along: float = to_lo.dot(cam_fwd)
			var perp: float = (to_lo - cam_fwd * along).length()
			# Prioritize dropped bot weapon over overlapping corpse box when crosshair is aimed near the weapon
			if _is_pickup_proxy(best_loot) and ray_is_corpse_proxy and along > 0.05 and perp < 0.38:
				prefer_loose = true
			elif along > 0.05 and along < ray_dist - 0.15 and perp < 0.18:
				prefer_loose = true
		if prefer_loose:
			target = best_loot
			prompt = str(best_loot.call("get_interact_prompt")) if best_loot.has_method("get_interact_prompt") else "Ambil"
		else:
			target = ray_target
			prompt = str(target.call("get_interact_prompt")) if target.has_method("get_interact_prompt") else "Interact"
	elif best_loot != null:
		target = best_loot
		prompt = str(best_loot.call("get_interact_prompt")) if best_loot.has_method("get_interact_prompt") else "Ambil"

	if target != _focused_interactable or prompt != _focused_prompt:
		_focused_interactable = target
		_focused_prompt = prompt
		_focused_info = _build_interact_info(target, prompt)
		interactable_focused.emit(prompt, target != null)
		interact_target_changed.emit(_focused_info)


func trigger_interact() -> void:
	if _is_dying or is_ui_blocking():
		return
	_process_interaction_ray(false, true)
	if not _focused_interactable or not is_instance_valid(_focused_interactable):
		return
	var picked_item_id: String = str(_focused_info.get("item_id", ""))
	var res: Dictionary = _focused_interactable.call("interact", self)
	if res.has("open_container") and res["open_container"] is SabronisLootContainer:
		container_opened.emit(res["open_container"])
	elif res.has("open_ui"):
		station_ui_requested.emit(str(res["open_ui"]))
	elif res.has("message"):
		var msg: String = str(res["message"])
		var ok: bool = bool(res.get("ok", true))
		interact_feedback.emit(msg, ok)
		if ok and not picked_item_id.is_empty() and not _med_active and not _is_dying and not _is_firing:
			var now_sec: float = float(Time.get_ticks_msec()) * 0.001
			if (now_sec - _last_combat_damage_time) > 3.5 and pov_hand_controller and pov_hand_controller.is_red_inspect_item(picked_item_id):
				start_inspect_action(picked_item_id)


func drop_item_from_backpack(slot_idx: int) -> bool:
	var removed: Dictionary = InventoryManager.remove_item(slot_idx, 1, InventoryManager.backpack_slots)
	if removed.is_empty():
		return false
	return _spawn_dropped_loot(str(removed["item_id"]), int(removed["quantity"]))


func drop_item_from_grid(grid_name: String, uid: String) -> bool:
	var grid: Dictionary = InventoryManager.get_grid_by_name(grid_name)
	if grid.is_empty():
		return false
	var removed: Dictionary = InventoryManager.remove_item_from_grid(grid, uid, 1)
	if removed.is_empty():
		return false
	return _spawn_dropped_loot(str(removed["item_id"]), int(removed["quantity"]))


func _spawn_dropped_loot(item_id: String, qty: int) -> bool:
	var drop_node := SabronisLootObject.new()
	drop_node.item_id = item_id
	drop_node.quantity = qty
	drop_node.show_label = false

	var forward: Vector3 = -camera_pivot.global_transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = Vector3.FORWARD
	forward = forward.normalized()

	var spawn_xz: Vector3 = global_position + forward * 1.15
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var ray_q := PhysicsRayQueryParameters3D.create(spawn_xz + Vector3(0, 1.4, 0), spawn_xz + Vector3(0, -3.0, 0))
	ray_q.collision_mask = 1
	ray_q.exclude = [get_rid()]
	var hit: Dictionary = space_state.intersect_ray(ray_q)
	var drop_pos: Vector3 = hit["position"] if not hit.is_empty() else Vector3(spawn_xz.x, global_position.y, spawn_xz.z)

	var parent_scene: Node = get_tree().current_scene if get_tree().current_scene else get_parent()
	parent_scene.add_child(drop_node)
	drop_node.global_position = drop_pos
	var it: ItemData = ItemCatalog.get_item(item_id)
	interact_feedback.emit("Drop %s" % (it.display_name if it else item_id), true)
	return true


func _add_cam_punch(pitch_deg: float, yaw_deg: float, roll_deg: float) -> void:
	_cam_punch += Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), deg_to_rad(roll_deg))


func _detect_ground_surface() -> String:
	if not get_world_3d():
		return "concrete"
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_ground_ray_query.from = global_position + Vector3(0.0, 0.35, 0.0)
	_ground_ray_query.to = global_position + Vector3(0.0, -0.65, 0.0)
	_ground_ray_query.collision_mask = 1
	_ground_ray_query.exclude = [get_rid()]
	var hit: Dictionary = space_state.intersect_ray(_ground_ray_query)
	if not hit.is_empty():
		return SabronisAudio.classify_surface(hit.get("collider"))
	return "concrete"


func _update_footsteps(delta: float, horiz_speed: float, blocked: bool) -> void:
	if blocked or not is_on_floor() or horiz_speed <= 0.35:
		_step_dist_accum = 0.85
		return
	var stride: float = 1.85 if _is_sprinting else (1.15 if _is_crouching else 1.50)
	_step_dist_accum += horiz_speed * delta
	if _step_dist_accum >= stride:
		_step_dist_accum = fmod(_step_dist_accum, stride)
		var stance: String = "sprint" if _is_sprinting else ("crouch" if (_is_crouching or is_prone) else "walk")
		if SabronisAudio:
			SabronisAudio.play_footstep(_detect_ground_surface(), stance)
		_notify_bots_footstep(stance)


func _notify_bots_tactical_noise(action_type: String, radius: float = 24.0) -> void:
	var tree := get_tree()
	if not tree:
		return
	for npc in tree.get_nodes_in_group("npc_agents"):
		if npc and npc.has_method("notify_noise_event"):
			npc.call("notify_noise_event", global_position, radius, "tactical", action_type, self)


func _notify_bots_footstep(stance: String) -> void:
	if safe_zone_mode:
		return
	var noise_r: float = 22.0 if (stance == "sprint" or stance == "land") else (3.2 if stance == "crouch" else 11.0)
	for npc in get_tree().get_nodes_in_group("npc_agents"):
		if npc and npc.has_method("notify_footstep"):
			npc.call("notify_footstep", global_position, noise_r, self)


func _get_armor_reduction(hit_zone: String) -> float:
	if not InventoryManager:
		return 0.0
	var z: String = hit_zone.to_lower()
	if z == "head":
		var h_st: Dictionary = InventoryManager.get_equipped_armor_state("helmet")
		return float(h_st.get("protection", 0.0)) if float(h_st.get("durability", 0.0)) > 0.0 else 0.0
	if z in ["torso", "chest", "stomach", "body"]:
		var a_st: Dictionary = InventoryManager.get_equipped_armor_state("armor")
		return float(a_st.get("protection", 0.0)) if float(a_st.get("durability", 0.0)) > 0.0 else 0.0
	return 0.0


func _sync_armor_broken_indicator() -> void:
	if not limb_health or not InventoryManager:
		return
	var a_st: Dictionary = InventoryManager.get_equipped_armor_state("armor")
	var h_st: Dictionary = InventoryManager.get_equipped_armor_state("helmet")
	var a_broken: bool = (not str(a_st.get("item_id", "")).is_empty()) and float(a_st.get("durability", 0.0)) <= 0.0
	var h_broken: bool = (not str(h_st.get("item_id", "")).is_empty()) and float(h_st.get("durability", 0.0)) <= 0.0
	limb_health.set_armor_broken(a_broken or h_broken)


func take_damage(amount: float, hit_zone: String = "torso") -> void:
	if _is_dying or amount <= 0.0 or safe_zone_mode or (GameState and GameState.raid_ended):
		return
	_last_combat_damage_time = float(Time.get_ticks_msec()) * 0.001
	var target_limb: String = limb_health.resolve_limb_name(hit_zone) if limb_health else hit_zone.to_lower()
	var armor_red: float = 0.0
	if InventoryManager and (target_limb == "head" or target_limb in ["chest", "stomach"]):
		var slot_key: String = "helmet" if target_limb == "head" else "armor"
		var a_state: Dictionary = InventoryManager.get_equipped_armor_state(slot_key)
		var cur_dur: float = float(a_state.get("durability", 0.0))
		var tier: int = int(a_state.get("armor_tier", a_state.get("tier", 1)))
		if cur_dur > 0.0:
			armor_red = float(a_state.get("protection", 0.0))
			var wear: float = amount * (0.45 + 0.10 * maxf(0.0, 4.0 - float(tier)))
			var wear_res: Dictionary = InventoryManager.damage_equipped_armor(slot_key, wear)
			if bool(wear_res.get("broken", false)):
				interact_feedback.emit("%s Hancur (0%% Proteksi)!" % ("Helm" if slot_key == "helmet" else "Armor"), false)
		_sync_armor_broken_indicator()

	var final_dmg: float = maxf(1.0, amount * (1.0 - armor_red))
	_hit_react_timer = 0.32
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_player_hurt", -1.5, 0.95, 1.05, 120)
	var flinch_scale: float = clampf(final_dmg / 12.0, 0.65, 1.65)
	_add_cam_punch(randf_range(1.3, 2.5) * flinch_scale, randf_range(-1.1, 1.1) * flinch_scale, randf_range(-2.8, 2.8) * flinch_scale)
	player_damaged.emit(final_dmg)
	if operator_stress:
		operator_stress.add_stress(final_dmg * 1.4)

	if limb_health:
		limb_health.apply_limb_damage(target_limb, final_dmg, true, true)
		hp = limb_health.get_total_hp()
		max_hp = limb_health.get_total_max_hp()
	else:
		hp = maxf(0.0, hp - final_dmg)
		if hp <= 0.0:
			_handle_player_death("chest")
	condition_changed.emit(hp, max_hp, stamina, max_stamina)


func _on_item_used(_item_id: String, effects: Dictionary) -> void:
	var heal: float = float(effects.get("heal_hp", 0.0))
	var red_stress: float = float(effects.get("reduce_stress", 0.0))
	var rest_stam: float = float(effects.get("restore_stamina", 0.0))
	var refill_mags: int = int(effects.get("refill_mags", 0))
	var item_name: String = str(effects.get("display_name", "Item"))

	if heal > 0.0:
		hp = minf(max_hp, hp + heal)
	if rest_stam > 0.0:
		stamina = minf(max_stamina, stamina + rest_stam)
		if stamina >= 15.0:
			_sprint_exhausted = false
	if red_stress > 0.0 and operator_stress:
		operator_stress.reduce_stress(red_stress)
	if refill_mags > 0 and weapon_assembler and weapon_assembler.current_weapon_data:
		var wid: String = weapon_assembler.current_weapon_data.id
		var cap: int = int(weapon_assembler.final_stats.get("mag_capacity", weapon_assembler.current_weapon_data.base_mag_capacity))
		_weapon_states[wid]["ammo"] = cap
		if not _current_ammo_key.is_empty():
			_slot_ammo[_current_ammo_key] = cap
			var cur_res: int = int(_slot_reserve_mags.get(_current_ammo_key, DEFAULT_RESERVE_MAGS))
			_slot_reserve_mags[_current_ammo_key] = cur_res + refill_mags
		ammo_changed.emit(cap, cap)

	condition_changed.emit(hp, max_hp, stamina, max_stamina)
	interact_feedback.emit("Digunakan: %s" % item_name, true)


func _update_viewmodel_visibility() -> void:
	if not viewmodel_pivot:
		return
	var has_weapon: bool = (weapon_assembler != null and weapon_assembler.current_weapon_data != null)
	viewmodel_pivot.visible = (not safe_zone_mode) and has_weapon and (not _scope_overlay_active) and (not _med_active) and (not _inspect_active) and (not _is_dying) and (not _arms_disabled_unequipped)


func _update_ads_and_viewmodel(delta: float, move_input: Vector2, speed_xz: float) -> void:
	_update_viewmodel_visibility()
	if not weapon_assembler or not weapon_assembler.current_weapon_data:
		return

	var blocked: bool = is_ui_blocking()
	var stats: Dictionary = weapon_assembler.final_stats
	var ergo: float = float(stats.get("final_ergo", 55.0))
	var weight: float = float(stats.get("total_weight", 3.0))
	var ads_rate: float = lerpf(4.5, 9.5, clampf(ergo / 100.0, 0.0, 1.0))

	var want_ads: bool = (_is_ads and not blocked and not _is_sprinting and not _med_active and not _arms_disabled_unequipped and not weapon_assembler.is_reloading() and not weapon_assembler.is_equipping())
	_ads_progress = move_toward(_ads_progress, 1.0 if want_ads else 0.0, delta * ads_rate)

	var zoom_factor: float = float(stats.get("ads_zoom_factor", 1.15))
	var target_fov: float = base_fov / maxf(1.0, zoom_factor)
	camera.fov = lerpf(base_fov, target_fov, _ads_progress)

	var ads_pos: Vector3 = weapon_assembler.get_ads_offset()
	viewmodel_pivot.position = weapon_assembler.current_weapon_data.hip_offset.lerp(ads_pos, _ads_progress)

	var show_scope: bool = (want_ads and zoom_factor >= 2.0 and _ads_progress >= 0.85)
	if show_scope != _scope_overlay_active:
		_scope_overlay_active = show_scope
		scope_overlay_changed.emit(_scope_overlay_active, zoom_factor)
	_update_viewmodel_visibility()

	var tier: int = operator_stress.tremor_tier if operator_stress else 0
	if viewmodel_motion:
		viewmodel_motion.update_physics(
			delta,
			_frame_look_delta,
			move_input,
			speed_xz,
			is_on_floor(),
			_is_sprinting,
			want_ads,
			_is_crouching,
			weight,
			ergo,
			tier,
			_lean_current
		)

	if not weapon_assembler.is_reloading() and not weapon_assembler.is_equipping():
		if speed_xz > 0.25 and is_on_floor():
			weapon_assembler.play_anim("Walk", false)
		else:
			weapon_assembler.play_anim("Idle", false)


func _process_firing(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta

	if is_ui_blocking() or not weapon_assembler or not weapon_assembler.current_weapon_data:
		return
	if weapon_assembler.is_reloading() or weapon_assembler.is_equipping():
		return

	var keyboard_fire: bool = Input.is_action_pressed("sabronis_fire") and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	var wants_fire: bool = _is_firing or keyboard_fire

	if _med_active:
		if wants_fire:
			cancel_medical_action()
		return

	if not wants_fire:
		_semi_lock = false
		return

	if limb_health and limb_health.get_broken_arm_count() >= 2:
		if not _semi_lock:
			_semi_lock = true
			interact_feedback.emit("2 Tangan Patah: Tidak Bisa Menembak!", false)
		return

	if safe_zone_mode:
		if not _semi_lock:
			_semi_lock = true
			interact_feedback.emit("Safe Zone — Tembak dinonaktifkan di Base", false)
		return

	if not weapon_assembler.current_weapon_data.supports_auto and _semi_lock:
		return

	if _fire_cooldown <= 0.0:
		_fire_once()


func _fire_once() -> void:
	var w_data: WeaponBaseData = weapon_assembler.current_weapon_data
	var state: Dictionary = _weapon_states[w_data.id]
	var ammo: int = int(state["ammo"])
	if ammo <= 0:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_dry_fire", -1.5, 0.96, 1.04, 150)
		trigger_reload()
		_semi_lock = true
		return

	ammo -= 1
	state["ammo"] = ammo
	var cap: int = int(weapon_assembler.final_stats.get("mag_capacity", w_data.base_mag_capacity))
	ammo_changed.emit(ammo, cap)

	_fire_cooldown = 60.0 / maxf(1.0, w_data.rpm)
	if not w_data.supports_auto:
		_semi_lock = true

	var is_sup: bool = weapon_assembler.is_suppressed()
	weapon_assembler.play_anim("Fire", true)
	_aim_shoot_timer = 0.25
	weapon_assembler.trigger_muzzle_flash()
	if SabronisAudio:
		SabronisAudio.play_weapon_shot_2d(w_data.id, is_sup)
		if w_data.id != "wpn_v870_shotgun_base":
			get_tree().create_timer(0.32).timeout.connect(func():
				if is_instance_valid(self) and SabronisAudio:
					SabronisAudio.play_sfx("sfx_shell_drop", -11.0, 0.94, 1.06, 60)
			)
	var punch_sc: float = (0.65 if _is_ads else 1.0) * (0.72 if is_sup else 1.0)
	_add_cam_punch(randf_range(0.35, 0.65) * punch_sc, randf_range(-0.20, 0.20) * punch_sc, randf_range(-0.65, 0.65) * punch_sc)
	if operator_stress:
		operator_stress.register_shot(w_data)

	# Notify nearby NPCs of gunshot noise
	var noise_radius: float = float(weapon_assembler.final_stats.get("final_noise", w_data.base_noise))
	for npc in get_tree().get_nodes_in_group("npc_agents"):
		if npc and npc.has_method("notify_gunshot"):
			npc.call("notify_gunshot", global_position, noise_radius)

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	var spread_rad: float = deg_to_rad(w_data.spread_deg * (0.45 if _is_ads else 1.0))

	var caliber_scale: float = 1.0
	match w_data.id:
		"wpn_m92_base", "wpn_k9_smg_base":
			caliber_scale = 0.78
		"wpn_sbr74m_base", "wpn_w416_base":
			caliber_scale = 1.05
		"wpn_dmr12_base":
			caliber_scale = 1.50
		"wpn_v870_shotgun_base":
			caliber_scale = 0.55

	for i in range(w_data.pellet_count):
		var dir: Vector3 = forward
		if spread_rad > 0.0001:
			var rx: float = randf_range(-spread_rad, spread_rad)
			var ry: float = randf_range(-spread_rad, spread_rad)
			dir = (dir + camera.global_transform.basis.x * rx + camera.global_transform.basis.y * ry).normalized()

		var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 200.0)
		query.collision_mask = 1 | 8
		query.collide_with_areas = false
		query.hit_from_inside = false
		query.exclude = [get_rid()]
		var result: Dictionary = space_state.intersect_ray(query)
		if not result.is_empty():
			var hit_pos: Vector3 = result["position"]
			var hit_normal: Vector3 = result.get("normal", Vector3.UP)
			var dist: float = origin.distance_to(hit_pos)
			var collider: Object = result["collider"]
			if collider:
				if collider.has_method("on_bullet_hit_ballistic"):
					var was_alive: bool = true
					var owner_npc_v: Variant = collider.get("owner_npc") if "owner_npc" in collider else null
					if owner_npc_v is SabronisNPCAgent:
						was_alive = (owner_npc_v as SabronisNPCAgent).hp > 0.0
					var hit_res: Variant = collider.call("on_bullet_hit_ballistic", w_data.base_damage, hit_pos, dir, caliber_scale, dist)
					var mult: float = float(collider.get("damage_multiplier")) if "damage_multiplier" in collider else 1.0
					var b_name: String = str(collider.get("bone_name")) if "bone_name" in collider else ""
					var reported_dmg: float = w_data.base_damage * mult
					var is_hs: bool = (b_name == "Head")
					if hit_res is Dictionary and not (hit_res as Dictionary).is_empty():
						var hd: Dictionary = hit_res as Dictionary
						reported_dmg = float(hd.get("damage", reported_dmg))
						is_hs = bool(hd.get("is_headshot", is_hs))
					target_hit.emit(reported_dmg, dist, hit_pos, is_hs)
					if was_alive and owner_npc_v is SabronisNPCAgent and (owner_npc_v as SabronisNPCAgent).hp <= 0.0:
						target_killed.emit(is_hs)
				elif collider.has_method("on_bullet_hit"):
					collider.call("on_bullet_hit", w_data.base_damage, hit_pos, dist)
					target_hit.emit(w_data.base_damage, dist, hit_pos, false)
					if collider is FiringRangeTarget:
						if SabronisVFX:
							SabronisVFX.spawn_bullet_impact(hit_pos, hit_normal, "metal", caliber_scale)
						if SabronisAudio:
							SabronisAudio.play_bullet_impact_3d("metal", hit_pos)
				else:
					var surf: String = SabronisAudio.classify_surface(collider)
					if SabronisVFX:
						SabronisVFX.spawn_bullet_impact(hit_pos, hit_normal, surf, caliber_scale)
					if SabronisAudio:
						SabronisAudio.play_bullet_impact_3d(surf, hit_pos)

	var rec_v: float = float(weapon_assembler.final_stats.get("final_recoil_v", 4.0))
	var rec_h: float = float(weapon_assembler.final_stats.get("final_recoil_h", 2.0))
	var stance_mult: float = 0.72 if _is_crouching else 1.0
	var ads_mult: float = 0.80 if _is_ads else 1.0
	_recoil_offset.y += deg_to_rad(rec_v * 0.38 * stance_mult * ads_mult)
	_recoil_offset.x += deg_to_rad(randf_range(-rec_h, rec_h) * 0.25 * stance_mult * ads_mult)


func set_firing(active: bool) -> void:
	if _is_dying:
		_is_firing = false
		_semi_lock = false
		return
	if active and _inspect_active:
		cancel_inspect_action()
	if active and _med_active:
		cancel_medical_action()
	_is_firing = active
	if not active:
		_semi_lock = false


func set_sprint_held(active: bool) -> void:
	_sprint_held = active


func toggle_sprint() -> void:
	_sprint_held = not _sprint_held


func is_sprint_armed() -> bool:
	return _sprint_held


func is_sprinting_active() -> bool:
	return _is_sprinting


func trigger_jump() -> void:
	if is_ui_blocking() or not is_on_floor():
		return
	if limb_health and limb_health.get_broken_leg_count() >= 2:
		interact_feedback.emit("2 Kaki Patah: Tidak Bisa Berdiri/Lompat!", false)
		return
	if is_prone:
		if not _can_stand_up(STAND_COLLIDER_HEIGHT):
			return
		set_prone(false)
		return
	if _is_crouching:
		if not _can_stand_up(STAND_COLLIDER_HEIGHT):
			return
		_is_crouching = false
		if operator_stress:
			operator_stress.is_crouching = false
		crouch_changed.emit(false)
	velocity.y = jump_velocity
	if viewmodel_motion and weapon_assembler:
		var weight: float = float(weapon_assembler.final_stats.get("total_weight", 3.0))
		viewmodel_motion.trigger_jump_impulse(weight)


func toggle_ads() -> void:
	_is_ads = not _is_ads
	ads_changed.emit(_is_ads)


func set_ads(active: bool) -> void:
	if _is_dying:
		_is_ads = false
		ads_changed.emit(false)
		return
	if active and _inspect_active:
		cancel_inspect_action()
	_is_ads = active
	ads_changed.emit(_is_ads)


func _can_stand_up(target_height: float = STAND_COLLIDER_HEIGHT) -> bool:
	if not is_inside_tree():
		return true
	var world := get_world_3d()
	if not world:
		return true
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state
	var base_y: float = PRONE_COLLIDER_HEIGHT - 0.08 if is_prone else (CROUCH_COLLIDER_HEIGHT - 0.10)
	var from_pos: Vector3 = global_position + Vector3(0.0, maxf(0.25, base_y), 0.0)
	var to_pos: Vector3 = global_position + Vector3(0.0, target_height + 0.05, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	return space_state.intersect_ray(q).is_empty()


func toggle_crouch() -> void:
	if limb_health and limb_health.get_broken_leg_count() >= 2:
		interact_feedback.emit("2 Kaki Patah: Terpaksa Tiarap (Prone)!", false)
		set_prone(true)
		return
	if is_prone:
		if not _can_stand_up(CROUCH_COLLIDER_HEIGHT):
			return
		set_prone(false)
		_is_crouching = true
		if operator_stress:
			operator_stress.is_crouching = true
		crouch_changed.emit(true)
		return
	if _is_crouching and not _can_stand_up(STAND_COLLIDER_HEIGHT):
		return
	_is_crouching = not _is_crouching
	if operator_stress:
		operator_stress.is_crouching = _is_crouching
	crouch_changed.emit(_is_crouching)


func set_prone(enabled: bool) -> void:
	if not enabled and limb_health and limb_health.get_broken_leg_count() >= 2:
		return
	if not enabled and is_prone and not _can_stand_up(STAND_COLLIDER_HEIGHT):
		return
	if is_prone == enabled:
		return
	is_prone = enabled
	if is_prone:
		if _is_crouching:
			_is_crouching = false
			crouch_changed.emit(false)
		if _is_sprinting:
			_is_sprinting = false
			sprint_changed.emit(false)
		if operator_stress:
			operator_stress.is_crouching = true
	else:
		if operator_stress:
			operator_stress.is_crouching = _is_crouching
	prone_changed.emit(is_prone)


func toggle_prone() -> void:
	if is_prone:
		if limb_health and limb_health.get_broken_leg_count() >= 2:
			interact_feedback.emit("2 Kaki Patah: Tidak Bisa Berdiri!", false)
			return
		set_prone(false)
	else:
		set_prone(true)


func set_lean(dir: int) -> void:
	var clamped: int = clampi(dir, -1, 1)
	if lean_dir == clamped:
		return
	lean_dir = clamped
	lean_changed.emit(lean_dir)


func toggle_lean(dir: int) -> void:
	var clamped: int = clampi(dir, -1, 1)
	if clamped == 0 or lean_dir == clamped:
		set_lean(0)
	else:
		set_lean(clamped)


func get_lean_dir() -> int:
	return lean_dir


func trigger_reload() -> void:
	if not weapon_assembler or not weapon_assembler.current_weapon_data:
		return
	if weapon_assembler.is_reloading() or weapon_assembler.is_equipping():
		return
	var w_id: String = weapon_assembler.current_weapon_data.id
	var cap: int = int(weapon_assembler.final_stats.get("mag_capacity", 30))
	if int(_weapon_states[w_id]["ammo"]) >= cap:
		return
	_is_ads = false
	ads_changed.emit(false)
	if GameState and GameState.session_mode == "raid" and not _current_ammo_key.is_empty():
		var res_mags: int = int(_slot_reserve_mags.get(_current_ammo_key, DEFAULT_RESERVE_MAGS))
		if res_mags <= 0:
			interact_feedback.emit("Peluru cadangan habis! Gunakan Ammo Box.", false)
			return
	var tier: int = operator_stress.tremor_tier if operator_stress else 0
	weapon_assembler.start_procedural_reload(tier)


func _on_stress_tier_changed(new_tier: int, old_tier: int) -> void:
	if weapon_assembler:
		weapon_assembler.set_tremor_level(new_tier)
		if old_tier >= 1 and new_tier == 0:
			weapon_assembler.trigger_grip_tighten()


func _on_reload_finished() -> void:
	if not weapon_assembler or not weapon_assembler.current_weapon_data:
		return
	var w_id: String = weapon_assembler.current_weapon_data.id
	var cap: int = int(weapon_assembler.final_stats.get("mag_capacity", 30))
	_weapon_states[w_id]["ammo"] = cap
	if not _current_ammo_key.is_empty():
		_slot_ammo[_current_ammo_key] = cap
		if GameState and GameState.session_mode == "raid":
			var res_mags: int = int(_slot_reserve_mags.get(_current_ammo_key, DEFAULT_RESERVE_MAGS))
			_slot_reserve_mags[_current_ammo_key] = maxi(0, res_mags - 1)
	ammo_changed.emit(cap, cap)


func _on_stats_updated(stats: Dictionary) -> void:
	var w_id: String = str(stats.get("weapon_id", ""))
	if w_id.is_empty() or not _weapon_states.has(w_id):
		return
	var cap: int = int(stats.get("mag_capacity", 30))
	_weapon_states[w_id]["ammo"] = mini(int(_weapon_states[w_id]["ammo"]), cap)
	if not _current_ammo_key.is_empty():
		_slot_ammo[_current_ammo_key] = int(_weapon_states[w_id]["ammo"])
	ammo_changed.emit(int(_weapon_states[w_id]["ammo"]), cap)
	weapon_switched.emit(w_id, stats)


func sync_from_gamestate_loadout() -> void:
	if not GameState or not weapon_assembler:
		return
	# Save current slot ammo before switching
	if not _current_ammo_key.is_empty() and weapon_assembler.current_weapon_data:
		var cur_wid: String = weapon_assembler.current_weapon_data.id
		if _weapon_states.has(cur_wid):
			_slot_ammo[_current_ammo_key] = int(_weapon_states[cur_wid]["ammo"])

	var wid: String = GameState.active_weapon_id
	if wid.is_empty():
		_current_ammo_key = ""
		_current_weapon_atts.clear()
		weapon_assembler.unequip_weapon()
		_update_viewmodel_visibility()
		ammo_changed.emit(0, 0)
		weapon_switched.emit("", {"display_name": "UNARMED", "fire_mode": "SAFE"})
		return

	var w: WeaponBaseData = WeaponCatalog.get_weapon(wid)
	if not w:
		_current_ammo_key = ""
		_current_weapon_atts.clear()
		weapon_assembler.unequip_weapon()
		_update_viewmodel_visibility()
		return
	var active_slot: String = GameState.active_weapon_slot
	var slot_d: Dictionary = GameState.equipment.get(active_slot, {}) as Dictionary
	var slot_uid: String = str(slot_d.get("uid", ""))
	var next_ammo_key: String = "%s:%s:%s" % [active_slot, wid, slot_uid]
	var atts: Dictionary = GameState.active_attachments.duplicate()

	# Skip redundant re-equip when only armor/helmet/backpack/other slots changed (prevents cancelling active reload)
	if next_ammo_key == _current_ammo_key and weapon_assembler.current_weapon_data != null and weapon_assembler.current_weapon_data.id == wid and atts == _current_weapon_atts:
		_update_viewmodel_visibility()
		return

	_current_ammo_key = next_ammo_key
	_current_weapon_atts = atts.duplicate(true)
	if not _slot_reserve_mags.has(_current_ammo_key):
		_slot_reserve_mags[_current_ammo_key] = DEFAULT_RESERVE_MAGS
	_weapon_states[wid] = {
		"ammo": w.base_mag_capacity,
		"attachments": atts
	}
	weapon_assembler.equip_weapon(wid, atts, true)
	var cap: int = int(weapon_assembler.final_stats.get("mag_capacity", w.base_mag_capacity))
	var saved_ammo: int = int(_slot_ammo.get(_current_ammo_key, cap))
	saved_ammo = clampi(saved_ammo, 0, cap)
	_weapon_states[wid]["ammo"] = saved_ammo
	_slot_ammo[_current_ammo_key] = saved_ammo
	_update_viewmodel_visibility()
	ammo_changed.emit(saved_ammo, cap)


func _on_gamestate_loadout_changed() -> void:
	_sync_armor_broken_indicator()
	if GameState and GameState.session_mode != "firing_range":
		sync_from_gamestate_loadout()
		_enforce_limb_penalties()


func switch_weapon_slot(slot_name: String) -> void:
	if not GameState or GameState.session_mode == "firing_range":
		return
	var b_arms: int = limb_health.get_broken_arm_count() if limb_health else 0
	if b_arms >= 2:
		interact_feedback.emit("2 Tangan Patah: Tidak Bisa Pegang Senjata!", false)
		return
	if b_arms == 1 and slot_name != "slot_pistol":
		interact_feedback.emit("1 Tangan Patah: Hanya Bisa Pistol!", false)
		return
	var sd: Variant = GameState.equipment.get(slot_name, {})
	if not (sd is Dictionary) or (sd as Dictionary).is_empty():
		interact_feedback.emit("Slot %s kosong!" % slot_name.replace("slot_", "").to_upper(), false)
		return
	if GameState.active_weapon_slot == slot_name and weapon_assembler and weapon_assembler.current_weapon_data != null:
		return
	_is_ads = false
	ads_changed.emit(false)
	GameState.switch_active_weapon_slot(slot_name)


func switch_next_weapon() -> void:
	if GameState and GameState.session_mode != "firing_range":
		var equipped_slots: Array[String] = []
		for s in GameState.WEAPON_SLOTS:
			var sd: Variant = GameState.equipment.get(s, {})
			if sd is Dictionary and not (sd as Dictionary).is_empty():
				equipped_slots.append(s)
		if equipped_slots.size() <= 1:
			interact_feedback.emit("Hanya 1 senjata di Loadout" if equipped_slots.size() == 1 else "Slot senjata kosong!", false)
			return
		var idx: int = equipped_slots.find(GameState.active_weapon_slot)
		var next_slot: String = equipped_slots[(idx + 1) % equipped_slots.size()]
		switch_weapon_slot(next_slot)
		return
	var all_wpns := WeaponCatalog.get_all_weapons()
	if all_wpns.is_empty():
		return
	_weapon_index = (_weapon_index + 1) % all_wpns.size()
	equip_weapon_by_index(_weapon_index)


func equip_weapon_by_id(weapon_id: String) -> void:
	var all_wpns := WeaponCatalog.get_all_weapons()
	for i in range(all_wpns.size()):
		if all_wpns[i].id == weapon_id:
			_weapon_index = i
			equip_weapon_by_index(i)
			return


func equip_weapon_by_index(idx: int) -> void:
	var all_wpns := WeaponCatalog.get_all_weapons()
	if idx < 0 or idx >= all_wpns.size():
		return
	_weapon_index = idx
	_is_ads = false
	ads_changed.emit(false)
	var w: WeaponBaseData = all_wpns[idx]
	var saved_atts: Dictionary = _weapon_states[w.id]["attachments"]
	weapon_assembler.equip_weapon(w.id, saved_atts)
	_update_viewmodel_visibility()


func set_weapon_attachment(slot: String, attachment_id: String) -> void:
	if not weapon_assembler or not weapon_assembler.current_weapon_data:
		return
	var w_id: String = weapon_assembler.current_weapon_data.id
	weapon_assembler.attach_part(slot, attachment_id, true)
	_weapon_states[w_id]["attachments"] = weapon_assembler.equipped_attachments.duplicate()


func get_current_ammo() -> int:
	if not weapon_assembler or not weapon_assembler.current_weapon_data:
		return 0
	var w_id: String = weapon_assembler.current_weapon_data.id
	if _weapon_states.has(w_id):
		return int(_weapon_states[w_id]["ammo"])
	return 0


# ---------------------------------------------------------------------------
# PHASE 11: 7-LIMB HEALTH, FULL-BODY OPERATOR, PENALTIES & TIMED MEDS
# ---------------------------------------------------------------------------

func _setup_limb_health_system() -> void:
	limb_health = get_node_or_null("LimbHealthSystem") as LimbHealthSystemScript
	if not limb_health:
		limb_health = LimbHealthSystemScript.new()
		limb_health.name = "LimbHealthSystem"
		add_child(limb_health)
	limb_health.reset_full_health()
	max_hp = limb_health.get_total_max_hp()
	hp = limb_health.get_total_hp()
	if not limb_health.limbs_changed.is_connected(_on_limbs_changed):
		limb_health.limbs_changed.connect(_on_limbs_changed)
	if not limb_health.status_changed.is_connected(_on_limb_status_changed):
		limb_health.status_changed.connect(_on_limb_status_changed)
	if not limb_health.vital_limb_destroyed.is_connected(_on_vital_limb_destroyed):
		limb_health.vital_limb_destroyed.connect(_on_vital_limb_destroyed)


func _on_limbs_changed(_limbs: Dictionary, total_hp: float, total_max_hp: float) -> void:
	hp = total_hp
	max_hp = total_max_hp
	condition_changed.emit(hp, max_hp, stamina, max_stamina)


func _on_limb_status_changed(_flags: Dictionary) -> void:
	_enforce_limb_penalties()


func _on_vital_limb_destroyed(limb_name: String) -> void:
	_handle_player_death(limb_name)


func _handle_player_death(fatal_limb: String) -> void:
	if _is_dying:
		return
	if _med_active:
		cancel_medical_action(true)
	if _inspect_active:
		cancel_inspect_action()
	if GameState and GameState.session_mode == "raid":
		_is_dying = true
		set_firing(false)
		set_ads(false)
		reset_touch_ids()
		external_ui_open = true
		_pending_kia_reason = "KIA — %s HANCUR" % ("KEPALA" if fatal_limb == "head" else "DADA")
		_update_viewmodel_visibility()
		if weapon_assembler:
			weapon_assembler.visible = false
		if pov_hand_controller and pov_hand_controller.is_active:
			pov_hand_controller.stop_action(true)
		if death_cinematic:
			if _fullbody_root and is_instance_valid(_fullbody_root):
				_fullbody_root.visible = true
			if _fullbody_anim and is_instance_valid(_fullbody_anim):
				_fullbody_anim.active = true
			death_cinematic.start_death_cinematic(self, camera, _fullbody_root, _fullbody_skeleton, _fullbody_anim, fatal_limb, _last_hit_direction)
		else:
			var summary: Dictionary = GameState.trigger_kia(_pending_kia_reason)
			kia_triggered.emit(summary)
	else:
		if SabronisAudio:
			SabronisAudio.set_death_muffle(false)
		if limb_health:
			limb_health.reset_full_health()
		hp = max_hp
		interact_feedback.emit("HP dipulihkan (Test Range Respawn)", false)
		condition_changed.emit(hp, max_hp, stamina, max_stamina)


func _enforce_limb_penalties() -> void:
	if not limb_health:
		return
	var b_legs: int = limb_health.get_broken_leg_count()
	var b_arms: int = limb_health.get_broken_arm_count()

	if b_legs >= 2 and not is_prone:
		set_prone(true)
		interact_feedback.emit("2 Kaki Patah: Terpaksa Tiarap (Prone)!", false)

	if b_arms >= 2:
		if not _arms_disabled_unequipped:
			_arms_disabled_unequipped = true
			set_firing(false)
			set_ads(false)
			if weapon_assembler:
				weapon_assembler.unequip_weapon()
			_update_viewmodel_visibility()
			interact_feedback.emit("2 Tangan Patah: Tidak Bisa Pegang Senjata!", false)
	elif b_arms == 1:
		var was_disabled: bool = _arms_disabled_unequipped
		_arms_disabled_unequipped = false
		if GameState and GameState.session_mode != "firing_range":
			var cur_slot: String = GameState.active_weapon_slot
			if cur_slot != "slot_pistol":
				var pistol_d: Variant = GameState.equipment.get("slot_pistol", {})
				if pistol_d is Dictionary and not (pistol_d as Dictionary).is_empty():
					GameState.switch_active_weapon_slot("slot_pistol")
					interact_feedback.emit("1 Tangan Patah: Pindah ke Pistol!", false)
				else:
					if weapon_assembler:
						weapon_assembler.unequip_weapon()
					_update_viewmodel_visibility()
					interact_feedback.emit("1 Tangan Patah: Hanya Bisa Pistol (Slot Pistol Kosong)!", false)
			elif was_disabled:
				sync_from_gamestate_loadout()
		_update_viewmodel_visibility()
	else:
		if _arms_disabled_unequipped:
			_arms_disabled_unequipped = false
			if GameState and GameState.session_mode != "firing_range":
				sync_from_gamestate_loadout()
			else:
				equip_weapon_by_index(_weapon_index)
			_update_viewmodel_visibility()


func _setup_fullbody_operator() -> void:
	if _fullbody_root and is_instance_valid(_fullbody_root):
		return
	var glb_path := "res://assets/characters/operator_player_fullbody.glb"
	if not ResourceLoader.exists(glb_path):
		return
	var ps: PackedScene = load(glb_path) as PackedScene
	if not ps:
		return
	_fullbody_root = Node3D.new()
	_fullbody_root.name = "FullBodyRoot"
	_fullbody_root.position = Vector3(0.0, 0.0, 0.14)
	add_child(_fullbody_root)

	var body_inst: Node = ps.instantiate()
	_fullbody_root.add_child(body_inst)

	# Hide head & arm-mounted gear in 1st-person so only torso, belt, holster, legs & boots render cleanly
	var hide_fp_meshes := {
		"Operator_Head_Base": true,
		"Operator_Head_Goggles_Frame": true,
		"Operator_Head_Goggles_Lens": true,
		"Operator_Head_Headset_Band": true,
		"Operator_Head_Headset_Cups": true,
		"Operator_Gear_ElbowPad_L": true,
		"Operator_Gear_ElbowPad_R": true,
		"Operator_Gear_WatchBand_L": true,
		"Operator_Gear_WatchDial_L": true
	}
	var stack: Array[Node] = [body_inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if hide_fp_meshes.has(mi.name):
				mi.visible = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif n is Skeleton3D and _fullbody_skeleton == null:
			_fullbody_skeleton = n as Skeleton3D
		elif n is AnimationPlayer and _fullbody_anim == null:
			_fullbody_anim = n as AnimationPlayer
		for ch in n.get_children():
			stack.append(ch)

	if _fullbody_anim:
		for aname in ["Idle", "Walk", "Run", "Crouch_Idle", "Crouch_Walk", "Prone_Idle", "Prone_Crawl", "Aim_Shoot"]:
			if _fullbody_anim.has_animation(aname):
				var a_res: Animation = _fullbody_anim.get_animation(aname)
				if a_res:
					a_res.loop_mode = Animation.LOOP_LINEAR

	_fullbody_hide_bone_ids = PackedInt32Array()
	if _fullbody_skeleton:
		for bname in ["Neck", "Head", "Shoulder_L", "UpperArm_L", "Shoulder_R", "UpperArm_R"]:
			var bid: int = _fullbody_skeleton.find_bone(bname)
			if bid >= 0:
				_fullbody_hide_bone_ids.append(bid)
		_apply_fullbody_fp_bone_mask()


func _apply_fullbody_fp_bone_mask() -> void:
	if not _fullbody_skeleton or not is_instance_valid(_fullbody_skeleton):
		return
	var tiny := Vector3(0.001, 0.001, 0.001)
	for bid in _fullbody_hide_bone_ids:
		_fullbody_skeleton.set_bone_pose_scale(bid, tiny)


func _update_fullbody_operator(delta: float, horiz_speed: float) -> void:
	if not _fullbody_root or not is_instance_valid(_fullbody_root):
		return
	# V19 Mobile GPU/CPU Optimization: hide 22k-tri skinned fullbody mesh & pause animation
	# during normal forward FP view; show immediately when looking down at legs or in death cinematic.
	var show_fp_body: bool = (_is_dying or is_prone or _pitch < -0.68)
	if _fullbody_root.visible != show_fp_body:
		_fullbody_root.visible = show_fp_body
	if _fullbody_anim and is_instance_valid(_fullbody_anim):
		if _fullbody_anim.active != show_fp_body:
			_fullbody_anim.active = show_fp_body
	if not show_fp_body:
		if _hit_react_timer > 0.0:
			_hit_react_timer = maxf(0.0, _hit_react_timer - delta)
		if _aim_shoot_timer > 0.0:
			_aim_shoot_timer = maxf(0.0, _aim_shoot_timer - delta)
		return
	# operator_player_fullbody.glb faces -Z (same forward axis as Camera3D at rotation.y = _yaw)
	var back_offset: float = 0.14
	if is_prone:
		back_offset = 0.42
	elif _is_crouching:
		back_offset = 0.24
	var back_dir: Vector3 = Basis(Vector3.UP, _yaw).z
	_fullbody_root.position = Vector3(back_dir.x * back_offset, 0.0, back_dir.z * back_offset)
	_fullbody_root.rotation = Vector3(0.0, _yaw, 0.0)

	if _hit_react_timer > 0.0:
		_hit_react_timer = maxf(0.0, _hit_react_timer - delta)
	if _aim_shoot_timer > 0.0:
		_aim_shoot_timer = maxf(0.0, _aim_shoot_timer - delta)

	if _fullbody_anim and is_instance_valid(_fullbody_anim):
		var target_anim: String = "Idle"
		if _hit_react_timer > 0.0 and _fullbody_anim.has_animation("Hit_React"):
			target_anim = "Hit_React"
		elif is_prone:
			target_anim = "Prone_Crawl" if horiz_speed > 0.2 else "Prone_Idle"
		elif _is_crouching:
			target_anim = "Crouch_Walk" if horiz_speed > 0.25 else "Crouch_Idle"
		elif _is_sprinting and horiz_speed > 2.5:
			target_anim = "Run"
		elif _aim_shoot_timer > 0.0 or _is_ads:
			target_anim = "Aim_Shoot" if horiz_speed < 0.35 else "Walk"
		elif horiz_speed > 0.25:
			target_anim = "Walk"

		if _fullbody_anim.has_animation(target_anim) and (target_anim != _fullbody_cur_anim or not _fullbody_anim.is_playing()):
			_fullbody_cur_anim = target_anim
			_fullbody_anim.play(target_anim, 0.12)

	# FP bone mask already applied once per render frame in _process() (avoid double bone-scale work)


func is_medical_action_active() -> bool:
	return _med_active


func start_medical_action(item_id: String, grid_name: String = "", uid: String = "") -> bool:
	if _is_dying:
		return false
	if _inspect_active:
		cancel_inspect_action()
	if _med_active:
		interact_feedback.emit("Sedang menggunakan item medis...", false)
		return false
	var item: ItemData = ItemCatalog.get_item(item_id) if ItemCatalog else null
	if not item or not item.is_consumable:
		return false
	if grid_name.is_empty() or uid.is_empty():
		if InventoryManager:
			for gp in [["pocket", InventoryManager.pocket_grid], ["rig", InventoryManager.rig_grid], ["backpack", InventoryManager.backpack_grid]]:
				var gname: String = gp[0]
				var g: Dictionary = gp[1]
				for ev in g.get("items", []):
					if ev is Dictionary and str((ev as Dictionary).get("item_id", "")) == item_id:
						grid_name = gname
						uid = str((ev as Dictionary).get("uid", ""))
						break
				if not uid.is_empty():
					break
	if grid_name.is_empty() or uid.is_empty():
		return false

	_med_active = true
	_notify_bots_tactical_noise("medkit", 22.0)
	_med_item_id = item_id
	_med_grid_name = grid_name
	_med_uid = uid
	_med_item_name = item.display_name
	_med_elapsed = 0.0
	_med_duration = maxf(0.4, item.use_time_sec)
	set_firing(false)
	set_ads(false)
	if _is_sprinting:
		_is_sprinting = false
		sprint_changed.emit(false)
	_update_viewmodel_visibility()
	if pov_hand_controller:
		pov_hand_controller.play_med_action(item_id, item.med_role, _med_duration)
	med_action_progress.emit(true, _med_item_name, 0.0)
	return true


func cancel_medical_action(silent: bool = false) -> void:
	if not _med_active:
		return
	var prev_name: String = _med_item_name
	_med_active = false
	_med_item_id = ""
	_med_grid_name = ""
	_med_uid = ""
	_med_item_name = ""
	_med_elapsed = 0.0
	if pov_hand_controller and pov_hand_controller.current_kind == "med":
		pov_hand_controller.stop_action(true)
	_update_viewmodel_visibility()
	med_action_progress.emit(false, "", 0.0)
	if not silent:
		interact_feedback.emit("Penggunaan %s dibatalkan!" % prev_name, false)


func _update_medical_action(delta: float) -> void:
	if not _med_active:
		return
	_med_elapsed += delta
	var prog: float = clampf(_med_elapsed / maxf(0.1, _med_duration), 0.0, 1.0)
	med_action_progress.emit(true, _med_item_name, prog)
	if prog >= 1.0:
		var fin_id: String = _med_item_id
		var fin_grid: String = _med_grid_name
		var fin_uid: String = _med_uid
		var fin_name: String = _med_item_name
		_med_active = false
		_med_item_id = ""
		_med_grid_name = ""
		_med_uid = ""
		_med_item_name = ""
		_med_elapsed = 0.0
		if pov_hand_controller and pov_hand_controller.current_kind == "med":
			pov_hand_controller.stop_action(false)
		_update_viewmodel_visibility()
		med_action_progress.emit(false, "", 0.0)

		if not InventoryManager:
			return
		var g: Dictionary = InventoryManager.get_grid_by_name(fin_grid)
		if g.is_empty() or InventoryManager.get_item_by_uid(g, fin_uid).is_empty():
			interact_feedback.emit("Item %s sudah tidak ada di tas!" % fin_name, false)
			return
		var item: ItemData = ItemCatalog.get_item(fin_id) if ItemCatalog else null
		if not item:
			return
		var removed: Dictionary = InventoryManager.remove_item_from_grid(g, fin_uid, 1)
		if removed.is_empty():
			return
		var res_msg: String = "Digunakan: %s" % fin_name
		if limb_health:
			var med_res: Dictionary = limb_health.apply_medical_effect(item.med_role, item.usable_effect)
			var m_txt: String = str(med_res.get("message", ""))
			if not m_txt.is_empty():
				res_msg = "%s — %s" % [fin_name, m_txt]
		if item.restore_stamina > 0.0:
			stamina = minf(max_stamina, stamina + item.restore_stamina)
			if stamina >= 15.0:
				_sprint_exhausted = false
		if item.reduce_stress > 0.0 and operator_stress:
			operator_stress.reduce_stress(item.reduce_stress)
		condition_changed.emit(hp, max_hp, stamina, max_stamina)
		interact_feedback.emit(res_msg, true)


func trigger_smart_quick_med() -> bool:
	if is_ui_blocking() or not InventoryManager:
		return false
	if _med_active:
		cancel_medical_action()
		return false
	var roles: Array[String] = []
	if limb_health:
		if limb_health.has_bleeding():
			roles = ["bandage", "medkit"]
		elif limb_health.has_blacked_limb():
			roles = ["surgical", "medkit"]
		elif limb_health.has_fracture():
			roles = ["splint", "surgical", "painkiller", "stim"]
		elif limb_health.get_total_hp() < limb_health.get_total_max_hp() - 1.0:
			roles = ["medkit", "stim", "bandage"]
		elif limb_health.get_broken_leg_count() > 0:
			roles = ["painkiller", "stim"]
		else:
			roles = ["medkit", "bandage", "painkiller", "stim", "splint", "surgical"]
	else:
		roles = ["medkit", "bandage", "painkiller", "stim"]

	var found: Dictionary = InventoryManager.find_carry_medical_by_roles(roles)
	if found.is_empty():
		interact_feedback.emit("Tidak ada item medis di Saku/Rig/Ransel!", false)
		return false
	return start_medical_action(str(found["item_id"]), str(found["grid_name"]), str(found["uid"]))


func _setup_death_cinematic() -> void:
	if death_cinematic != null:
		return
	death_cinematic = PlayerDeathCinematicScript.new()
	death_cinematic.name = "PlayerDeathCinematic"
	add_child(death_cinematic)
	death_cinematic.cinematic_started.connect(_on_death_cinematic_started)
	death_cinematic.cinematic_finished.connect(_on_death_cinematic_finished)


func _on_death_cinematic_started(duration: float) -> void:
	death_cinematic_started.emit(duration)


func _on_death_cinematic_finished(_fatal_limb: String) -> void:
	if GameState:
		var summary: Dictionary = GameState.trigger_kia(_pending_kia_reason if not _pending_kia_reason.is_empty() else "KIA")
		kia_triggered.emit(summary)


func _setup_pov_hand_controller() -> void:
	if pov_hand_controller != null or not camera:
		return
	pov_hand_controller = POVHandActionControllerScript.new()
	pov_hand_controller.name = "POVHandActionController"
	camera.add_child(pov_hand_controller)
	pov_hand_controller.action_finished.connect(_on_pov_hand_action_finished)
	pov_hand_controller.inspect_banner_changed.connect(_on_pov_inspect_banner_changed)
	pov_hand_controller.stim_flash_triggered.connect(_on_pov_stim_flash_triggered)
	pov_hand_controller.camera_nudge_requested.connect(_on_pov_camera_nudge)


func _on_pov_hand_action_finished(action_kind: String, _item_id: String, _cancelled: bool) -> void:
	if action_kind == "inspect":
		_inspect_active = false
		_update_viewmodel_visibility()


func _on_pov_inspect_banner_changed(active: bool, display_name: String) -> void:
	inspect_banner_changed.emit(active, display_name)


func _on_pov_stim_flash_triggered() -> void:
	stim_flash_triggered.emit()


func _on_pov_camera_nudge(pitch_deg: float, roll_deg: float) -> void:
	_add_cam_punch(pitch_deg, 0.0, roll_deg)


func start_inspect_action(item_id: String) -> bool:
	if _is_dying or _med_active or not pov_hand_controller:
		return false
	if not pov_hand_controller.is_red_inspect_item(item_id):
		return false
	_inspect_active = true
	set_firing(false)
	set_ads(false)
	_update_viewmodel_visibility()
	return pov_hand_controller.play_red_inspect(item_id)


func cancel_inspect_action() -> void:
	if not _inspect_active:
		return
	_inspect_active = false
	if pov_hand_controller and pov_hand_controller.current_kind == "inspect":
		pov_hand_controller.stop_action(true)
	_update_viewmodel_visibility()
