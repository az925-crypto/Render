extends Node3D
class_name SabronisViewmodelPhysics

## Procedural viewmodel physics: weight/ergo-driven sway & inertia,
## figure-8 walk bob + strafe tilt, low-ready tactical sprint, jump/landing spring,
## and 3-axis weapon+arms unified tremor oscillation (zero hand-to-gun clipping).

var _sway_pos: Vector3 = Vector3.ZERO
var _sway_vel: Vector3 = Vector3.ZERO
var _sway_rot: Vector3 = Vector3.ZERO
var _sway_rot_vel: Vector3 = Vector3.ZERO

var _walk_phase: float = 0.0
var _sprint_phase: float = 0.0
var _sprint_blend: float = 0.0
var _strafe_tilt: float = 0.0

var _impact_y: float = 0.0
var _impact_vel_y: float = 0.0
var _impact_pitch: float = 0.0

var _jitter_time: float = 0.0
var _aim_jitter_rad: Vector2 = Vector2.ZERO


func trigger_jump_impulse(total_weight: float) -> void:
	var mass_scale: float = clampf(total_weight / 3.2, 0.6, 1.5)
	_impact_vel_y += 0.075 / mass_scale
	_impact_pitch += deg_to_rad(-2.2)


func trigger_landing_impact(fall_speed: float, total_weight: float) -> void:
	var mass_scale: float = clampf(total_weight / 3.0, 0.6, 1.6)
	var strength: float = clampf(fall_speed / 8.0, 0.25, 1.4) * mass_scale
	_impact_vel_y -= 0.19 * strength
	_impact_pitch += deg_to_rad(4.8 * strength)


func get_aim_jitter_rad() -> Vector2:
	return _aim_jitter_rad


func update_physics(
	delta: float,
	look_delta: Vector2,
	move_input: Vector2,
	speed_xz: float,
	is_on_floor: bool,
	is_sprinting: bool,
	is_ads: bool,
	is_crouching: bool,
	total_weight: float,
	final_ergo: float,
	tremor_tier: int,
	lean_frac: float = 0.0
) -> void:
	var dt: float = minf(delta, 0.05)
	var ergo_norm: float = clampf(final_ergo / 100.0, 0.0, 1.0)
	var mass_factor: float = clampf(total_weight / 3.1, 0.45, 1.75) * lerpf(1.32, 0.72, ergo_norm)
	var ads_scale: float = 0.25 if is_ads else 1.0

	# 1. Weight-Driven Camera Sway & Inertia (Spring-Damper)
	var target_sway_pos := Vector3(
		clampf(-look_delta.x * 0.0011 * mass_factor, -0.045, 0.045),
		clampf(look_delta.y * 0.0010 * mass_factor, -0.040, 0.040),
		0.0
	) * ads_scale
	var target_sway_rot := Vector3(
		clampf(-look_delta.y * 0.0042 * mass_factor, -0.14, 0.14),
		clampf(-look_delta.x * 0.0046 * mass_factor, -0.16, 0.16),
		clampf(look_delta.x * 0.0038 * mass_factor, -0.14, 0.14)
	) * ads_scale

	var stiffness: float = lerpf(155.0, 95.0, clampf((mass_factor - 0.5) / 1.2, 0.0, 1.0))
	var damping: float = lerpf(19.0, 13.5, clampf((mass_factor - 0.5) / 1.2, 0.0, 1.0))

	_sway_vel += ((target_sway_pos - _sway_pos) * stiffness - _sway_vel * damping) * dt
	_sway_pos += _sway_vel * dt

	_sway_rot_vel += ((target_sway_rot - _sway_rot) * stiffness - _sway_rot_vel * damping) * dt
	_sway_rot += _sway_rot_vel * dt

	# 2. Organic Walk Figure-8 Bob & Strafe Roll
	var bob_pos := Vector3.ZERO
	var bob_rot := Vector3.ZERO
	var moving_on_ground: bool = is_on_floor and speed_xz > 0.2
	if moving_on_ground and not is_sprinting:
		var freq: float = (5.4 if is_crouching else 7.6) * clampf(speed_xz / 3.6, 0.5, 1.25)
		_walk_phase += dt * freq
		var amp: float = (0.65 if is_crouching else 1.0) * ads_scale
		bob_pos.x = sin(_walk_phase) * 0.0085 * amp
		bob_pos.y = (cos(_walk_phase * 2.0) - 1.0) * 0.0045 * amp
		bob_rot.x = cos(_walk_phase * 2.0) * deg_to_rad(0.45) * amp
		bob_rot.z = -sin(_walk_phase) * deg_to_rad(0.65) * amp

	var target_strafe: float = -move_input.x * deg_to_rad(2.5) * ads_scale * (1.0 - _sprint_blend)
	_strafe_tilt = lerpf(_strafe_tilt, target_strafe, clampf(dt * 10.0, 0.0, 1.0))

	# 3. Tactical Sprint (Low-Ready Pose)
	_sprint_blend = move_toward(_sprint_blend, 1.0 if is_sprinting else 0.0, dt * 7.5)
	var sprint_pos := Vector3.ZERO
	var sprint_rot := Vector3.ZERO
	if _sprint_blend > 0.001:
		_sprint_phase += dt * 11.2
		var swing_x: float = sin(_sprint_phase) * 0.022 * mass_factor
		var swing_y: float = absf(cos(_sprint_phase)) * -0.018 * mass_factor
		var swing_roll: float = sin(_sprint_phase) * deg_to_rad(4.2) * mass_factor
		sprint_pos = (Vector3(-0.072, -0.082, 0.040) + Vector3(swing_x, swing_y, 0.0)) * _sprint_blend
		sprint_rot = (Vector3(deg_to_rad(-16.0), deg_to_rad(30.0), deg_to_rad(13.0) + swing_roll)) * _sprint_blend

	# 4. Jump & Landing Impact Spring
	_impact_vel_y += (-_impact_y * 175.0 - _impact_vel_y * 16.0) * dt
	_impact_y = clampf(_impact_y + _impact_vel_y * dt, -0.065, 0.045)
	_impact_pitch = lerpf(_impact_pitch, 0.0, clampf(dt * 10.0, 0.0, 1.0))

	# 5. Unified 3-Axis Operator Stress Tremor (shakes Weapon + Both Arms as one unit)
	_jitter_time += dt
	var tremor_pos := Vector3.ZERO
	var tremor_rot := Vector3.ZERO
	if tremor_tier >= 1:
		var pos_amp: float = 0.0
		var rot_amp: float = 0.0
		match tremor_tier:
			1:
				pos_amp = 0.0011
				rot_amp = 0.0028
			2:
				pos_amp = 0.0024
				rot_amp = 0.0062
			_:
				pos_amp = 0.0044
				rot_amp = 0.0115
		var t_scale: float = 0.60 if is_ads else 1.0
		var ox: float = sin(_jitter_time * 19.7) * 0.6 + cos(_jitter_time * 31.3) * 0.4
		var oy: float = cos(_jitter_time * 23.1) * 0.6 + sin(_jitter_time * 28.9) * 0.4
		var oz: float = sin(_jitter_time * 15.3 + 1.1) * 0.6 + cos(_jitter_time * 34.7) * 0.4
		tremor_pos = Vector3(ox, oy, oz * 0.5) * pos_amp * t_scale
		tremor_rot = Vector3(oy, ox, (ox - oz) * 0.7) * rot_amp * t_scale
		_aim_jitter_rad = Vector2(ox, oy) * (rot_amp * (0.40 if is_ads else 0.70))
	else:
		_aim_jitter_rad = Vector2.ZERO

	var lean_scale: float = 0.25 if is_ads else 1.0
	var lean_pos := Vector3(lean_frac * 0.010, -absf(lean_frac) * 0.006, 0.0) * lean_scale
	var lean_rot := Vector3(0.0, 0.0, -lean_frac * deg_to_rad(3.5) * lean_scale)

	position = _sway_pos + bob_pos * (1.0 - _sprint_blend) + sprint_pos + Vector3(0.0, _impact_y, 0.0) + tremor_pos + lean_pos
	rotation = _sway_rot + bob_rot * (1.0 - _sprint_blend) + sprint_rot + Vector3(_impact_pitch, 0.0, _strafe_tilt) + tremor_rot + lean_rot
