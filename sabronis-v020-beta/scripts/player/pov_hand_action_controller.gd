extends Node3D
class_name POVHandActionController

## Phase 14 (Skinned Upgrade): Baked POV Hand-Prop Animator (6 Medical Roles + 7 Red Items).
## Loads the skinned Skeleton3D (50 bones) + 13 baked AnimationClips from
## res://assets/characters/pov_hand_animations.glb, attaches real item .glb props
## to PropSocket_L / PropSocket_R (with automatic BoneAttachment3D fallback from
## res://data/pov_prop_calibration.json), drives articulated prop hinges/caps/plungers
## (pivot_anim), and supports instant Fast-Cancel (<= 0.15s).

signal action_started(action_kind: String, item_id: String, display_name: String)
signal action_finished(action_kind: String, item_id: String, cancelled: bool)
signal inspect_banner_changed(active: bool, display_name: String)
signal stim_flash_triggered()
signal camera_nudge_requested(pitch_deg: float, roll_deg: float)

const POV_RIG_GLB_PATH := "res://assets/characters/pov_hand_animations.glb"
const CALIBRATION_JSON_PATH := "res://data/pov_prop_calibration.json"
const PROP_LOOT_DIR := "res://assets/props/loot/"

const SUPPORTED_MED_ROLES: Array[String] = [
	"bandage",
	"medkit",
	"splint",
	"surgical",
	"painkiller",
	"stim"
]

const RED_INSPECT_IDS: Array[String] = [
	"loot_val_golden_lion",
	"loot_val_diamond_case",
	"loot_elec_thermal_core",
	"loot_elec_black_box",
	"loot_val_gold_bullion",
	"loot_val_antique_watch",
	"loot_doc_classified_folder"
]

const RED_INSPECT_CLIP_MAP: Dictionary = {
	"loot_val_golden_lion": "Inspect_Red_Golden_Lion",
	"loot_val_diamond_case": "Inspect_Red_Diamond_Case",
	"loot_elec_thermal_core": "Inspect_Red_Thermal_Core",
	"loot_elec_black_box": "Inspect_Red_Black_Box",
	"loot_val_gold_bullion": "Inspect_Red_Gold_Bullion",
	"loot_val_antique_watch": "Inspect_Red_Antique_Watch",
	"loot_doc_classified_folder": "Inspect_Red_Classified_Folder"
}

const MED_ROLE_CLIP_MAP: Dictionary = {
	"bandage": "Med_Bandage",
	"medkit": "Med_Medkit",
	"splint": "Med_Splint",
	"surgical": "Med_Surgical",
	"painkiller": "Med_Painkiller",
	"stim": "Med_Stim"
}

const RED_INSPECT_DURATION := 3.2

const HIDE_BRANCH_NAMES: Array[String] = [
	"Head",
	"Neck",
	"Chest",
	"Hips",
	"UpperLeg_L",
	"LowerLeg_L",
	"Foot_L",
	"UpperLeg_R",
	"LowerLeg_R",
	"Foot_R"
]

# NEVER scale Hips/Spine/Chest (arms/hands/30 fingers are descendants of Chest).
# Only collapse leaf non-arm bones so head and legs stay safely hidden.
const HIDE_NON_ARM_BONES: Array[String] = [
	"Neck",
	"Head",
	"UpperLeg_L",
	"LowerLeg_L",
	"Foot_L",
	"UpperLeg_R",
	"LowerLeg_R",
	"Foot_R"
]

var is_active: bool = false
var current_kind: String = "" # "med" | "inspect" | ""
var current_item_id: String = ""
var current_med_role: String = ""
var current_clip_name: String = ""
var current_display_name: String = ""
var elapsed: float = 0.0
var duration: float = RED_INSPECT_DURATION

var _calibration_cam_pos: Vector3 = Vector3(0.0, 1.62, 0.04)
var _calibration_sockets: Dictionary = {}
var _calibration_clips: Dictionary = {}

var _rig_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _prop_socket_r: Node3D = null
var _prop_socket_l: Node3D = null
var _hide_bone_ids: PackedInt32Array = PackedInt32Array()
var _active_prop: Node3D = null
var _active_pivot_anims: Array[Dictionary] = []
var _glint_light: OmniLight3D = null
var _prop_scene_cache: Dictionary = {} # String -> PackedScene
var _clip_speed_scale: float = 1.0
var _sfx_stage: int = 0
var _stim_flashed: bool = false


func _ready() -> void:
	visible = false
	_load_calibration()
	set_process(false)


func _load_calibration() -> void:
	if not FileAccess.file_exists(CALIBRATION_JSON_PATH):
		push_warning("POVHandActionController: Missing calibration file %s" % CALIBRATION_JSON_PATH)
		return
	var fa := FileAccess.open(CALIBRATION_JSON_PATH, FileAccess.READ)
	if fa == null:
		push_warning("POVHandActionController: Cannot open %s" % CALIBRATION_JSON_PATH)
		return
	var parsed: Variant = JSON.parse_string(fa.get_as_text())
	fa.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("POVHandActionController: Invalid JSON in %s" % CALIBRATION_JSON_PATH)
		return
	var root_dict: Dictionary = parsed as Dictionary
	var cam_dict: Dictionary = root_dict.get("pov_camera", {}) as Dictionary
	var cam_pos_arr: Array = cam_dict.get("position", [0.0, 1.62, 0.04]) as Array
	if cam_pos_arr.size() >= 3:
		_calibration_cam_pos = Vector3(float(cam_pos_arr[0]), float(cam_pos_arr[1]), float(cam_pos_arr[2]))
	var sockets_dict: Variant = root_dict.get("sockets", {})
	if typeof(sockets_dict) == TYPE_DICTIONARY:
		_calibration_sockets = sockets_dict as Dictionary
	var clips_dict: Variant = root_dict.get("clips", {})
	if typeof(clips_dict) == TYPE_DICTIONARY:
		_calibration_clips = clips_dict as Dictionary


func _build_pov_hand_rig() -> void:
	if _rig_root != null:
		return
	var packed: PackedScene = ResourceLoader.load(POV_RIG_GLB_PATH) as PackedScene
	if not packed:
		push_warning("POVHandActionController: Failed to load %s" % POV_RIG_GLB_PATH)
		return

	_rig_root = packed.instantiate() as Node3D
	_rig_root.name = "POVHandRig"
	# Arms animate forward toward -Z (matching Camera3D forward).
	# Placing _rig_root at -pov_camera.position (0, -1.62, -0.04) with zero rotation reproduces the exact Three.js POV view.
	_rig_root.position = -_calibration_cam_pos
	_rig_root.rotation = Vector3.ZERO
	add_child(_rig_root)

	_skeleton = _find_node_by_class(_rig_root, "Skeleton3D") as Skeleton3D
	_anim_player = _find_node_by_class(_rig_root, "AnimationPlayer") as AnimationPlayer
	if _anim_player:
		_anim_player.stop()

	_prop_socket_r = _rig_root.find_child("PropSocket_R", true, false) as Node3D
	_prop_socket_l = _rig_root.find_child("PropSocket_L", true, false) as Node3D

	# Fallback: if PropSocket_R / PropSocket_L are not direct children in the skinned tree,
	# attach BoneAttachment3D to Hand_R / Hand_L with exact local_offset from pov_prop_calibration.json.
	if _skeleton != null:
		if _prop_socket_r == null:
			_prop_socket_r = _create_bone_socket("PropSocket_R", "Hand_R", Vector3(0.022, -0.074, -0.022))
		if _prop_socket_l == null:
			_prop_socket_l = _create_bone_socket("PropSocket_L", "Hand_L", Vector3(-0.022, -0.074, -0.022))

		var hide_ids: Array[int] = []
		for bn in HIDE_NON_ARM_BONES:
			var bid: int = _skeleton.find_bone(bn)
			if bid >= 0:
				hide_ids.append(bid)
		_hide_bone_ids = PackedInt32Array(hide_ids)
		_apply_non_arm_bone_mask()

	if not _prop_socket_r or not _prop_socket_l:
		push_warning("POVHandActionController: PropSocket_R or PropSocket_L unavailable in %s" % POV_RIG_GLB_PATH)

	# Hide all 5 Operator_Head_* meshes and non-arm gear meshes while keeping skinned Operator_Body,
	# gloves, elbow pads, and watch visible; disable shadows on the POV rig.
	_configure_rig_visibility(_rig_root, false)

	# Warm sparkle glint point light for Red Item show-off inspect
	_glint_light = OmniLight3D.new()
	_glint_light.name = "InspectGlintLight"
	_glint_light.light_color = Color(1.0, 0.90, 0.68)
	_glint_light.light_energy = 0.0
	_glint_light.omni_range = 1.25
	_glint_light.shadow_enabled = false
	_glint_light.position = Vector3(0.04, 0.04, -0.34)
	_glint_light.visible = false
	add_child(_glint_light)


func _create_bone_socket(socket_name: String, default_bone: String, default_offset: Vector3) -> Node3D:
	var cfg: Dictionary = _calibration_sockets.get(socket_name, {}) as Dictionary
	var bone_name: String = str(cfg.get("parent_bone", default_bone))
	var off_vec: Vector3 = default_offset
	var off_arr: Array = cfg.get("local_offset", []) as Array
	if off_arr.size() >= 3:
		off_vec = Vector3(float(off_arr[0]), float(off_arr[1]), float(off_arr[2]))

	var attach := BoneAttachment3D.new()
	attach.name = socket_name + "_Attach"
	attach.bone_name = bone_name
	_skeleton.add_child(attach)

	var sock := Node3D.new()
	sock.name = socket_name
	sock.position = off_vec
	attach.add_child(sock)
	return sock


func _apply_non_arm_bone_mask() -> void:
	if not _skeleton:
		return
	for bid in _hide_bone_ids:
		_skeleton.set_bone_pose_scale(bid, Vector3(0.001, 0.001, 0.001))


func _sync_bone_attachments() -> void:
	if not _skeleton:
		return
	_skeleton.force_update_all_bone_transforms()
	for sock in [_prop_socket_l, _prop_socket_r]:
		if is_instance_valid(sock):
			var p := (sock as Node3D).get_parent()
			if p is BoneAttachment3D:
				(p as BoneAttachment3D).on_skeleton_update()


func _configure_rig_visibility(node: Node, inside_hidden_branch: bool) -> void:
	var hide_branch: bool = inside_hidden_branch or (node.name in HIDE_BRANCH_NAMES)
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nm_low: String = mi.name.to_lower()
		var should_hide: bool = hide_branch or nm_low.begins_with("operator_head_")
		mi.visible = not should_hide
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_configure_rig_visibility(c, hide_branch)


func _find_node_by_class(root_node: Node, target_class: String) -> Node:
	if root_node.get_class() == target_class:
		return root_node
	for c in root_node.get_children():
		var found: Node = _find_node_by_class(c, target_class)
		if found != null:
			return found
	return null


func is_supported_med_role(med_role: String) -> bool:
	return med_role.to_lower() in SUPPORTED_MED_ROLES


func is_red_inspect_item(item_id: String) -> bool:
	if item_id in RED_INSPECT_IDS:
		return true
	if ItemCatalog:
		var item: ItemData = ItemCatalog.get_item(item_id)
		if item and item.inspect_cinematic:
			return true
	return false


func get_calibration_clips() -> Dictionary:
	return _calibration_clips


func play_med_action(item_id: String, med_role: String, use_time_sec: float = 3.0) -> bool:
	if _rig_root == null:
		_build_pov_hand_rig()
	var role: String = med_role.to_lower().strip_edges()
	if role.is_empty() and ItemCatalog:
		var it_lookup: ItemData = ItemCatalog.get_item(item_id)
		if it_lookup:
			role = it_lookup.med_role.to_lower()
	if not is_supported_med_role(role):
		role = "medkit"

	if is_active:
		stop_action(true)

	var item: ItemData = ItemCatalog.get_item(item_id) if ItemCatalog else null
	var clip_name: String = str(MED_ROLE_CLIP_MAP.get(role, "Med_Medkit"))
	var clip_cfg: Dictionary = _calibration_clips.get(clip_name, {}) as Dictionary

	current_kind = "med"
	current_item_id = item_id
	current_med_role = role
	current_clip_name = clip_name
	current_display_name = item.display_name if item else item_id
	elapsed = 0.0
	duration = maxf(0.4, use_time_sec)
	_sfx_stage = 0
	_stim_flashed = false
	is_active = true

	_attach_calibrated_prop(item, clip_cfg)

	if _glint_light:
		_glint_light.visible = false
		_glint_light.light_energy = 0.0

	visible = true
	_play_baked_clip(clip_name, duration)
	_apply_non_arm_bone_mask()
	_sync_bone_attachments()
	_update_pivot_anims(0.0)
	set_process(true)
	_play_med_start_sfx(role)
	action_started.emit("med", current_item_id, current_display_name)
	return true


func play_red_inspect(item_id: String) -> bool:
	if not is_red_inspect_item(item_id):
		return false
	if _rig_root == null:
		_build_pov_hand_rig()
	if is_active:
		stop_action(true)

	var item: ItemData = ItemCatalog.get_item(item_id) if ItemCatalog else null
	var clip_name: String = str(RED_INSPECT_CLIP_MAP.get(item_id, "Inspect_Red_Golden_Lion"))
	var clip_cfg: Dictionary = _calibration_clips.get(clip_name, {}) as Dictionary

	current_kind = "inspect"
	current_item_id = item_id
	current_med_role = ""
	current_clip_name = clip_name
	current_display_name = item.display_name if item else item_id
	elapsed = 0.0
	duration = maxf(0.5, float(clip_cfg.get("duration_s", RED_INSPECT_DURATION)))
	_sfx_stage = 0
	_stim_flashed = false
	is_active = true

	_attach_calibrated_prop(item, clip_cfg)

	if _glint_light:
		_glint_light.visible = true
		_glint_light.light_energy = 0.35

	visible = true
	_play_baked_clip(clip_name, duration)
	_apply_non_arm_bone_mask()
	_sync_bone_attachments()
	_update_pivot_anims(0.0)
	set_process(true)
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_extract_success", -6.0, 1.18, 1.25)
	inspect_banner_changed.emit(true, current_display_name)
	action_started.emit("inspect", current_item_id, current_display_name)
	return true


func _play_baked_clip(clip_name: String, target_duration: float) -> void:
	_clip_speed_scale = 1.0
	if not _anim_player:
		return
	if not _anim_player.has_animation(clip_name):
		push_warning("POVHandActionController: Animation clip '%s' not found" % clip_name)
		return
	var anim: Animation = _anim_player.get_animation(clip_name)
	if anim:
		anim.loop_mode = Animation.LOOP_NONE
		var clip_len: float = maxf(0.1, anim.length)
		_clip_speed_scale = clip_len / maxf(0.1, target_duration)
	_anim_player.speed_scale = _clip_speed_scale
	_anim_player.play(clip_name)
	_anim_player.seek(0.0, true)


func stop_action(cancelled: bool = true) -> void:
	var was_active: bool = is_active
	var prev_kind: String = current_kind
	var prev_item: String = current_item_id

	is_active = false
	current_kind = ""
	current_item_id = ""
	current_med_role = ""
	current_clip_name = ""
	current_display_name = ""
	elapsed = 0.0
	_clip_speed_scale = 1.0
	_sfx_stage = 0
	_stim_flashed = false

	if _anim_player:
		_anim_player.stop()

	_clear_active_prop()
	if _glint_light:
		_glint_light.visible = false
		_glint_light.light_energy = 0.0
	visible = false
	set_process(false)

	if prev_kind == "inspect":
		inspect_banner_changed.emit(false, "")
	if was_active:
		action_finished.emit(prev_kind, prev_item, cancelled)


func _clear_active_prop() -> void:
	_active_pivot_anims.clear()
	if is_instance_valid(_active_prop):
		_active_prop.queue_free()
	_active_prop = null


func _attach_calibrated_prop(item: ItemData, clip_cfg: Dictionary) -> void:
	_clear_active_prop()

	var socket_name: String = str(clip_cfg.get("socket", "PropSocket_R"))
	var socket: Node3D = _prop_socket_l if socket_name == "PropSocket_L" else _prop_socket_r
	if not socket or not is_instance_valid(socket):
		return

	var holder := Node3D.new()
	holder.name = "ActivePOVProp"
	holder.rotation_order = EULER_ORDER_XYZ

	var pos_arr: Array = clip_cfg.get("offset_pos", [0.0, 0.0, 0.0]) as Array
	if pos_arr.size() >= 3:
		holder.position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))

	var rot_arr: Array = clip_cfg.get("offset_rot_deg", [0.0, 0.0, 0.0]) as Array
	if rot_arr.size() >= 3:
		holder.rotation = Vector3(
			deg_to_rad(float(rot_arr[0])),
			deg_to_rad(float(rot_arr[1])),
			deg_to_rad(float(rot_arr[2]))
		)

	socket.add_child(holder)
	_active_prop = holder

	# Resolve model path: prefer item.model_path, fallback to clip_cfg.prop_glb
	var model_path: String = item.model_path if item else ""
	var cfg_glb: String = str(clip_cfg.get("prop_glb", ""))
	if (model_path.is_empty() or not ResourceLoader.exists(model_path)) and not cfg_glb.is_empty():
		model_path = PROP_LOOT_DIR + cfg_glb

	var model_inst: Node3D = null
	if not model_path.is_empty() and ResourceLoader.exists(model_path):
		var packed: PackedScene = _prop_scene_cache.get(model_path, null) as PackedScene
		if packed == null:
			packed = ResourceLoader.load(model_path) as PackedScene
			if packed != null:
				_prop_scene_cache[model_path] = packed
		if packed != null:
			model_inst = packed.instantiate() as Node3D

	if model_inst == null:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.12, 0.06)
		mi.mesh = bm
		model_inst = mi

	holder.add_child(model_inst)

	# Compute full hierarchy AABB, scale proportionally to target_size_m, and align anchor ("bottom" or "center")
	var merged_aabb: AABB = _compute_hierarchy_aabb(model_inst, Transform3D.IDENTITY)
	var max_dim: float = maxf(0.005, maxf(merged_aabb.size.x, maxf(merged_aabb.size.y, merged_aabb.size.z)))
	var target_size_m: float = float(clip_cfg.get("target_size_m", 0.15))
	var sc: float = clampf(target_size_m / max_dim, 0.05, 5.0)
	model_inst.scale = Vector3.ONE * sc

	var anchor: String = str(clip_cfg.get("anchor", "center"))
	var center: Vector3 = merged_aabb.get_center()
	if anchor == "bottom":
		model_inst.position = Vector3(-center.x, -merged_aabb.position.y, -center.z) * sc
	else:
		model_inst.position = -center * sc

	# Disable shadow casting on POV prop meshes
	var st: Array[Node] = [model_inst]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is GeometryInstance3D:
			(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for c in cur.get_children():
			st.append(c)

	# Cache articulated pivot_anim targets inside model_inst
	var pivot_defs: Array = clip_cfg.get("pivot_anim", []) as Array
	for p_raw in pivot_defs:
		if typeof(p_raw) != TYPE_DICTIONARY:
			continue
		var p_def: Dictionary = p_raw as Dictionary
		var target_name: String = str(p_def.get("node", ""))
		if target_name.is_empty():
			continue
		var target_node: Node3D = model_inst.find_child(target_name, true, false) as Node3D
		if target_node == null:
			continue
		target_node.rotation_order = EULER_ORDER_XYZ
		_active_pivot_anims.append({
			"node": target_node,
			"property": str(p_def.get("property", "rotation")),
			"axis": str(p_def.get("axis", "x")).to_lower(),
			"from": float(p_def.get("from", 0.0)),
			"to": float(p_def.get("to", 0.0)),
			"unit": str(p_def.get("unit", "deg")).to_lower(),
			"t_start": float(p_def.get("t_start", 0.0)),
			"t_end": float(p_def.get("t_end", 1.0)),
			"hold_until": float(p_def.get("hold_until", 999.0)),
			"close_end": float(p_def.get("close_end", 999.0)),
			"base_pos": target_node.position,
			"base_rot": target_node.rotation,
			"base_scale": target_node.scale
		})


func _compute_hierarchy_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var stack: Array = [[node, parent_xform]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var cur: Node = entry[0] as Node
		var xform: Transform3D = entry[1] as Transform3D
		if cur is Node3D and cur != node:
			xform = xform * (cur as Node3D).transform
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var local_box: AABB = (cur as MeshInstance3D).mesh.get_aabb()
			var world_box: AABB = xform * local_box
			if not has_any:
				result = world_box
				has_any = true
			else:
				result = result.merge(world_box)
		for c in cur.get_children():
			stack.append([c, xform])
	return result if has_any else AABB(Vector3(-0.05, -0.05, -0.05), Vector3(0.10, 0.10, 0.10))


func _update_pivot_anims(clip_time: float) -> void:
	for entry in _active_pivot_anims:
		var target_node: Node3D = entry["node"] as Node3D
		if not is_instance_valid(target_node):
			continue
		var t_start: float = float(entry["t_start"])
		var t_end: float = float(entry["t_end"])
		var hold_until: float = float(entry["hold_until"])
		var close_end: float = float(entry["close_end"])

		var progress: float = 0.0
		if clip_time <= t_start:
			progress = 0.0
		elif clip_time < t_end:
			progress = smoothstep(t_start, maxf(t_start + 0.001, t_end), clip_time)
		elif close_end > hold_until + 0.001 and clip_time > hold_until:
			progress = 1.0 - smoothstep(hold_until, close_end, clip_time)
		else:
			progress = 1.0

		var val: float = lerpf(float(entry["from"]), float(entry["to"]), progress)
		var prop_kind: String = str(entry["property"])
		var axis: String = str(entry["axis"])
		var unit: String = str(entry["unit"])

		if prop_kind == "rotation":
			var rad_val: float = deg_to_rad(val) if unit == "deg" else val
			var rot: Vector3 = entry["base_rot"] as Vector3
			if axis == "x":
				rot.x += rad_val
			elif axis == "y":
				rot.y += rad_val
			else:
				rot.z += rad_val
			target_node.rotation = rot
		elif prop_kind == "position":
			var pos: Vector3 = entry["base_pos"] as Vector3
			if axis == "x":
				pos.x += val
			elif axis == "y":
				pos.y += val
			else:
				pos.z += val
			target_node.position = pos
		elif prop_kind == "liquidScaleY" or unit == "scale_y":
			var sc: Vector3 = entry["base_scale"] as Vector3
			sc.y = maxf(0.01, sc.y * val)
			target_node.scale = sc


func _play_med_start_sfx(role: String) -> void:
	if not SabronisAudio:
		return
	match role:
		"bandage":
			SabronisAudio.play_sfx("sfx_loot_pickup", -5.0, 0.86, 0.94)
		"medkit":
			SabronisAudio.play_sfx("sfx_container_open", -4.0, 1.05, 1.15)
		"splint":
			SabronisAudio.play_sfx("sfx_container_open", -5.0, 0.88, 0.96)
		"surgical":
			SabronisAudio.play_sfx("sfx_container_open", -4.0, 1.12, 1.22)
		"painkiller":
			SabronisAudio.play_sfx("sfx_ui_click", -3.0, 1.15, 1.28)
		"stim":
			SabronisAudio.play_sfx("sfx_reload_pistol", -6.0, 1.32, 1.42)


func _process(delta: float) -> void:
	if not is_active:
		return
	elapsed += delta
	var t: float = clampf(elapsed / maxf(0.1, duration), 0.0, 1.0)
	var clip_time: float = elapsed * _clip_speed_scale

	_apply_non_arm_bone_mask()
	_sync_bone_attachments()
	_update_pivot_anims(clip_time)

	if current_kind == "inspect":
		if _glint_light:
			var glint_pulse: float = sin(clampf((t - 0.12) / 0.76, 0.0, 1.0) * PI)
			_glint_light.light_energy = 1.45 * glint_pulse
			_glint_light.position = Vector3(lerpf(-0.14, 0.14, t), 0.04, -0.34)
		if t >= 1.0:
			stop_action(false)
	elif current_kind == "med":
		_process_med_cues(current_med_role, t)
		if t >= 1.0:
			stop_action(false)


func _process_med_cues(role: String, t: float) -> void:
	match role:
		"bandage":
			if _sfx_stage == 0 and t >= 0.45:
				_sfx_stage = 1
				if SabronisAudio:
					SabronisAudio.play_sfx("sfx_loot_pickup", -6.0, 0.92, 1.02)
		"medkit":
			if _sfx_stage == 0 and t >= 0.50:
				_sfx_stage = 1
				if SabronisAudio:
					SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.85, 0.95)
		"splint":
			if _sfx_stage == 0 and t >= 0.55:
				_sfx_stage = 1
				if SabronisAudio:
					SabronisAudio.play_sfx("sfx_reload_pistol", -7.0, 0.85, 0.95)
		"surgical":
			if _sfx_stage < 3 and t >= (0.25 + float(_sfx_stage) * 0.25):
				_sfx_stage += 1
				if SabronisAudio:
					SabronisAudio.play_sfx("sfx_ui_click", -4.0, 1.18, 1.32)
				camera_nudge_requested.emit(randf_range(-0.6, 0.6), randf_range(-0.9, 0.9))
		"painkiller":
			if _sfx_stage == 0 and t >= 0.45:
				_sfx_stage = 1
				if SabronisAudio:
					SabronisAudio.play_sfx("sfx_loot_pickup", -5.0, 1.25, 1.35)
				camera_nudge_requested.emit(8.0, 0.0)
		"stim":
			if not _stim_flashed and t >= 0.52:
				_stim_flashed = true
				if SabronisAudio:
					SabronisAudio.play_sfx("sfx_ui_click", -2.0, 1.38, 1.48)
				stim_flash_triggered.emit()
				camera_nudge_requested.emit(-1.4, 1.6)
