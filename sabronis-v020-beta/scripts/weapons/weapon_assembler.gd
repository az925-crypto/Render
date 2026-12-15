extends Node3D
class_name WeaponAssembler

## Dynamically assembles modular .glb weapons onto sockets, computes live stats
## and dynamic Socket_Optic ADS alignment, locks fp_arms_operator v3 onto
## real AABB surface contacts of WeaponRoot/grips/mags, blends 7 articulated
## finger/wrist poses, and runs outward-clearance sequential Procedural Reloads.

signal stats_updated(stats: Dictionary)
signal weapon_assembled(weapon_id: String)
signal reload_finished
signal reload_fumble_triggered(message: String)

const FP_ARMS_PATH := "res://assets/characters/fp_arms_operator.glb"
const OPERATOR_RIPSTOP_ALBEDO := "res://assets/characters/operator_player_fullbody_0.png"
const OPERATOR_RIPSTOP_ORM := "res://assets/characters/operator_player_fullbody_1.png"
const POSE_BLEND_SEC := 0.12

const SLOT_TO_SOCKET := {
	"optic": "Socket_Optic",
	"muzzle": "Socket_Muzzle",
	"mag": "Socket_Mag",
	"stock": "Socket_Stock",
	"underbarrel": "Socket_Underbarrel",
	"tactical": "Socket_Tactical"
}

var current_weapon_data: WeaponBaseData
var equipped_attachments: Dictionary = {} # slot -> attachment_id (String)
var final_stats: Dictionary = {}

var _arms_instance: Node3D
var _arms_anim: AnimationPlayer
var _right_arm_anchor: Node3D
var _left_arm_anchor: Node3D
var _has_v2_arms: bool = false

var _weapon_instance: Node3D
var _weapon_root_node: Node3D
var _weapon_anim: AnimationPlayer
var _socket_nodes: Dictionary = {} # slot -> Node3D
var _muzzle_flash_socket: Node3D
var _muzzle_light: OmniLight3D
var _muzzle_flash_quad: MeshInstance3D
var _muzzle_flash_timer: float = 0.0

# Mechanical weapon sub-nodes for procedural reload
var _mag_mount_node: Node3D
var _bolt_node: Node3D
var _pump_node: Node3D
var _weapon_root_rest_pos: Vector3 = Vector3.ZERO
var _mag_mount_rest_pos: Vector3 = Vector3.ZERO
var _mag_socket_rest_rot: Vector3 = Vector3.ZERO
var _bolt_rest_pos: Vector3 = Vector3.ZERO
var _pump_rest_pos: Vector3 = Vector3.ZERO

var _reload_tween: Tween
var _reload_session_id: int = 0
var _left_arm_override: bool = false
var _is_reloading: bool = false
var _is_equipping: bool = false
var _current_anim: String = ""
var _tremor_level: int = 0
var _grip_tighten_timer: float = 8.0
var _cached_handguard_pose: Dictionary = {}
var _handguard_pose_dirty: bool = true


func _ready() -> void:
	_spawn_fp_arms()


func _process(delta: float) -> void:
	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		if _muzzle_flash_timer <= 0.0:
			if is_instance_valid(_muzzle_light):
				_muzzle_light.visible = false
			if is_instance_valid(_muzzle_flash_quad):
				_muzzle_flash_quad.visible = false

	# Keep RightArmAssembly and LeftArmAssembly locked on real weapon surfaces
	# (except LeftArmAssembly while sequential reload drives it).
	if _has_v2_arms and current_weapon_data != null and not _is_reloading and not _left_arm_override:
		if _handguard_pose_dirty or (current_weapon_data.id == "wpn_v870_shotgun_base" and _weapon_anim != null and _weapon_anim.is_playing()):
			_anchor_right_arm()
			_update_left_arm_anchor()
		_process_idle_grip_tighten(delta)


func _spawn_fp_arms() -> void:
	if _arms_instance and is_instance_valid(_arms_instance):
		_arms_instance.queue_free()
	_right_arm_anchor = null
	_left_arm_anchor = null
	_has_v2_arms = false

	var packed: PackedScene = load(FP_ARMS_PATH)
	if not packed:
		push_warning("WeaponAssembler: Could not load fp_arms_operator.glb")
		return
	_arms_instance = packed.instantiate()
	_arms_instance.visible = false
	add_child(_arms_instance)
	_apply_operator_arm_materials(_arms_instance)
	SabronisMeshOptimizer.optimize_fp_arms(_arms_instance)
	_arms_anim = _find_animation_player(_arms_instance)
	if _arms_anim and not _arms_anim.animation_finished.is_connected(_on_arms_anim_finished):
		_arms_anim.animation_finished.connect(_on_arms_anim_finished)

	_right_arm_anchor = _arms_instance.find_child("RightArmAssembly", true, false) as Node3D
	_left_arm_anchor = _arms_instance.find_child("LeftArmAssembly", true, false) as Node3D
	_has_v2_arms = (_right_arm_anchor != null and _left_arm_anchor != null)

	if _has_v2_arms:
		_play_arms_pose("Pose_RifleHold", true, POSE_BLEND_SEC)



func _apply_operator_arm_materials(arms_root: Node3D) -> void:
	if not arms_root:
		return
	var ripstop_mat := StandardMaterial3D.new()
	ripstop_mat.resource_name = "Mat_FP_Operator_Ripstop"
	if ResourceLoader.exists(OPERATOR_RIPSTOP_ALBEDO):
		ripstop_mat.albedo_texture = load(OPERATOR_RIPSTOP_ALBEDO) as Texture2D
	ripstop_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	# Sample upper combat-shirt ripstop band of operator_player_fullbody_0.png cleanly
	ripstop_mat.uv1_scale = Vector3(1.0, 0.42, 1.0)
	ripstop_mat.uv1_offset = Vector3(0.0, 0.0, 0.0)
	if ResourceLoader.exists(OPERATOR_RIPSTOP_ORM):
		ripstop_mat.roughness_texture = load(OPERATOR_RIPSTOP_ORM) as Texture2D
		ripstop_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	ripstop_mat.roughness = 0.90
	ripstop_mat.metallic = 0.02
	ripstop_mat.metallic_specular = 0.10

	var gear_black_mat := StandardMaterial3D.new()
	gear_black_mat.resource_name = "Mat_FP_Operator_MatteBlack"
	gear_black_mat.albedo_color = Color(0.20, 0.21, 0.23, 1.0)
	gear_black_mat.roughness = 0.86
	gear_black_mat.metallic = 0.05
	gear_black_mat.metallic_specular = 0.12

	var gear_green_mat := StandardMaterial3D.new()
	gear_green_mat.resource_name = "Mat_FP_Operator_RangerGreen"
	gear_green_mat.albedo_color = Color(0.24, 0.28, 0.22, 1.0)
	gear_green_mat.roughness = 0.88
	gear_green_mat.metallic = 0.02
	gear_green_mat.metallic_specular = 0.10

	var elbow_tan_mat := StandardMaterial3D.new()
	elbow_tan_mat.resource_name = "Mat_FP_Operator_CoyoteTan"
	elbow_tan_mat.albedo_color = Color(0.5564, 0.4614, 0.3492, 1.0)
	elbow_tan_mat.roughness = 0.86
	elbow_tan_mat.metallic = 0.04
	elbow_tan_mat.metallic_specular = 0.12

	var glove_suede_mat := StandardMaterial3D.new()
	glove_suede_mat.resource_name = "Mat_FP_Operator_GloveSuede"
	glove_suede_mat.albedo_color = Color(0.29, 0.27, 0.24, 1.0)
	glove_suede_mat.roughness = 0.92
	glove_suede_mat.metallic = 0.0
	glove_suede_mat.metallic_specular = 0.08

	var hardware_mat := StandardMaterial3D.new()
	hardware_mat.resource_name = "Mat_FP_Operator_Hardware"
	hardware_mat.albedo_color = Color(0.36, 0.39, 0.42, 1.0)
	hardware_mat.roughness = 0.65
	hardware_mat.metallic = 0.35
	hardware_mat.metallic_specular = 0.22

	var stack: Array[Node] = [arms_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				var m_dup: Mesh = mi.mesh.duplicate() as Mesh
				var nm: String = mi.name.to_lower()
				for s_i in range(m_dup.get_surface_count()):
					var chosen: Material = gear_black_mat
					if "elbowpad" in nm:
						chosen = elbow_tan_mat
					elif "sleeve" in nm or "shouldercap" in nm or "elbowjointcap" in nm:
						chosen = ripstop_mat
					elif "pocket" in nm or "reinforce" in nm or "moralepatch" in nm:
						chosen = gear_green_mat
					elif "velcro" in nm or "strap" in nm or "buckle" in nm:
						chosen = hardware_mat
					elif "pad" in nm or "palm" in nm or "tip" in nm:
						chosen = glove_suede_mat
					else:
						# Gloves, wrist cuffs, knuckles, fingers -> tactical matte black
						chosen = gear_black_mat
					m_dup.surface_set_material(s_i, chosen)
				mi.mesh = m_dup
		for ch in cur.get_children():
			stack.append(ch)

func unequip_weapon() -> void:
	cancel_reload_and_reset()
	current_weapon_data = null
	_is_reloading = false
	_is_equipping = false
	equipped_attachments.clear()
	final_stats.clear()
	if _arms_instance and is_instance_valid(_arms_instance):
		if _arms_instance.get_parent() != self:
			_arms_instance.get_parent().remove_child(_arms_instance)
			add_child(_arms_instance)
		_arms_instance.visible = false
	if _weapon_instance and is_instance_valid(_weapon_instance):
		_weapon_instance.queue_free()
		_weapon_instance = null
	_weapon_root_node = null
	_mag_mount_node = null
	_bolt_node = null
	_pump_node = null
	_socket_nodes.clear()
	_muzzle_flash_socket = null
	_muzzle_light = null
	_muzzle_flash_quad = null
	stats_updated.emit({})


func equip_weapon(weapon_id: String, custom_attachments: Dictionary = {}, allow_empty_attachments: bool = false) -> void:
	var data: WeaponBaseData = WeaponCatalog.get_weapon(weapon_id)
	if not data:
		push_warning("WeaponAssembler: Unknown weapon_id '%s'" % weapon_id)
		return

	cancel_reload_and_reset()
	current_weapon_data = data
	_is_reloading = false
	_is_equipping = false

	if _arms_instance and is_instance_valid(_arms_instance):
		_arms_instance.visible = true
		if _arms_instance.get_parent() != self:
			_arms_instance.get_parent().remove_child(_arms_instance)
			add_child(_arms_instance)
		_arms_instance.transform = Transform3D.IDENTITY

	if _weapon_instance and is_instance_valid(_weapon_instance):
		_weapon_instance.queue_free()
		_weapon_instance = null

	_weapon_root_node = null
	_mag_mount_node = null
	_bolt_node = null
	_pump_node = null
	_socket_nodes.clear()
	_muzzle_flash_socket = null
	_muzzle_light = null
	_muzzle_flash_quad = null

	var packed: PackedScene = load(data.scene_path)
	if not packed:
		push_warning("WeaponAssembler: Failed to load weapon scene '%s'" % data.scene_path)
		return

	_weapon_instance = packed.instantiate()
	add_child(_weapon_instance)
	SabronisMeshOptimizer.optimize_weapon_hierarchy(_weapon_instance, weapon_id)
	_weapon_root_node = _weapon_instance.find_child("WeaponRoot", true, false) as Node3D
	if not _weapon_root_node:
		_weapon_root_node = _weapon_instance
	_weapon_root_rest_pos = _weapon_root_node.position

	_weapon_anim = _find_animation_player(_weapon_instance)
	if _weapon_anim and not _weapon_anim.animation_finished.is_connected(_on_weapon_anim_finished):
		_weapon_anim.animation_finished.connect(_on_weapon_anim_finished)

	_discover_sockets()
	_discover_mechanical_nodes()
	_setup_muzzle_light()
	_anchor_arms_to_weapon()

	equipped_attachments.clear()
	var source_atts: Dictionary = custom_attachments if (allow_empty_attachments or not custom_attachments.is_empty()) else data.default_attachments
	for slot in data.available_slots:
		var att_id: String = source_atts.get(slot, "")
		attach_part(slot, att_id, false)

	recalculate_stats()
	_handguard_pose_dirty = true
	_anchor_right_arm()
	_update_left_arm_anchor()
	_play_arms_pose(_get_hold_pose_name(), true, POSE_BLEND_SEC)
	play_anim("Equip")
	weapon_assembled.emit(weapon_id)


func attach_part(slot: String, attachment_id: String, recalc: bool = true) -> void:
	if not current_weapon_data or not current_weapon_data.available_slots.has(slot):
		return

	var socket: Node3D = _socket_nodes.get(slot, null)
	if socket:
		for child in socket.get_children():
			socket.remove_child(child)
			child.queue_free()

	if attachment_id.is_empty():
		equipped_attachments.erase(slot)
	else:
		var att_data: WeaponAttachmentData = WeaponCatalog.get_attachment(attachment_id)
		if att_data and att_data.slot == slot and (att_data.compatible_weapons.has(current_weapon_data.id) or att_data.compatible_weapons.has("*")):
			equipped_attachments[slot] = attachment_id
			if socket:
				var packed: PackedScene = load(att_data.scene_path)
				if packed:
					var inst: Node3D = packed.instantiate()
					socket.add_child(inst)
					inst.transform = Transform3D.IDENTITY
					inst.scale = Vector3.ONE
					SabronisMeshOptimizer.optimize_attachment(inst, attachment_id)
		else:
			equipped_attachments.erase(slot)

	if recalc:
		recalculate_stats()
		_handguard_pose_dirty = true
		if not _is_reloading and not _left_arm_override:
			_anchor_right_arm()
			_update_left_arm_anchor()
			_play_arms_pose(_get_hold_pose_name(), true, POSE_BLEND_SEC)


func recalculate_stats() -> void:
	if not current_weapon_data:
		return

	var rec_v: float = current_weapon_data.base_recoil_v
	var rec_h: float = current_weapon_data.base_recoil_h
	var ergo: float = current_weapon_data.base_ergo
	var reload_spd: float = current_weapon_data.base_reload_speed
	var noise: float = current_weapon_data.base_noise
	var zoom_fov: float = current_weapon_data.base_zoom_fov
	var zoom_factor: float = 1.15
	var sight_height: float = 0.018
	var mag_cap: int = current_weapon_data.base_mag_capacity
	var weight: float = current_weapon_data.base_weight

	for slot in equipped_attachments.keys():
		var att_id: String = equipped_attachments[slot]
		var att: WeaponAttachmentData = WeaponCatalog.get_attachment(att_id)
		if not att:
			continue
		rec_v += att.recoil_v_mod
		rec_h += att.recoil_h_mod
		ergo += att.ergo_mod
		reload_spd += att.reload_speed_mod
		noise += att.noise_mod
		weight += att.weight_mod
		if att.slot == "optic":
			if att.zoom_fov_override > 0.0:
				zoom_fov = att.zoom_fov_override
			zoom_factor = att.ads_zoom_factor
			sight_height = att.optic_sight_height + att.ads_y_adjust
		if att.mag_capacity_override > 0:
			mag_cap = att.mag_capacity_override

	final_stats = {
		"weapon_id": current_weapon_data.id,
		"display_name": current_weapon_data.display_name,
		"final_recoil_v": maxf(0.4, rec_v),
		"final_recoil_h": maxf(0.2, rec_h),
		"final_ergo": clampf(ergo, 5.0, 100.0),
		"final_reload_speed": clampf(reload_spd, 0.4, 2.0),
		"final_noise": maxf(15.0, noise),
		"final_zoom_fov": clampf(zoom_fov, 8.0, 75.0),
		"ads_zoom_factor": zoom_factor,
		"optic_sight_height": sight_height,
		"mag_capacity": maxi(1, mag_cap),
		"total_weight": maxf(0.5, weight),
		"rpm": current_weapon_data.rpm,
		"damage": current_weapon_data.base_damage,
		"fire_mode": current_weapon_data.fire_mode
	}
	stats_updated.emit(final_stats)


func get_ads_offset() -> Vector3:
	if not current_weapon_data:
		return Vector3.ZERO
	var optic_socket: Node3D = _socket_nodes.get("optic", null)
	if optic_socket and is_instance_valid(optic_socket):
		var socket_local: Vector3 = _get_local_pos_in_node(optic_socket, self)
		var sight_height: float = float(final_stats.get("optic_sight_height", 0.018))
		var eye_relief: float = current_weapon_data.ads_eye_relief
		if equipped_attachments.get("stock", "") == "att_stock_heavy_marksman":
			eye_relief = maxf(eye_relief, 0.30)
		return Vector3(-socket_local.x, -(socket_local.y + sight_height), -eye_relief - socket_local.z)
	return current_weapon_data.ads_offset


# --- AABB & Surface Contact Helpers ---

func _get_local_aabb(node: Node3D) -> AABB:
	return _get_aabb_in_root(node, node)


func _get_aabb_in_root(target: Node3D, ref_root: Node3D) -> AABB:
	var result := AABB()
	var has_bounds: bool = false
	if not target or not is_instance_valid(target):
		return result

	var stack: Array[Node] = [target]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				var mesh_aabb: AABB = mi.mesh.get_aabb()
				var xform: Transform3D = _get_relative_transform(mi, ref_root)
				var transformed: AABB = _transform_aabb(mesh_aabb, xform)
				if not has_bounds:
					result = transformed
					has_bounds = true
				else:
					result = result.merge(transformed)
		for ch in cur.get_children():
			stack.append(ch)
	return result


func _transform_aabb(aabb: AABB, xform: Transform3D) -> AABB:
	var p: Vector3 = aabb.position
	var s: Vector3 = aabb.size
	var corners: Array[Vector3] = [
		p,
		p + Vector3(s.x, 0, 0),
		p + Vector3(0, s.y, 0),
		p + Vector3(0, 0, s.z),
		p + Vector3(s.x, s.y, 0),
		p + Vector3(s.x, 0, s.z),
		p + Vector3(0, s.y, s.z),
		p + s
	]
	var out := AABB(xform * corners[0], Vector3.ZERO)
	for i in range(1, corners.size()):
		out = out.expand(xform * corners[i])
	return out


func _get_relative_transform(node: Node3D, ref_root: Node) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur and cur != ref_root:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


func _get_local_pos_in_node(target: Node3D, root_ref: Node) -> Vector3:
	return _get_relative_transform(target, root_ref).origin


# --- Arm Anchoring & Articulated Pose Selection ---

func _get_hold_pose_name() -> String:
	var ub_id: String = equipped_attachments.get("underbarrel", "")
	if ub_id == "att_grip_vertical" or ub_id == "att_grip_stubby_cqb":
		return "Pose_VerticalGrip"
	return "Pose_RifleHold"


func _play_arms_pose(pose_name: String, loop: bool = true, blend: float = POSE_BLEND_SEC) -> void:
	if not _has_v2_arms or not _arms_anim or not is_instance_valid(_arms_anim):
		return
	if not _arms_anim.has_animation(pose_name):
		return
	var anim: Animation = _arms_anim.get_animation(pose_name)
	if anim:
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if not loop:
		_arms_anim.stop()
	_arms_anim.play(pose_name, blend)


func _anchor_arms_to_weapon() -> void:
	if not _arms_instance or not is_instance_valid(_arms_instance):
		return
	if _has_v2_arms and _weapon_root_node and is_instance_valid(_weapon_root_node):
		if _arms_instance.get_parent() != _weapon_root_node:
			_arms_instance.get_parent().remove_child(_arms_instance)
			_weapon_root_node.add_child(_arms_instance)
		_arms_instance.transform = Transform3D.IDENTITY
		_anchor_right_arm()
		_update_left_arm_anchor()
		_play_arms_pose(_get_hold_pose_name(), true, POSE_BLEND_SEC)
	else:
		if _arms_instance.get_parent() != self:
			_arms_instance.get_parent().remove_child(_arms_instance)
			add_child(_arms_instance)
		_arms_instance.transform = Transform3D.IDENTITY


func _anchor_right_arm() -> void:
	if not _has_v2_arms or not _right_arm_anchor or not is_instance_valid(_right_arm_anchor):
		return
	if current_weapon_data and current_weapon_data.id == "wpn_m92_base":
		_right_arm_anchor.position = Vector3(0.006, -0.008, 0.004)
	else:
		_right_arm_anchor.position = Vector3(0.008, -0.012, 0.006)
	_right_arm_anchor.rotation = Vector3.ZERO


func _get_handguard_grip_pose() -> Dictionary:
	var result := {"pos": Vector3(-0.018, 0.006, -0.26), "rot": Vector3.ZERO}
	if not current_weapon_data or not _weapon_root_node:
		return result

	if current_weapon_data.id == "wpn_m92_base":
		result["pos"] = Vector3(-0.026, -0.010, -0.010)
		result["rot"] = Vector3(0.0, deg_to_rad(10.0), deg_to_rad(8.0))
		return result

	var ub_socket: Node3D = _socket_nodes.get("underbarrel", null)
	if not ub_socket or not is_instance_valid(ub_socket):
		return result

	var ub_pos: Vector3 = _get_local_pos_in_node(ub_socket, _weapon_root_node)
	var ub_id: String = equipped_attachments.get("underbarrel", "")
	if not ub_id.is_empty() and ub_socket.get_child_count() > 0:
		var grip_inst := ub_socket.get_child(0) as Node3D
		if grip_inst:
			var aabb: AABB = _get_aabb_in_root(grip_inst, _weapon_root_node)
			if aabb.size.length() > 0.005:
				var safe_z: float = clampf(aabb.get_center().z, ub_pos.z - 0.06, minf(ub_pos.z + 0.04, -0.15))
				if ub_id == "att_grip_angled":
					result["pos"] = Vector3(
						aabb.position.x - 0.014,
						clampf(aabb.position.y + aabb.size.y * 0.35, ub_pos.y - 0.06, ub_pos.y + 0.01),
						safe_z
					)
				else:
					result["pos"] = Vector3(
						aabb.position.x - 0.016,
						clampf(aabb.position.y + aabb.size.y * 0.45, ub_pos.y - 0.08, ub_pos.y),
						safe_z
					)
				# Keep LeftArmAssembly unrolled so LeftShoulderCap stays cleanly below the camera frustum;
				# Pose_VerticalGrip rotates LeftWrist and fingers around the foregrip without swinging the shoulder.
				result["rot"] = Vector3.ZERO
				return result

	# Bare handguard / shotgun Pump: outer bottom-left surface contact
	result["pos"] = ub_pos + Vector3(-0.018, -0.026, 0.012)
	result["rot"] = Vector3.ZERO
	return result


func _update_left_arm_anchor() -> void:
	if not _has_v2_arms or not _left_arm_anchor or not is_instance_valid(_left_arm_anchor):
		return
	var is_pump_live: bool = (current_weapon_data != null and current_weapon_data.id == "wpn_v870_shotgun_base" and _weapon_anim != null and _weapon_anim.is_playing())
	if _handguard_pose_dirty or is_pump_live or _cached_handguard_pose.is_empty():
		_cached_handguard_pose = _get_handguard_grip_pose()
		_handguard_pose_dirty = false
	var safe_pos: Vector3 = _cached_handguard_pose["pos"]
	if current_weapon_data and current_weapon_data.id != "wpn_m92_base":
		safe_pos.z = minf(safe_pos.z, -0.15)
	var safe_rot: Vector3 = _cached_handguard_pose["rot"]
	safe_rot.z = clampf(safe_rot.z, deg_to_rad(-18.0), deg_to_rad(18.0))
	_left_arm_anchor.position = safe_pos
	_left_arm_anchor.rotation = safe_rot


func _get_mag_surface_contact_in_root() -> Vector3:
	var mag_socket: Node3D = _socket_nodes.get("mag", null)
	if not mag_socket or not is_instance_valid(mag_socket):
		return Vector3(-0.040, -0.060, -0.125)

	var target_node: Node3D = mag_socket.get_child(0) as Node3D if mag_socket.get_child_count() > 0 else mag_socket
	var mag_aabb: AABB = _get_aabb_in_root(target_node, _weapon_root_node)
	if mag_aabb.size.length() > 0.005:
		return Vector3(
			mag_aabb.position.x - 0.022,
			mag_aabb.position.y + mag_aabb.size.y * 0.38,
			mag_aabb.get_center().z
		)

	var base_pos: Vector3 = _get_local_pos_in_node(mag_socket, _weapon_root_node)
	return base_pos + Vector3(-0.036, -0.055, 0.0)


# --- Tremor & Articulated Actions ---

func set_tremor_level(level: int) -> void:
	_tremor_level = clampi(level, 0, 3)
	# Tremor is driven on ViewmodelMotion so weapon + both arms vibrate as one locked unit.


func trigger_grip_tighten() -> void:
	if not _has_v2_arms or _is_reloading or _is_equipping:
		return
	_play_arms_pose("Action_GripTighten", false, POSE_BLEND_SEC)


func _process_idle_grip_tighten(delta: float) -> void:
	if _current_anim != "Idle" or _is_reloading or _is_equipping:
		return
	_grip_tighten_timer -= delta
	if _grip_tighten_timer <= 0.0:
		_grip_tighten_timer = randf_range(7.0, 13.0)
		trigger_grip_tighten()


# --- Procedural Tactical + Fumbled Reload (Outward Clearance Arc + Articulated Finger Poses) ---

func start_procedural_reload(tremor_tier: int = 0) -> void:
	if _is_reloading or _is_equipping or not current_weapon_data:
		return

	if not _has_v2_arms or not _left_arm_anchor or not _weapon_root_node:
		play_anim("Reload", true)
		return

	cancel_reload_and_reset()
	_reload_session_id += 1
	var session_id: int = _reload_session_id

	_is_reloading = true
	_left_arm_override = true
	_current_anim = "Reload"

	if _weapon_anim and is_instance_valid(_weapon_anim):
		_weapon_anim.stop()

	_anchor_right_arm()

	var fumble_chance: float = 0.0
	match clampi(tremor_tier, 0, 3):
		1:
			fumble_chance = 0.15
		2:
			fumble_chance = 0.35
		3:
			fumble_chance = 0.60

	var fumble_type: String = ""
	if randf() < fumble_chance:
		if current_weapon_data.id == "wpn_v870_shotgun_base":
			fumble_type = "BOLT_SLIP"
		else:
			var pool: Array[String] = ["MISALIGN_JAM", "MAG_BACKWARDS", "BOLT_SLIP"]
			fumble_type = pool[randi() % pool.size()]

	if current_weapon_data.id == "wpn_v870_shotgun_base":
		_run_shotgun_reload_seq(session_id, fumble_type)
	else:
		_run_mag_reload_seq(session_id, fumble_type)


func _reload_dur(base_sec: float) -> float:
	var spd: float = clampf(float(final_stats.get("final_reload_speed", 1.0)), 0.4, 2.0)
	return base_sec / spd


func _step_tween() -> Tween:
	if _reload_tween and _reload_tween.is_valid():
		_reload_tween.kill()
	_reload_tween = create_tween()
	return _reload_tween


func _run_mag_reload_seq(session_id: int, fumble_type: String) -> void:
	var hand_pose: Dictionary = _get_handguard_grip_pose()
	var hg_pos: Vector3 = hand_pose["pos"]
	var hg_rot: Vector3 = hand_pose["rot"]

	var mag_socket: Node3D = _socket_nodes.get("mag", null)
	var mag_contact: Vector3 = _get_mag_surface_contact_in_root()
	var mag_grip_rot := Vector3(0.0, 0.0, deg_to_rad(-16.0))

	var is_right_bolt: bool = (current_weapon_data.id == "wpn_sbr74m_base")
	var bolt_contact: Vector3 = Vector3(0.062, 0.078, -0.096) if is_right_bolt else Vector3(-0.055, 0.075, -0.085)
	var bolt_rot: Vector3 = Vector3(0.0, 0.0, deg_to_rad(18.0)) if is_right_bolt else Vector3(0.0, 0.0, deg_to_rad(-18.0))
	if current_weapon_data.id == "wpn_m92_base":
		bolt_contact = Vector3(-0.045, 0.072, -0.045)

	var clear_out_hg := Vector3(minf(-0.11, mag_contact.x - 0.05), hg_pos.y - 0.02, hg_pos.z + 0.04)
	var clear_out_bolt := Vector3(-0.115, 0.03, -0.08)

	var tilt_rot := Vector3(deg_to_rad(8.0), deg_to_rad(10.0), deg_to_rad(22.0))
	var drop_delta := Vector3(-0.02, -0.28, -0.03)

	# --- TAHAP 1: Tilt & Outward Clearance Arc to Mag Surface ---
	_play_arms_pose("Pose_OpenTransition", false, POSE_BLEND_SEC)
	var t := _step_tween()
	t.set_parallel(true)
	t.tween_property(_weapon_root_node, "rotation", tilt_rot, _reload_dur(0.28)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_left_arm_anchor, "position", clear_out_hg, _reload_dur(0.12)).set_trans(Tween.TRANS_SINE)
	t.tween_property(_left_arm_anchor, "rotation", mag_grip_rot, _reload_dur(0.14))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	t = _step_tween()
	t.tween_property(_left_arm_anchor, "position", _mag_mount_rest_pos + mag_contact, _reload_dur(0.18)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	# --- TAHAP 2: Grab Mag & Mag Out (0.38s + 0.16s pause at pouch) ---
	if SabronisAudio and current_weapon_data:
		SabronisAudio.play_weapon_reload(current_weapon_data.id)
	_play_arms_pose("Pose_GrabMag", true, POSE_BLEND_SEC)
	var down_mag_pos: Vector3 = _mag_mount_rest_pos + drop_delta
	t = _step_tween()
	t.set_parallel(true)
	if _mag_mount_node:
		t.tween_property(_mag_mount_node, "position", down_mag_pos, _reload_dur(0.38)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(_left_arm_anchor, "position", down_mag_pos + mag_contact, _reload_dur(0.38)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	await get_tree().create_timer(_reload_dur(0.16)).timeout
	if session_id != _reload_session_id or not _is_reloading:
		return

	# --- TAHAP 3: Mag In (coupled to MagMount outer surface, Pose_GrabMag active) ---
	if fumble_type == "MISALIGN_JAM":
		reload_fumble_triggered.emit("Mag slipped...")
		var jam_pos: Vector3 = _mag_mount_rest_pos + Vector3(0.012, -0.045, 0.008)
		t = _step_tween()
		t.set_parallel(true)
		if _mag_mount_node:
			t.tween_property(_mag_mount_node, "position", jam_pos, _reload_dur(0.26))
			t.tween_property(_mag_mount_node, "rotation:z", deg_to_rad(12.0), _reload_dur(0.22))
		t.tween_property(_left_arm_anchor, "position", jam_pos + mag_contact, _reload_dur(0.26))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		t = _step_tween()
		for _i in range(2):
			t.tween_property(_left_arm_anchor, "position", jam_pos + mag_contact + Vector3(-0.006, 0.005, 0.0), 0.09)
			t.tween_property(_left_arm_anchor, "position", jam_pos + mag_contact + Vector3(-0.003, -0.008, 0.0), 0.10)
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		var retry_pos: Vector3 = _mag_mount_rest_pos + Vector3(0.0, -0.090, 0.0)
		t = _step_tween()
		t.set_parallel(true)
		if _mag_mount_node:
			t.tween_property(_mag_mount_node, "position", retry_pos, _reload_dur(0.22))
			t.tween_property(_mag_mount_node, "rotation", Vector3.ZERO, _reload_dur(0.20))
		t.tween_property(_left_arm_anchor, "position", retry_pos + mag_contact, _reload_dur(0.22))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		t = _step_tween()
		t.set_parallel(true)
		if _mag_mount_node:
			t.tween_property(_mag_mount_node, "position", _mag_mount_rest_pos, _reload_dur(0.22)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(_left_arm_anchor, "position", _mag_mount_rest_pos + mag_contact, _reload_dur(0.22)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

	elif fumble_type == "MAG_BACKWARDS":
		reload_fumble_triggered.emit("Mag reversed!")
		if mag_socket and is_instance_valid(mag_socket):
			mag_socket.rotation = _mag_socket_rest_rot + Vector3(0.0, PI, 0.0)

		var bump_pos: Vector3 = _mag_mount_rest_pos + Vector3(0.0, -0.035, 0.0)
		t = _step_tween()
		t.set_parallel(true)
		if _mag_mount_node:
			t.tween_property(_mag_mount_node, "position", bump_pos, _reload_dur(0.28))
		t.tween_property(_left_arm_anchor, "position", bump_pos + mag_contact, _reload_dur(0.28))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		await get_tree().create_timer(_reload_dur(0.30)).timeout
		if session_id != _reload_session_id or not _is_reloading:
			return

		var flip_pos: Vector3 = _mag_mount_rest_pos + Vector3(0.0, -0.10, 0.0)
		t = _step_tween()
		t.set_parallel(true)
		if _mag_mount_node:
			t.tween_property(_mag_mount_node, "position", flip_pos, _reload_dur(0.30))
		if mag_socket:
			t.tween_property(mag_socket, "rotation", _mag_socket_rest_rot, _reload_dur(0.30)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		t.tween_property(_left_arm_anchor, "position", flip_pos + mag_contact, _reload_dur(0.30))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		t = _step_tween()
		t.set_parallel(true)
		if _mag_mount_node:
			t.tween_property(_mag_mount_node, "position", _mag_mount_rest_pos, _reload_dur(0.22)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(_left_arm_anchor, "position", _mag_mount_rest_pos + mag_contact, _reload_dur(0.22)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return
	else:
		t = _step_tween()
		t.set_parallel(true)
		if _mag_mount_node:
			t.tween_property(_mag_mount_node, "position", _mag_mount_rest_pos, _reload_dur(0.36)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(_left_arm_anchor, "position", _mag_mount_rest_pos + mag_contact, _reload_dur(0.36)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

	# Seat click impulse (+0.012m on WeaponRoot.y)
	t = _step_tween()
	t.tween_property(_weapon_root_node, "position:y", _weapon_root_rest_pos.y + 0.012, _reload_dur(0.04))
	t.tween_property(_weapon_root_node, "position:y", _weapon_root_rest_pos.y, _reload_dur(0.04))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	# --- TAHAP 4: Outward Clearance Arc to Charging Handle / Bolt / Slide ---
	_play_arms_pose("Pose_OpenTransition", false, POSE_BLEND_SEC)
	if is_right_bolt:
		t = _step_tween()
		t.tween_property(_left_arm_anchor, "position", Vector3(-0.09, -0.09, -0.06), _reload_dur(0.10))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return
		t = _step_tween()
		t.set_parallel(true)
		t.tween_property(_left_arm_anchor, "position", Vector3(0.085, -0.01, -0.09), _reload_dur(0.12))
		t.tween_property(_left_arm_anchor, "rotation", bolt_rot, _reload_dur(0.12))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return
	else:
		t = _step_tween()
		t.set_parallel(true)
		t.tween_property(_left_arm_anchor, "position", clear_out_bolt, _reload_dur(0.11))
		t.tween_property(_left_arm_anchor, "rotation", bolt_rot, _reload_dur(0.11))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

	t = _step_tween()
	t.tween_property(_left_arm_anchor, "position", bolt_contact, _reload_dur(0.11)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	_play_arms_pose("Pose_PinchBolt", true, POSE_BLEND_SEC)
	if fumble_type == "BOLT_SLIP":
		reload_fumble_triggered.emit("Bolt slip!")
		var slip_z := Vector3(0.0, 0.0, 0.025)
		t = _step_tween()
		t.set_parallel(true)
		t.tween_property(_left_arm_anchor, "position", bolt_contact + slip_z, _reload_dur(0.14))
		if _bolt_node:
			t.tween_property(_bolt_node, "position", _bolt_rest_pos + slip_z, _reload_dur(0.14))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		t = _step_tween()
		t.set_parallel(true)
		t.tween_property(_left_arm_anchor, "position", bolt_contact + Vector3(0.012 if is_right_bolt else -0.015, 0.012, 0.055), _reload_dur(0.09))
		if _bolt_node:
			t.tween_property(_bolt_node, "position", _bolt_rest_pos, _reload_dur(0.08))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		await get_tree().create_timer(_reload_dur(0.18)).timeout
		if session_id != _reload_session_id or not _is_reloading:
			return

		t = _step_tween()
		t.tween_property(_left_arm_anchor, "position", bolt_contact, _reload_dur(0.12))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

	var full_z := Vector3(0.0, 0.0, 0.060)
	if SabronisAudio and current_weapon_data:
		SabronisAudio.play_weapon_bolt(current_weapon_data.id)
	t = _step_tween()
	t.set_parallel(true)
	t.tween_property(_left_arm_anchor, "position", bolt_contact + full_z, _reload_dur(0.16)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _bolt_node:
		t.tween_property(_bolt_node, "position", _bolt_rest_pos + full_z, _reload_dur(0.16)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	t = _step_tween()
	t.set_parallel(true)
	t.tween_property(_left_arm_anchor, "position", bolt_contact, _reload_dur(0.10))
	if _bolt_node:
		t.tween_property(_bolt_node, "position", _bolt_rest_pos, _reload_dur(0.10))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	# --- TAHAP 5: Outward Clearance Return to Handguard / Foregrip ---
	_play_arms_pose("Pose_OpenTransition", false, POSE_BLEND_SEC)
	if is_right_bolt:
		t = _step_tween()
		t.tween_property(_left_arm_anchor, "position", Vector3(0.075, -0.06, -0.14), _reload_dur(0.10))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

	t = _step_tween()
	t.set_parallel(true)
	t.tween_property(_weapon_root_node, "rotation", Vector3.ZERO, _reload_dur(0.28)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_left_arm_anchor, "position", clear_out_hg, _reload_dur(0.14)).set_trans(Tween.TRANS_SINE)
	t.tween_property(_left_arm_anchor, "rotation", hg_rot, _reload_dur(0.22))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	t = _step_tween()
	t.tween_property(_left_arm_anchor, "position", hg_pos, _reload_dur(0.16)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	_finish_procedural_reload()


func _run_shotgun_reload_seq(session_id: int, fumble_type: String) -> void:
	var hand_pose: Dictionary = _get_handguard_grip_pose()
	var hg_pos: Vector3 = hand_pose["pos"]
	var hg_rot: Vector3 = hand_pose["rot"]

	var port_pos := Vector3(-0.024, -0.028, -0.095)
	var shell_grab_pos := Vector3(-0.085, -0.24, -0.06)
	var clear_out := Vector3(-0.11, -0.05, -0.18)
	var tilt_rot := Vector3(deg_to_rad(14.0), deg_to_rad(-14.0), deg_to_rad(26.0))

	# 1. Tilt shotgun & clear outward from pump
	_play_arms_pose("Pose_OpenTransition", false, POSE_BLEND_SEC)
	var t := _step_tween()
	t.set_parallel(true)
	t.tween_property(_weapon_root_node, "rotation", tilt_rot, _reload_dur(0.28)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_left_arm_anchor, "position", clear_out, _reload_dur(0.16))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	# 2. Insert 3 shells from below into loading port
	_play_arms_pose("Pose_GrabMag", true, POSE_BLEND_SEC)
	for _s in range(3):
		t = _step_tween()
		t.tween_property(_left_arm_anchor, "position", shell_grab_pos, _reload_dur(0.18))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		t = _step_tween()
		t.tween_property(_left_arm_anchor, "position", port_pos, _reload_dur(0.20)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_reload_shotgun", -2.5, 0.95, 1.05)

		await get_tree().create_timer(_reload_dur(0.14)).timeout
		if session_id != _reload_session_id or not _is_reloading:
			return

	# 3. Clear outward back to Pump & rack
	_play_arms_pose("Pose_OpenTransition", false, POSE_BLEND_SEC)
	t = _step_tween()
	t.tween_property(_left_arm_anchor, "position", clear_out, _reload_dur(0.12))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	t = _step_tween()
	t.set_parallel(true)
	t.tween_property(_left_arm_anchor, "position", hg_pos, _reload_dur(0.14))
	t.tween_property(_left_arm_anchor, "rotation", hg_rot, _reload_dur(0.14))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	_play_arms_pose(_get_hold_pose_name(), true, POSE_BLEND_SEC)
	if fumble_type == "BOLT_SLIP":
		reload_fumble_triggered.emit("Pump slip!")
		var slip_z := Vector3(0.0, 0.0, 0.030)
		t = _step_tween()
		t.set_parallel(true)
		t.tween_property(_left_arm_anchor, "position", hg_pos + slip_z, _reload_dur(0.14))
		if _pump_node:
			t.tween_property(_pump_node, "position", _pump_rest_pos + slip_z, _reload_dur(0.14))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		t = _step_tween()
		t.set_parallel(true)
		t.tween_property(_left_arm_anchor, "position", hg_pos, _reload_dur(0.10))
		if _pump_node:
			t.tween_property(_pump_node, "position", _pump_rest_pos, _reload_dur(0.10))
		await t.finished
		if session_id != _reload_session_id or not _is_reloading:
			return

		await get_tree().create_timer(_reload_dur(0.18)).timeout
		if session_id != _reload_session_id or not _is_reloading:
			return

	var pump_back := Vector3(0.0, 0.0, 0.085)
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_pump_shell", -1.5, 0.95, 1.05)
	t = _step_tween()
	t.set_parallel(true)
	t.tween_property(_left_arm_anchor, "position", hg_pos + pump_back, _reload_dur(0.18))
	if _pump_node:
		t.tween_property(_pump_node, "position", _pump_rest_pos + pump_back, _reload_dur(0.18))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	t = _step_tween()
	t.set_parallel(true)
	t.tween_property(_left_arm_anchor, "position", hg_pos, _reload_dur(0.16))
	if _pump_node:
		t.tween_property(_pump_node, "position", _pump_rest_pos, _reload_dur(0.16))
	t.tween_property(_weapon_root_node, "rotation", Vector3.ZERO, _reload_dur(0.30))
	await t.finished
	if session_id != _reload_session_id or not _is_reloading:
		return

	_finish_procedural_reload()


func _finish_procedural_reload() -> void:
	_left_arm_override = false
	_is_reloading = false
	_reset_mechanical_transforms()
	_anchor_right_arm()
	_update_left_arm_anchor()
	_play_arms_pose(_get_hold_pose_name(), true, POSE_BLEND_SEC)
	reload_finished.emit()
	play_anim("Idle", true)


func cancel_reload_and_reset() -> void:
	_reload_session_id += 1
	if _reload_tween and _reload_tween.is_valid():
		_reload_tween.kill()
	_reload_tween = null
	_is_reloading = false
	_left_arm_override = false
	_reset_mechanical_transforms()
	if _has_v2_arms:
		_anchor_right_arm()
		_update_left_arm_anchor()
		_play_arms_pose(_get_hold_pose_name(), true, POSE_BLEND_SEC)


func _reset_mechanical_transforms() -> void:
	if _weapon_root_node and is_instance_valid(_weapon_root_node):
		_weapon_root_node.position = _weapon_root_rest_pos
		_weapon_root_node.rotation = Vector3.ZERO
	if _mag_mount_node and is_instance_valid(_mag_mount_node):
		_mag_mount_node.position = _mag_mount_rest_pos
		_mag_mount_node.rotation = Vector3.ZERO
	var mag_socket: Node3D = _socket_nodes.get("mag", null)
	if mag_socket and is_instance_valid(mag_socket):
		mag_socket.rotation = _mag_socket_rest_rot
	if _bolt_node and is_instance_valid(_bolt_node):
		_bolt_node.position = _bolt_rest_pos
	if _pump_node and is_instance_valid(_pump_node):
		_pump_node.position = _pump_rest_pos


func play_anim(anim_name: String, force_restart: bool = true) -> void:
	if _is_reloading and anim_name != "Reload":
		return
	if not force_restart and _current_anim == anim_name:
		return

	_current_anim = anim_name
	var speed: float = 1.0
	if anim_name == "Reload":
		speed = float(final_stats.get("final_reload_speed", 1.0))
		if not _has_v2_arms and SabronisAudio and current_weapon_data:
			SabronisAudio.play_weapon_reload(current_weapon_data.id)

	var played_weapon: bool = _play_on_player(_weapon_anim, anim_name, speed, force_restart)
	if anim_name == "Reload":
		if played_weapon:
			_is_reloading = true
		else:
			_is_reloading = false
			reload_finished.emit()
	elif anim_name == "Equip":
		_is_equipping = played_weapon

	if _has_v2_arms:
		if anim_name == "Fire":
			_play_arms_pose("Action_TriggerPull", false, POSE_BLEND_SEC)
	else:
		_play_on_player(_arms_anim, anim_name, speed, force_restart)


func is_suppressed() -> bool:
	return str(equipped_attachments.get("muzzle", "")).begins_with("att_muzzle_suppressor")


func trigger_muzzle_flash() -> void:
	var sup: bool = is_suppressed()
	if is_instance_valid(_muzzle_light):
		_muzzle_light.light_energy = 0.7 if sup else 2.8
		_muzzle_light.visible = true
		_muzzle_flash_timer = 0.045
	if is_instance_valid(_muzzle_flash_quad):
		_muzzle_flash_quad.visible = true
		_muzzle_flash_quad.rotation = Vector3(0.0, 0.0, randf_range(0.0, TAU))
		var flash_sc: float = 0.25 if sup else randf_range(0.85, 1.15)
		_muzzle_flash_quad.scale = Vector3(flash_sc, flash_sc, flash_sc)
		_muzzle_flash_quad.position = Vector3(0.0, 0.0, -0.14 if sup else -0.02)
	if SabronisVFX and is_instance_valid(_muzzle_flash_socket):
		var fwd_dir: Vector3 = -_muzzle_flash_socket.global_transform.basis.z
		SabronisVFX.spawn_muzzle_smoke(_muzzle_flash_socket.global_position, fwd_dir, sup)


func is_reloading() -> bool:
	return _is_reloading


func is_equipping() -> bool:
	return _is_equipping


func _play_on_player(player: AnimationPlayer, anim_name: String, speed: float, force_restart: bool) -> bool:
	if not player or not is_instance_valid(player):
		return false
	if not player.has_animation(anim_name):
		return false
	var anim: Animation = player.get_animation(anim_name)
	if anim:
		if anim_name == "Idle" or anim_name == "Walk":
			anim.loop_mode = Animation.LOOP_LINEAR
		else:
			anim.loop_mode = Animation.LOOP_NONE
	if force_restart:
		player.stop()
	player.play(anim_name, 0.08, speed)
	return true


func _on_weapon_anim_finished(anim_name: StringName) -> void:
	var name_str := String(anim_name)
	if name_str == "Reload":
		_is_reloading = false
		reload_finished.emit()
		play_anim("Idle")
	elif name_str == "Equip":
		_is_equipping = false
		play_anim("Idle")
	elif name_str == "Fire":
		if not _is_reloading and not _is_equipping:
			play_anim("Idle")


func _on_arms_anim_finished(anim_name: StringName) -> void:
	if not _has_v2_arms:
		return
	var name_str := String(anim_name)
	if name_str == "Action_TriggerPull" or name_str == "Action_GripTighten":
		if not _is_reloading:
			_play_arms_pose(_get_hold_pose_name(), true, POSE_BLEND_SEC)


func _discover_sockets() -> void:
	for slot in SLOT_TO_SOCKET.keys():
		var socket_name: String = SLOT_TO_SOCKET[slot]
		var found: Node = _weapon_instance.find_child(socket_name, true, false)
		if found and found is Node3D:
			_socket_nodes[slot] = found

	var mf: Node = _weapon_instance.find_child("Socket_MuzzleFlash", true, false)
	if mf and mf is Node3D:
		_muzzle_flash_socket = mf


func _discover_mechanical_nodes() -> void:
	_mag_mount_node = _weapon_instance.find_child("MagMount", true, false) as Node3D
	_mag_mount_rest_pos = _mag_mount_node.position if _mag_mount_node else Vector3.ZERO

	var mag_socket: Node3D = _socket_nodes.get("mag", null)
	_mag_socket_rest_rot = mag_socket.rotation if mag_socket else Vector3.ZERO

	_bolt_node = _weapon_instance.find_child("Bolt", true, false) as Node3D
	if not _bolt_node:
		_bolt_node = _weapon_instance.find_child("Slide", true, false) as Node3D
	_bolt_rest_pos = _bolt_node.position if _bolt_node else Vector3.ZERO

	_pump_node = _weapon_instance.find_child("Pump", true, false) as Node3D
	_pump_rest_pos = _pump_node.position if _pump_node else Vector3.ZERO


func _setup_muzzle_light() -> void:
	if not _muzzle_flash_socket:
		return
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.42)
	_muzzle_light.light_energy = 2.8
	_muzzle_light.omni_range = 4.5
	_muzzle_light.visible = false
	_muzzle_flash_socket.add_child(_muzzle_light)

	_muzzle_flash_quad = MeshInstance3D.new()
	_muzzle_flash_quad.name = "MuzzleFlashQuad"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.24, 0.24)
	_muzzle_flash_quad.mesh = qm
	if SabronisVFX:
		_muzzle_flash_quad.material_override = SabronisVFX.get_muzzle_flash_material()
	_muzzle_flash_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_flash_quad.visible = false
	_muzzle_flash_socket.add_child(_muzzle_flash_quad)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	var found: Node = root.find_child("AnimationPlayer", true, false)
	if found and found is AnimationPlayer:
		return found
	for child in root.get_children():
		var res := _find_animation_player(child)
		if res:
			return res
	return null
