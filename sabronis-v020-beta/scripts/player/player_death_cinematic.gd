extends Node
class_name PlayerDeathCinematic

## Phase 13 (Upgraded): Real Jolt Physics Player Death Ragdoll + Falling Head-Cam.
## Spawns an independent RigidBody3D ragdoll chain (Pelvis, Torso, Head, Arms, Legs)
## connected by ConeTwistJoint3D / PinJoint3D on Layer 8 (128) colliding with World/Map (1 | 16),
## applies directional collapse impulses & torque, tracks the Head RigidBody3D in real-time
## with an Anti-Floor-Clip raycast guard + body thud SFX, and enforces staged timing:
##   0.00s - 0.15s: Hit impact punch + muffle start (screen clear)
##   0.15s - 1.80s: FULL FALL PHASE (eyelid = 0.0, player sees world tilt & hit ground)
##   1.80s - 3.10s: SLOW EYELID CLOSE (1.30s) + deep muffle
##   3.10s+       : Emit cinematic_finished -> smooth KIA RaidSummaryOverlay fade-in.

signal cinematic_started(duration: float)
signal cinematic_finished(fatal_limb: String)
signal body_thud_occurred()

const FALL_PHASE_END := 1.80
const EYELID_CLOSE_START := 1.80
const EYELID_CLOSE_END := 3.10
const TOTAL_CINEMATIC_DURATION := 3.20

const HEAD_EYE_FORWARD_OFFSET := 0.06
const FLOOR_CLEARANCE_M := 0.12
const RAGDOLL_COLLISION_LAYER := 128 # Layer 8
const RAGDOLL_COLLISION_MASK := 1 | 16 # Layer 1 (World) + Layer 5 (Novigrad Map Static)

var is_active: bool = false
var elapsed: float = 0.0
var eyelid_progress: float = 0.0

var _player: CharacterBody3D = null
var _camera: Camera3D = null
var _fullbody_root: Node3D = null
var _ragdoll_root: Node3D = null
var _ragdoll_bodies: Dictionary = {} # String -> RigidBody3D
var _head_body: RigidBody3D = null
var _torso_body: RigidBody3D = null
var _fatal_limb: String = "chest"
var _floor_y: float = 0.0
var _thud_played: bool = false
var _shake_amp: float = 0.0
var _finished_emitted: bool = false
var _saved_player_cols: Array[CollisionShape3D] = []


func _ready() -> void:
	set_physics_process(false)
	set_process(false)


func _exit_tree() -> void:
	reset_cinematic()


func get_head_body() -> RigidBody3D:
	return _head_body


func get_ragdoll_root() -> Node3D:
	return _ragdoll_root


func get_eyelid_progress() -> float:
	return eyelid_progress


func start_death_cinematic(
	player: CharacterBody3D,
	camera: Camera3D,
	fullbody_root: Node3D,
	_skeleton: Skeleton3D,
	anim_player: AnimationPlayer,
	fatal_limb: String,
	impulse_dir: Vector3 = Vector3.ZERO
) -> void:
	if is_active:
		return
	is_active = true
	elapsed = 0.0
	eyelid_progress = 0.0
	_thud_played = false
	_shake_amp = 0.035 # Initial impact punch micro-shake
	_finished_emitted = false
	_player = player
	_camera = camera
	_fullbody_root = fullbody_root
	_fatal_limb = fatal_limb
	_floor_y = player.global_position.y if is_instance_valid(player) else 0.0

	# 1. Disable CharacterBody3D collision & standing CollisionShape3D so ragdoll never clips/explodes
	_saved_player_cols.clear()
	if is_instance_valid(_player):
		_player.collision_layer = 0
		_player.collision_mask = 0
		_player.velocity = Vector3.ZERO
		for ch in _player.get_children():
			if ch is CollisionShape3D:
				var cs := ch as CollisionShape3D
				cs.disabled = true
				_saved_player_cols.append(cs)
	if is_instance_valid(anim_player):
		anim_player.stop()
	if is_instance_valid(_fullbody_root):
		_fullbody_root.visible = false

	# 2. Compute directional collapse impulse (away from bullet if hit, else natural side/back collapse)
	var fall_dir: Vector3 = impulse_dir
	fall_dir.y = 0.0
	if fall_dir.length_squared() < 0.01 and is_instance_valid(_camera):
		var back_v: Vector3 = _camera.global_transform.basis.z
		back_v.y = 0.0
		var side_sign: float = -1.0 if randf() < 0.5 else 1.0
		var side_v: Vector3 = _camera.global_transform.basis.x * side_sign * randf_range(0.55, 0.95)
		side_v.y = 0.0
		fall_dir = (back_v * 0.75 + side_v).normalized()
	if fall_dir.length_squared() < 0.01:
		fall_dir = Vector3(0.75, 0.0, 0.66).normalized()
	else:
		fall_dir = fall_dir.normalized()

	# 3. Spawn real Jolt Physics RigidBody3D ragdoll chain
	_spawn_rigidbody_ragdoll(fall_dir)

	# 4. Audio low-pass muffle ramping across 3.0s + hurt impact SFX
	if SabronisAudio:
		SabronisAudio.set_death_muffle(true, 3.0)
		SabronisAudio.play_sfx("sfx_player_hurt", 0.0, 0.72, 0.80)

	set_physics_process(true)
	set_process(true)
	cinematic_started.emit(TOTAL_CINEMATIC_DURATION)


func _spawn_rigidbody_ragdoll(fall_dir: Vector3) -> void:
	_cleanup_ragdoll()

	var parent_world: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	_ragdoll_root = Node3D.new()
	_ragdoll_root.name = "PlayerDeathRagdollRoot"
	parent_world.add_child(_ragdoll_root)

	# Align ragdoll spawn transform to player's standing position & camera yaw
	var base_pos: Vector3 = _player.global_position if is_instance_valid(_player) else Vector3.ZERO
	var yaw: float = 0.0
	if is_instance_valid(_camera):
		var fwd: Vector3 = -_camera.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			yaw = atan2(-fwd.x, -fwd.z)
	elif is_instance_valid(_player):
		yaw = _player.global_rotation.y
	var base_basis := Basis(Vector3.UP, yaw)
	var base_xf := Transform3D(base_basis, base_pos)

	# Shared dark tactical uniform materials for visible falling limbs (no inner head mesh!)
	var mat_uniform := StandardMaterial3D.new()
	mat_uniform.albedo_color = Color("#2C352E")
	mat_uniform.roughness = 0.85

	var mat_vest := StandardMaterial3D.new()
	mat_vest.albedo_color = Color("#22262A")
	mat_vest.roughness = 0.78

	var mat_glove := StandardMaterial3D.new()
	mat_glove.albedo_color = Color("#181A1D")
	mat_glove.roughness = 0.72

	# 11-part anatomically grounded RigidBody3D ragdoll chain
	var part_specs := [
		{"name": "Pelvis", "pos": Vector3(0.0, 0.94, 0.0), "mass": 18.0, "shape": "capsule", "r": 0.115, "h": 0.26, "mat": mat_uniform, "vis": true},
		{"name": "Torso", "pos": Vector3(0.0, 1.28, 0.0), "mass": 25.0, "shape": "capsule", "r": 0.135, "h": 0.44, "mat": mat_vest, "vis": true},
		{"name": "Head", "pos": Vector3(0.0, 1.62, 0.0), "mass": 5.0, "shape": "sphere", "r": 0.105, "h": 0.21, "mat": null, "vis": false},
		{"name": "UpperArm_L", "pos": Vector3(-0.22, 1.32, 0.0), "mass": 3.5, "shape": "capsule", "r": 0.052, "h": 0.28, "mat": mat_uniform, "vis": true},
		{"name": "LowerArm_L", "pos": Vector3(-0.24, 1.04, 0.0), "mass": 3.0, "shape": "capsule", "r": 0.045, "h": 0.26, "mat": mat_glove, "vis": true},
		{"name": "UpperArm_R", "pos": Vector3(0.22, 1.32, 0.0), "mass": 3.5, "shape": "capsule", "r": 0.052, "h": 0.28, "mat": mat_uniform, "vis": true},
		{"name": "LowerArm_R", "pos": Vector3(0.24, 1.04, 0.0), "mass": 3.0, "shape": "capsule", "r": 0.045, "h": 0.26, "mat": mat_glove, "vis": true},
		{"name": "Thigh_L", "pos": Vector3(-0.10, 0.68, 0.0), "mass": 6.0, "shape": "capsule", "r": 0.072, "h": 0.40, "mat": mat_uniform, "vis": true},
		{"name": "Shin_L", "pos": Vector3(-0.10, 0.28, 0.0), "mass": 4.5, "shape": "capsule", "r": 0.058, "h": 0.40, "mat": mat_glove, "vis": true},
		{"name": "Thigh_R", "pos": Vector3(0.10, 0.68, 0.0), "mass": 6.0, "shape": "capsule", "r": 0.072, "h": 0.40, "mat": mat_uniform, "vis": true},
		{"name": "Shin_R", "pos": Vector3(0.10, 0.28, 0.0), "mass": 4.5, "shape": "capsule", "r": 0.058, "h": 0.40, "mat": mat_glove, "vis": true}
	]

	for spec in part_specs:
		var rb := RigidBody3D.new()
		rb.name = str(spec["name"])
		rb.mass = float(spec["mass"])
		rb.gravity_scale = 1.0
		rb.freeze = false
		rb.sleeping = false
		rb.can_sleep = true
		rb.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		rb.linear_damp = 0.25
		rb.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		rb.angular_damp = 0.50
		rb.collision_layer = RAGDOLL_COLLISION_LAYER
		rb.collision_mask = RAGDOLL_COLLISION_MASK
		rb.contact_monitor = (rb.name == "Head" or rb.name == "Torso")
		rb.max_contacts_reported = 4 if rb.contact_monitor else 0

		var col := CollisionShape3D.new()
		var r: float = float(spec["r"])
		var h: float = float(spec["h"])
		if str(spec["shape"]) == "sphere":
			var sph := SphereShape3D.new()
			sph.radius = r
			col.shape = sph
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = r
			cap.height = h
			col.shape = cap
		rb.add_child(col)

		if bool(spec["vis"]):
			var mi := MeshInstance3D.new()
			var cm := CapsuleMesh.new()
			cm.radius = r * 0.96
			cm.height = h * 0.96
			mi.mesh = cm
			mi.material_override = spec["mat"] as Material
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rb.add_child(mi)

		rb.global_transform = Transform3D(base_basis, base_xf * (spec["pos"] as Vector3))
		_ragdoll_root.add_child(rb)
		_ragdoll_bodies[rb.name] = rb

	_head_body = _ragdoll_bodies.get("Head", null) as RigidBody3D
	_torso_body = _ragdoll_bodies.get("Torso", null) as RigidBody3D

	# Exempt all internal ragdoll self-collisions (zero Jolt explosion)
	var all_rbs: Array = _ragdoll_bodies.values()
	for i in range(all_rbs.size()):
		var a := all_rbs[i] as RigidBody3D
		for j in range(i + 1, all_rbs.size()):
			var b := all_rbs[j] as RigidBody3D
			a.add_collision_exception_with(b)
			b.add_collision_exception_with(a)

	# Connect anatomical joints (ConeTwistJoint3D for torso/neck/shoulders/hips, PinJoint3D for elbows/knees)
	var joint_specs := [
		{"a": "Pelvis", "b": "Torso", "pos": Vector3(0.0, 1.07, 0.0), "type": "cone", "swing": 32.0, "twist": 22.0},
		{"a": "Torso", "b": "Head", "pos": Vector3(0.0, 1.50, 0.0), "type": "cone", "swing": 42.0, "twist": 35.0},
		{"a": "Torso", "b": "UpperArm_L", "pos": Vector3(-0.20, 1.44, 0.0), "type": "cone", "swing": 65.0, "twist": 35.0},
		{"a": "UpperArm_L", "b": "LowerArm_L", "pos": Vector3(-0.23, 1.18, 0.0), "type": "pin"},
		{"a": "Torso", "b": "UpperArm_R", "pos": Vector3(0.20, 1.44, 0.0), "type": "cone", "swing": 65.0, "twist": 35.0},
		{"a": "UpperArm_R", "b": "LowerArm_R", "pos": Vector3(0.23, 1.18, 0.0), "type": "pin"},
		{"a": "Pelvis", "b": "Thigh_L", "pos": Vector3(-0.10, 0.86, 0.0), "type": "cone", "swing": 55.0, "twist": 25.0},
		{"a": "Thigh_L", "b": "Shin_L", "pos": Vector3(-0.10, 0.48, 0.0), "type": "pin"},
		{"a": "Pelvis", "b": "Thigh_R", "pos": Vector3(0.10, 0.86, 0.0), "type": "cone", "swing": 55.0, "twist": 25.0},
		{"a": "Thigh_R", "b": "Shin_R", "pos": Vector3(0.10, 0.48, 0.0), "type": "pin"}
	]
	for js in joint_specs:
		var ba: RigidBody3D = _ragdoll_bodies.get(str(js["a"]), null) as RigidBody3D
		var bb: RigidBody3D = _ragdoll_bodies.get(str(js["b"]), null) as RigidBody3D
		if not ba or not bb:
			continue
		var j: Joint3D
		if str(js["type"]) == "cone":
			var ct := ConeTwistJoint3D.new()
			ct.swing_span = deg_to_rad(float(js.get("swing", 45.0)))
			ct.twist_span = deg_to_rad(float(js.get("twist", 30.0)))
			j = ct
		else:
			j = PinJoint3D.new()
		j.name = "Joint_%s_%s" % [str(js["a"]), str(js["b"])]
		j.global_transform = Transform3D(base_basis, base_xf * (js["pos"] as Vector3))
		j.exclude_nodes_from_collision = true
		_ragdoll_root.add_child(j)
		j.node_a = j.get_path_to(ba)
		j.node_b = j.get_path_to(bb)

	# Apply real directional collapse impulses + rotational torque so the body immediately collapses
	var side_axis: Vector3 = Vector3.UP.cross(fall_dir).normalized()
	if side_axis.length_squared() < 0.01:
		side_axis = Vector3.RIGHT

	var pelvis_rb := _ragdoll_bodies.get("Pelvis", null) as RigidBody3D
	var thigh_l := _ragdoll_bodies.get("Thigh_L", null) as RigidBody3D
	var thigh_r := _ragdoll_bodies.get("Thigh_R", null) as RigidBody3D

	if _torso_body:
		_torso_body.apply_central_impulse(fall_dir * 48.0 + Vector3(0.0, -14.0, 0.0))
		_torso_body.apply_torque_impulse(side_axis * 16.0 + fall_dir * randf_range(-8.0, 8.0))
	if _head_body:
		_head_body.apply_central_impulse(fall_dir * 12.5 + Vector3(0.0, -3.5, 0.0))
		_head_body.apply_torque_impulse(side_axis * 2.8 + Vector3(0.0, randf_range(-1.4, 1.4), 0.0))
	if pelvis_rb:
		pelvis_rb.apply_central_impulse(fall_dir * 22.0 + Vector3(0.0, -16.0, 0.0))
	if thigh_l:
		thigh_l.apply_central_impulse(-fall_dir * 8.0)
	if thigh_r:
		thigh_r.apply_central_impulse(-fall_dir * 6.0)


func _physics_process(delta: float) -> void:
	if not is_active:
		return

	elapsed += delta
	if elapsed < EYELID_CLOSE_START:
		eyelid_progress = 0.0
	else:
		eyelid_progress = clampf((elapsed - EYELID_CLOSE_START) / maxf(0.1, EYELID_CLOSE_END - EYELID_CLOSE_START), 0.0, 1.0)

	# Clamp velocities mildly for anti-explode safety while allowing natural fall
	for rb_var in _ragdoll_bodies.values():
		var rb := rb_var as RigidBody3D
		if not is_instance_valid(rb):
			continue
		if rb.linear_velocity.length() > 10.0:
			rb.linear_velocity = rb.linear_velocity.normalized() * 10.0
		if rb.angular_velocity.length() > 10.0:
			rb.angular_velocity = rb.angular_velocity.normalized() * 10.0

	# Detect first heavy floor impact on Head or Torso -> trigger body thud SFX + micro shake
	if not _thud_played and elapsed > 0.22:
		var hit_floor: bool = false
		if is_instance_valid(_head_body):
			if _head_body.get_contact_count() > 0 or _head_body.global_position.y <= _floor_y + 0.34:
				hit_floor = true
		if not hit_floor and is_instance_valid(_torso_body):
			if _torso_body.get_contact_count() > 0 or _torso_body.global_position.y <= _floor_y + 0.34:
				hit_floor = true
		if hit_floor:
			_thud_played = true
			_shake_amp = 0.045
			if SabronisAudio:
				SabronisAudio.play_sfx("sfx_player_hurt", -2.5, 0.54, 0.64)
			body_thud_occurred.emit()

	_update_head_camera(delta)

	if elapsed >= TOTAL_CINEMATIC_DURATION and not _finished_emitted:
		_finished_emitted = true
		set_physics_process(false)
		set_process(false)
		cinematic_finished.emit(_fatal_limb)


func _update_head_camera(delta: float) -> void:
	if not is_instance_valid(_camera) or not is_instance_valid(_head_body):
		return

	var head_xf: Transform3D = _head_body.global_transform
	var head_fwd: Vector3 = -head_xf.basis.z.normalized()
	var target_pos: Vector3 = head_xf.origin + head_fwd * HEAD_EYE_FORWARD_OFFSET

	# Anti-Floor-Clip Guard: short raycasts downward & along lens forward to keep >= 0.12m clearance
	var world_3d: World3D = _camera.get_world_3d()
	if world_3d and world_3d.direct_space_state:
		var space := world_3d.direct_space_state
		var q_down := PhysicsRayQueryParameters3D.create(head_xf.origin + Vector3(0.0, 0.05, 0.0), target_pos + Vector3(0.0, -0.30, 0.0), RAGDOLL_COLLISION_MASK)
		var hit_down: Dictionary = space.intersect_ray(q_down)
		if not hit_down.is_empty():
			var hit_y: float = (hit_down["position"] as Vector3).y
			target_pos.y = maxf(target_pos.y, hit_y + FLOOR_CLEARANCE_M)

		var q_fwd := PhysicsRayQueryParameters3D.create(head_xf.origin, target_pos + head_fwd * FLOOR_CLEARANCE_M, RAGDOLL_COLLISION_MASK)
		var hit_fwd: Dictionary = space.intersect_ray(q_fwd)
		if not hit_fwd.is_empty():
			var wall_p: Vector3 = hit_fwd["position"] as Vector3
			var wall_n: Vector3 = hit_fwd["normal"] as Vector3
			target_pos = wall_p + wall_n * FLOOR_CLEARANCE_M

	target_pos.y = maxf(target_pos.y, _floor_y + FLOOR_CLEARANCE_M)

	# Decay micro camera shake from impact / floor thud
	if _shake_amp > 0.001:
		target_pos += Vector3(
			randf_range(-_shake_amp, _shake_amp),
			randf_range(-_shake_amp, _shake_amp),
			randf_range(-_shake_amp, _shake_amp)
		)
		_shake_amp = maxf(0.0, _shake_amp - delta * 0.18)

	var target_basis: Basis = head_xf.basis.orthonormalized()
	var alpha: float = clampf(delta * 20.0, 0.0, 1.0)
	var cur_xf: Transform3D = _camera.global_transform
	var next_origin: Vector3 = cur_xf.origin.lerp(target_pos, alpha)
	next_origin.y = maxf(next_origin.y, _floor_y + FLOOR_CLEARANCE_M)
	var next_basis: Basis = cur_xf.basis.orthonormalized().slerp(target_basis, alpha)
	_camera.global_transform = Transform3D(next_basis, next_origin)


func _cleanup_ragdoll() -> void:
	if is_instance_valid(_ragdoll_root):
		_ragdoll_root.queue_free()
	_ragdoll_root = null
	_ragdoll_bodies.clear()
	_head_body = null
	_torso_body = null


func reset_cinematic() -> void:
	is_active = false
	elapsed = 0.0
	eyelid_progress = 0.0
	_thud_played = false
	_shake_amp = 0.0
	_finished_emitted = false
	set_physics_process(false)
	set_process(false)
	_cleanup_ragdoll()
	for cs in _saved_player_cols:
		if is_instance_valid(cs):
			cs.disabled = false
	_saved_player_cols.clear()
	if SabronisAudio:
		SabronisAudio.set_death_muffle(false)
