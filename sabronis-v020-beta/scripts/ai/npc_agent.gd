extends CharacterBody3D
class_name SabronisNPCAgent

## Tactical PvE NPC controller supporting 5 archetypes (Security, Patrol, Hostile,
## Civilian, Trader), per-bone hitboxes, procedural directional flinch,
## PhysicalBoneSimulator3D ragdoll physics, and lootable corpse conversion.

signal died(npc: SabronisNPCAgent, killer_bone: String)
signal trader_interacted(npc: SabronisNPCAgent)

enum AIState { IDLE, PATROL, AWARE, INVESTIGATE, ENGAGED, RETREAT, LOOTING, HEALING, DISABLED }
enum BotTier { SCAV, PMC }

const ARCHETYPE_CONFIGS := {
	"npc_security": {
		"display_name": "Security Guard",
		"max_hp": 120.0,
		"walk_speed": 2.2,
		"run_speed": 4.2,
		"sight_range": 24.0,
		"fov_deg": 100.0,
		"weapon_id": "wpn_sbr74m_base",
		"hostile": true,
		"armor_chest": 0.85,
		"patrol_radius": 3.5,
		"loot": [["loot_gear_ammo_box", 1], ["loot_med_ifak_pouch", 1], ["loot_elec_mil_radio", 1]]
	},
	"npc_patrol": {
		"display_name": "Patrol Scout",
		"max_hp": 95.0,
		"walk_speed": 2.6,
		"run_speed": 5.0,
		"sight_range": 26.0,
		"fov_deg": 115.0,
		"weapon_id": "wpn_k9_smg_base",
		"hostile": true,
		"armor_chest": 0.95,
		"patrol_radius": 6.5,
		"loot": [["loot_food_mre_pack", 1], ["loot_med_bandage_roll", 2], ["loot_elec_battery_pack", 1]]
	},
	"npc_hostile": {
		"display_name": "Hostile Raider",
		"max_hp": 105.0,
		"walk_speed": 2.4,
		"run_speed": 4.8,
		"sight_range": 25.0,
		"fov_deg": 110.0,
		"weapon_id": "wpn_v870_shotgun_base",
		"hostile": true,
		"armor_chest": 0.90,
		"patrol_radius": 5.0,
		"loot": [["loot_val_antique_watch", 1], ["loot_med_injector_stim", 1], ["loot_gear_ammo_box", 1]]
	},
	"npc_civilian": {
		"display_name": "Industrial Civilian",
		"max_hp": 65.0,
		"walk_speed": 1.9,
		"run_speed": 5.3,
		"sight_range": 20.0,
		"fov_deg": 120.0,
		"weapon_id": "",
		"hostile": false,
		"armor_chest": 1.0,
		"patrol_radius": 4.0,
		"loot": [["loot_food_canned_ration", 1], ["loot_ind_copper_coil", 1]]
	},
	"npc_trader": {
		"display_name": "Quartermaster Trader",
		"max_hp": 250.0,
		"walk_speed": 0.0,
		"run_speed": 0.0,
		"sight_range": 14.0,
		"fov_deg": 140.0,
		"weapon_id": "",
		"hostile": false,
		"armor_chest": 1.0,
		"patrol_radius": 0.0,
		"loot": []
	},
	"npc_pmc": {
		"display_name": "PMC Operator",
		"max_hp": 155.0,
		"walk_speed": 2.65,
		"run_speed": 5.35,
		"sight_range": 32.0,
		"fov_deg": 120.0,
		"weapon_id": "wpn_sbr74m_base",
		"hostile": true,
		"armor_chest": 0.68,
		"patrol_radius": 12.0,
		"spread_deg": 2.4,
		"loot": [
			["loot_med_trauma_case", 1],
			["med_military_medkit", 1],
			["loot_val_antique_watch", 1],
			["gear_armor_t4_heavy_assault", 1],
			["loot_gear_ammo_box", 1]
		]
	}
}

# 12 core ragdoll bones including Spine (balanced <= 3:1 mass ratio, no Root/Shoulder/Hand/Foot)
const RAGDOLL_SPECS := [
	{"bone": "Hips", "child": "Spine", "mass": 15.0, "radius": 0.082, "joint": "none"},
	{"bone": "Spine", "child": "Chest", "mass": 14.0, "radius": 0.088, "joint": "cone", "swing": 20.0, "twist": 15.0, "bias": 0.3, "softness": 0.85},
	{"bone": "Chest", "child": "Neck", "mass": 15.0, "radius": 0.095, "joint": "cone", "swing": 24.0, "twist": 18.0, "bias": 0.3, "softness": 0.85},
	{"bone": "Head", "child": "", "mass": 5.5, "radius": 0.080, "height": 0.19, "joint": "cone", "swing": 35.0, "twist": 30.0},
	{"bone": "UpperArm_L", "child": "LowerArm_L", "mass": 5.5, "radius": 0.040, "joint": "cone", "swing": 55.0, "twist": 30.0},
	{"bone": "LowerArm_L", "child": "Hand_L", "mass": 5.0, "radius": 0.036, "joint": "hinge", "lower": 0.0, "upper": 115.0},
	{"bone": "UpperArm_R", "child": "LowerArm_R", "mass": 5.5, "radius": 0.040, "joint": "cone", "swing": 55.0, "twist": 30.0},
	{"bone": "LowerArm_R", "child": "Hand_R", "mass": 5.0, "radius": 0.036, "joint": "hinge", "lower": 0.0, "upper": 115.0},
	{"bone": "UpperLeg_L", "child": "LowerLeg_L", "mass": 8.0, "radius": 0.064, "joint": "cone", "swing": 50.0, "twist": 22.0},
	{"bone": "LowerLeg_L", "child": "Foot_L", "mass": 5.5, "radius": 0.050, "joint": "hinge", "lower": -115.0, "upper": 2.0},
	{"bone": "UpperLeg_R", "child": "LowerLeg_R", "mass": 8.0, "radius": 0.064, "joint": "cone", "swing": 50.0, "twist": 22.0},
	{"bone": "LowerLeg_R", "child": "Foot_R", "mass": 5.5, "radius": 0.050, "joint": "hinge", "lower": -115.0, "upper": 2.0}
]

const RAGDOLL_SELF_EXEMPT_PAIRS := [
	["Hips", "Spine"],
	["Spine", "Chest"],
	["Hips", "Chest"],
	["Chest", "Head"],
	["Spine", "Head"],
	["Chest", "UpperArm_L"],
	["Spine", "UpperArm_L"],
	["UpperArm_L", "LowerArm_L"],
	["Chest", "UpperArm_R"],
	["Spine", "UpperArm_R"],
	["UpperArm_R", "LowerArm_R"],
	["Hips", "UpperLeg_L"],
	["Spine", "UpperLeg_L"],
	["UpperLeg_L", "LowerLeg_L"],
	["Hips", "UpperLeg_R"],
	["Spine", "UpperLeg_R"],
	["UpperLeg_R", "LowerLeg_R"]
]

const RAGDOLL_PARENT_TETHERS := [
	["Spine", "Hips", 0.24],
	["Chest", "Spine", 0.28],
	["Head", "Chest", 0.34],
	["UpperArm_L", "Chest", 0.33],
	["LowerArm_L", "UpperArm_L", 0.34],
	["UpperArm_R", "Chest", 0.33],
	["LowerArm_R", "UpperArm_R", 0.34],
	["UpperLeg_L", "Hips", 0.42],
	["LowerLeg_L", "UpperLeg_L", 0.48],
	["UpperLeg_R", "Hips", 0.42],
	["LowerLeg_R", "UpperLeg_R", 0.48]
]

const HITBOX_MULTIPLIERS := {
	"Head": 2.5,
	"Chest": 1.0,
	"Spine": 1.0,
	"Hips": 0.95,
	"UpperArm_L": 0.7,
	"LowerArm_L": 0.7,
	"UpperArm_R": 0.7,
	"LowerArm_R": 0.7,
	"UpperLeg_L": 0.75,
	"LowerLeg_L": 0.75,
	"UpperLeg_R": 0.75,
	"LowerLeg_R": 0.75
}

const MAX_STEP_HEIGHT := 0.50

# Calibrated grip palm centers in Hand_R / Hand_L bone local space (verified on npc_*.glb)
const PALM_IN_HAND_R := Vector3(-0.015, -0.056, -0.032)
const PALM_IN_HAND_L := Vector3(0.020, -0.082, -0.020)

@export var archetype: String = "npc_security"
@export var bot_tier: BotTier = BotTier.SCAV
@export var is_elite: bool = false
@export var faction: String = "scav"
@export var squad_id: int = -1
@export var pmc_accent_color: Color = Color(0.22, 0.72, 0.95)
@export var combat_active: bool = true
@export var show_status_label: bool = true
@export var custom_display_name: String = ""
@export var start_patrolling: bool = false
@export var lazy_ragdoll: bool = false
@export var far_cull_distance: float = 95.0

@onready var main_col: CollisionShape3D = $CollisionShape3D
@onready var model_holder: Node3D = $ModelHolder
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var status_label: Label3D = $StatusLabel

var state: AIState = AIState.IDLE
var hp: float = 100.0
var max_hp: float = 100.0
var display_name: String = "NPC"

var _config: Dictionary = {}
var _model_instance: Node3D
var _anim_player: AnimationPlayer
var _skeleton: Skeleton3D
var _phys_sim: PhysicalBoneSimulator3D
var _phys_bones: Dictionary = {} # bone_name -> PhysicalBone3D
var _hitbox_bodies: Array[StaticBody3D] = []
var _hitbox_attachs: Array[BoneAttachment3D] = []
var _fallback_hitbox: SabronisBoneHitbox = null
var _fallback_hitbox_col: CollisionShape3D = null
var _detailed_hitboxes_active: bool = false
var _weapon_visual: Node3D
var _weapon_underbarrel_local: Vector3 = Vector3(0.0, 0.02, -0.28)
var _dropped_weapon_body: RigidBody3D = null
var _dropped_weapon_proxy: SabronisInteractProxy = null
var _weapon_attachments: Dictionary = {}
var _dropped_weapon_aabb_center: Vector3 = Vector3.ZERO
var _muzzle_light: OmniLight3D
var _muzzle_timer: float = 0.0
var _cached_player_dist: float = 999.0
var _sensor_timer: float = 0.0
var _last_seen_player: bool = false
var _ai_half_tick: bool = false
var _last_nav_target: Vector3 = Vector3(1e6, 0.0, 1e6)

# Procedural 2-mode tactical upper-body weapon hold + 2-bone arm IK cache
var _is_armed: bool = false
var _tactical_ready: float = 0.0
var _walk_bob_time: float = 0.0
var _recoil_kick: float = 0.0
var _bone_idx: Dictionary = {}
var _ik_b_spine: int = -1
var _ik_b_chest: int = -1
var _ik_b_neck: int = -1
var _ik_b_head: int = -1
var _ik_b_sh_r: int = -1
var _ik_b_ua_r: int = -1
var _ik_b_la_r: int = -1
var _ik_b_hd_r: int = -1
var _ik_b_sh_l: int = -1
var _ik_b_ua_l: int = -1
var _ik_b_la_l: int = -1
var _ik_b_hd_l: int = -1
var _ik_elbow: Vector3 = Vector3.ZERO
var _ik_wrist: Vector3 = Vector3.ZERO
var _step_motion_params := PhysicsTestMotionParameters3D.new()
var _step_motion_res := PhysicsTestMotionResult3D.new()
var _far_process_poll_t: float = 0.0
var _far_phys_poll_t: float = 0.0
var _rest_basis_ua_r: Basis = Basis.IDENTITY
var _rest_basis_la_r: Basis = Basis.IDENTITY
var _rest_basis_ua_l: Basis = Basis.IDENTITY
var _rest_basis_la_l: Basis = Basis.IDENTITY
var _len_ua_r: float = 0.2644
var _len_la_r: float = 0.2426
var _len_ua_l: float = 0.2644
var _len_la_l: float = 0.2426

var _spawn_origin: Vector3 = Vector3.ZERO
var _patrol_points: Array[Vector3] = []
var _patrol_idx: int = 0
var _state_timer: float = 0.0
var _has_retreated: bool = false
var _investigate_pos: Vector3 = Vector3.ZERO
var _target_player: Node3D = null
var _combat_target: Node3D = null
var _burst_shots_left: int = 0
var _shoot_cooldown: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 1.5
var _stuck_check_timer: float = 0.0
var _stuck_last_pos: Vector3 = Vector3.ZERO
var _stuck_sidestep_dir: float = 1.0
var _stuck_sidestep_timer: float = 0.0
var _stuck_strike_count: int = 0
var _door_check_timer: float = 0.0
var _bot_step_timer: float = 0.25
var _whisker_query := PhysicsRayQueryParameters3D.new()
var _los_query := PhysicsRayQueryParameters3D.new()
var _whisker_cache_dir: Vector3 = Vector3.ZERO
var _whisker_cache_pos: Vector3 = Vector3.ZERO
var _whisker_cache_result: Vector3 = Vector3.ZERO
var _whisker_cache_until: float = 0.0
const WHISKER_INTERVAL: float = 0.18
var _nav_snap_last_in: Vector3 = Vector3(1e6, 0.0, 1e6)
var _nav_snap_last_out: Vector3 = Vector3.ZERO
var _nav_snap_last_map: RID = RID()
var _loot_waypoints: Array[Vector3] = []
var _loot_wp_idx: int = 0
var _looting_duration: float = 3.0
var _heals_remaining: int = 0
var _wants_heal: bool = false
var _heal_timer: float = 0.0
var _retreat_no_los_timer: float = 0.0

# Arena Breakout TDD: Perception, Blackboard Memory, Accuracy Scaling, Stamina, Leash & AI-vs-AI
const PMC_FAKE_LOOT_POOL := [
	["loot_val_antique_watch", 1],
	["loot_elec_mil_radio", 1],
	["loot_med_injector_stim", 1],
	["loot_gear_ammo_box", 1],
	["loot_food_mre_pack", 1],
	["loot_elec_battery_pack", 1],
	["med_painkiller_bottle", 1]
]
var _detection_meter: float = 0.0
var _reaction_delay_timer: float = 0.0
var _counter_snipe_timer: float = 0.0
var _lkp: Vector3 = Vector3.ZERO
var _aim_lock_timer: float = 0.0
var _target_exposed_time: float = 0.0
var _last_damage_received_time: float = -99.0
var _last_damage_attacker: Node3D = null
var _tactical_rush_timer: float = 0.0
var _stalemate_timer: float = 0.0
var _cover_target: Vector3 = Vector3.ZERO
var _has_cover_target: bool = false
var _first_hit_staggered: bool = false
var _pmc_stamina: float = 100.0
var _pmc_sprinting: bool = false
var _loot_glance_timer: float = 1.6
var _injected_pmc_loot: Array = []
var _max_leash_radius: float = 42.0
var _sim_lod_timer: float = 0.0
var _anim_lod_accum: float = 0.0

# Procedural flinch
var _flinch_bone_idx: int = -1
var _flinch_rot: Quaternion = Quaternion.IDENTITY
var _flinch_weight: float = 0.0
var _hit_react_timer: float = 0.0

# Ragdoll & corpse
var _ragdoll_elapsed: float = 0.0
var _ragdoll_settled: bool = false
var _death_floor_y: float = 0.0
var _pending_impulses: Array[Dictionary] = []
var _corpse_container: SabronisLootContainer = null
var _corpse_proxy: StaticBody3D = null


func _ready() -> void:
	# Run after AnimationPlayer updates so procedural bone flinch layers cleanly on top
	process_priority = 10
	max_slides = 4
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35
	floor_constant_speed = true
	floor_stop_on_slope = true
	floor_block_on_wall = true
	safe_margin = 0.008
	if nav_agent:
		nav_agent.path_desired_distance = 0.75
		nav_agent.target_desired_distance = 0.75
	add_to_group("npc_agents")
	collision_layer = 16
	collision_mask = 1 | 16

	_spawn_origin = global_position
	_stuck_last_pos = global_position
	_setup_voice_player()
	_config = (ARCHETYPE_CONFIGS.get(archetype, ARCHETYPE_CONFIGS["npc_security"]) as Dictionary).duplicate(true)
	if DataManager and DataManager.npc_archetypes.has(archetype):
		var jcfg: Variant = DataManager.npc_archetypes.get(archetype, {})
		if jcfg is Dictionary:
			var jd: Dictionary = jcfg as Dictionary
			if jd.has("display_name"):
				_config["display_name"] = str(jd["display_name"])
			if jd.has("max_hp"):
				_config["max_hp"] = float(jd["max_hp"])
			if jd.has("walk_speed"):
				_config["walk_speed"] = float(jd["walk_speed"])
			if jd.has("run_speed"):
				_config["run_speed"] = float(jd["run_speed"])
			if jd.has("sight_range_m"):
				_config["sight_range"] = float(jd["sight_range_m"])
			if jd.has("is_hostile_to_player"):
				_config["hostile"] = bool(jd["is_hostile_to_player"])
			if jd.has("armor_reduction"):
				_config["armor_chest"] = clampf(1.0 - float(jd["armor_reduction"]), 0.25, 1.0)
			if jd.has("accuracy_spread_deg"):
				_config["spread_deg"] = float(jd["accuracy_spread_deg"])
			if jd.has("weapon_pool") and jd["weapon_pool"] is Array:
				var pool: Array = jd["weapon_pool"] as Array
				if not pool.is_empty():
					_config["weapon_id"] = str(pool[randi() % pool.size()])
	if archetype == "npc_pmc" or bot_tier == BotTier.PMC:
		bot_tier = BotTier.PMC
		is_elite = true
		faction = "pmc"
		_heals_remaining = 2
	elif archetype in ["npc_civilian", "npc_trader"]:
		faction = "neutral"
		_heals_remaining = 0
	else:
		bot_tier = BotTier.SCAV
		if faction.is_empty():
			faction = "scav"
		_heals_remaining = 0

	display_name = custom_display_name if not custom_display_name.is_empty() else str(_config["display_name"])
	if bot_tier == BotTier.PMC:
		_config["max_hp"] = maxf(float(_config.get("max_hp", 230.0)), 230.0)
		_config["armor_chest"] = minf(float(_config.get("armor_chest", 0.55)), 0.55)
		_config["armor_head"] = 0.52
		_config["sight_range"] = maxf(float(_config.get("sight_range", 60.0)), 60.0)
	elif is_elite:
		_config["max_hp"] = maxf(float(_config.get("max_hp", 130.0)) * 1.50, 195.0)
		_config["armor_chest"] = minf(float(_config.get("armor_chest", 0.68)), 0.62)
		_config["armor_head"] = 0.62
		_config["sight_range"] = maxf(float(_config.get("sight_range", 48.0)), 52.0)
		_heals_remaining = maxi(_heals_remaining, 1)
	else:
		_config["armor_head"] = 0.90
	max_hp = float(_config["max_hp"])
	hp = max_hp

	_build_patrol_points()
	_spawn_npc_model()
	_setup_trader_interaction()

	if status_label:
		status_label.visibility_range_end = 24.0

	if (bool(_config.get("hostile", false)) or start_patrolling) and not _patrol_points.is_empty():
		_patrol_idx = randi() % _patrol_points.size()
		state = AIState.PATROL
	else:
		state = AIState.IDLE
	_update_status_label()


func _build_patrol_points() -> void:
	_patrol_points.clear()
	var r: float = float(_config.get("patrol_radius", 0.0))
	if r <= 0.1:
		return
	r = maxf(r, 6.0)
	var base_ang: float = randf_range(0.0, TAU)
	for i in range(4):
		var ang: float = base_ang + float(i) * (TAU / 4.0) + randf_range(-0.35, 0.35)
		var rad: float = r * randf_range(0.65, 1.15)
		_patrol_points.append(_spawn_origin + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad))


func _spawn_npc_model() -> void:
	for child in model_holder.get_children():
		child.queue_free()
	if is_instance_valid(_dropped_weapon_body):
		_dropped_weapon_body.queue_free()
		_dropped_weapon_body = null
	_weapon_visual = null
	_is_armed = false
	_phys_bones.clear()
	_hitbox_bodies.clear()
	_hitbox_attachs.clear()
	_fallback_hitbox = null
	_fallback_hitbox_col = null
	_detailed_hitboxes_active = false

	var is_pmc: bool = (bot_tier == BotTier.PMC or archetype == "npc_pmc")
	var path := "res://assets/characters/operator_player_fullbody.glb" if is_pmc else ("res://assets/characters/%s.glb" % archetype)
	var packed: PackedScene = load(path)
	if not packed:
		push_warning("SabronisNPCAgent: Failed to load %s" % path)
		return

	_model_instance = packed.instantiate()
	model_holder.add_child(_model_instance)
	_anim_player = _find_animation_player(_model_instance)
	_skeleton = _find_skeleton(_model_instance)

	SabronisMeshOptimizer.optimize_npc_visuals(_model_instance, "operator_player_fullbody" if is_pmc else archetype)
	if is_pmc:
		_apply_pmc_visual_identity()
	_attach_weapon_to_socket()
	if _skeleton:
		_configure_bone_attachments()
		_cache_arm_ik_skeleton_data()
		_build_fallback_hitbox()
		if not lazy_ragdoll:
			_build_per_bone_hitboxes()
			_set_detailed_hitboxes_enabled(true)
			_build_physical_ragdoll()
		else:
			_set_detailed_hitboxes_enabled(false)

	_sensor_timer = randf_range(0.0, 0.25)
	_play_anim("Idle", true)


func _apply_pmc_visual_identity() -> void:
	if not _model_instance:
		return
	# Ensure ALL operator meshes (including Operator_Head_*) stay visible on Rival PMCs
	var stack: Array[Node] = [_model_instance]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			(cur as MeshInstance3D).visible = true
		for ch in cur.get_children():
			stack.append(ch)
	# Attach tactical colored armbands to UpperArm_L and UpperArm_R for instant IFF
	if _skeleton:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = pmc_accent_color
		mat.roughness = 0.55
		mat.emission_enabled = true
		mat.emission = pmc_accent_color * 0.28
		for arm_bone in ["UpperArm_L", "UpperArm_R"]:
			var b_idx: int = _skeleton.find_bone(arm_bone)
			if b_idx < 0:
				continue
			var ba := BoneAttachment3D.new()
			ba.name = "PMCArmband_%s" % arm_bone
			ba.bone_name = arm_bone
			ba.bone_idx = b_idx
			_skeleton.add_child(ba)
			var band := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.056
			cyl.bottom_radius = 0.054
			cyl.height = 0.068
			cyl.radial_segments = 10
			band.mesh = cyl
			band.material_override = mat
			band.position = Vector3(0.0, -0.10, 0.0)
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ba.add_child(band)


func _configure_bone_attachments() -> void:
	if not _model_instance or not _skeleton:
		return
	model_holder.transform = Transform3D.IDENTITY
	_model_instance.transform = Transform3D.IDENTITY
	_skeleton.transform = Transform3D.IDENTITY
	var stack: Array[Node] = [_model_instance]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is BoneAttachment3D:
			var ba := cur as BoneAttachment3D
			ba.override_pose = false
			if ba.get_parent() == _skeleton:
				ba.use_external_skeleton = false
			else:
				ba.use_external_skeleton = true
				ba.external_skeleton = ba.get_path_to(_skeleton)
			if not ba.bone_name.is_empty():
				var idx: int = _skeleton.find_bone(ba.bone_name)
				if idx >= 0:
					ba.bone_idx = idx
		for ch in cur.get_children():
			stack.append(ch)


func _cache_arm_ik_skeleton_data() -> void:
	_bone_idx.clear()
	for bn in ["Hips", "Spine", "Chest", "Neck", "Head", "Shoulder_R", "UpperArm_R", "LowerArm_R", "Hand_R", "Shoulder_L", "UpperArm_L", "LowerArm_L", "Hand_L"]:
		_bone_idx[bn] = _skeleton.find_bone(bn)
	_ik_b_spine = _bone_idx.get("Spine", -1)
	_ik_b_chest = _bone_idx.get("Chest", -1)
	_ik_b_neck = _bone_idx.get("Neck", -1)
	_ik_b_head = _bone_idx.get("Head", -1)
	_ik_b_sh_r = _bone_idx.get("Shoulder_R", -1)
	_ik_b_ua_r = _bone_idx.get("UpperArm_R", -1)
	_ik_b_la_r = _bone_idx.get("LowerArm_R", -1)
	_ik_b_hd_r = _bone_idx.get("Hand_R", -1)
	_ik_b_sh_l = _bone_idx.get("Shoulder_L", -1)
	_ik_b_ua_l = _bone_idx.get("UpperArm_L", -1)
	_ik_b_la_l = _bone_idx.get("LowerArm_L", -1)
	_ik_b_hd_l = _bone_idx.get("Hand_L", -1)

	var ua_r: int = _bone_idx.get("UpperArm_R", -1)
	var la_r: int = _bone_idx.get("LowerArm_R", -1)
	var hd_r: int = _bone_idx.get("Hand_R", -1)
	if ua_r >= 0 and la_r >= 0 and hd_r >= 0:
		var v_ua_r: Vector3 = _skeleton.get_bone_rest(la_r).origin
		var v_la_r: Vector3 = _skeleton.get_bone_rest(hd_r).origin
		_len_ua_r = maxf(0.15, v_ua_r.length())
		_len_la_r = maxf(0.15, v_la_r.length())
		_rest_basis_ua_r = _basis_from_down_and_hinge(v_ua_r, Vector3.RIGHT)
		_rest_basis_la_r = _basis_from_down_and_hinge(v_la_r, Vector3.RIGHT)

	var ua_l: int = _bone_idx.get("UpperArm_L", -1)
	var la_l: int = _bone_idx.get("LowerArm_L", -1)
	var hd_l: int = _bone_idx.get("Hand_L", -1)
	if ua_l >= 0 and la_l >= 0 and hd_l >= 0:
		var v_ua_l: Vector3 = _skeleton.get_bone_rest(la_l).origin
		var v_la_l: Vector3 = _skeleton.get_bone_rest(hd_l).origin
		_len_ua_l = maxf(0.15, v_ua_l.length())
		_len_la_l = maxf(0.15, v_la_l.length())
		_rest_basis_ua_l = _basis_from_down_and_hinge(v_ua_l, Vector3.RIGHT)
		_rest_basis_la_l = _basis_from_down_and_hinge(v_la_l, Vector3.RIGHT)


func _attach_weapon_to_socket() -> void:
	_is_armed = false
	var w_id: String = str(_config.get("weapon_id", ""))
	if w_id.is_empty():
		return

	var parent_socket: Node3D = null
	var socket: Node = _model_instance.find_child("Socket_Weapon", true, false)
	if socket and socket is Node3D and socket.get_parent() is BoneAttachment3D:
		parent_socket = socket as Node3D
	elif _skeleton and _skeleton.find_bone("Hand_R") >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = "WeaponHandAttach"
		ba.bone_name = "Hand_R"
		ba.override_pose = false
		_skeleton.add_child(ba)
		var sock := Node3D.new()
		sock.name = "RuntimeWeaponSocket"
		sock.position = Vector3(-0.023, -0.113, -0.025)
		ba.add_child(sock)
		parent_socket = sock
	elif socket and socket is Node3D:
		parent_socket = socket as Node3D

	if not parent_socket:
		return

	var is_hi_kit: bool = (is_elite or bot_tier == BotTier.PMC or archetype in ["npc_patrol", "npc_pmc"])
	if _weapon_attachments.is_empty() and WeaponCatalog and WeaponCatalog.has_method("build_bot_weapon_attachments"):
		_weapon_attachments = WeaponCatalog.build_bot_weapon_attachments(w_id, is_hi_kit)
	var proxy_data: Dictionary = SabronisMeshOptimizer.build_static_weapon_proxy_data(w_id, _weapon_attachments)
	var proxy_mesh: ArrayMesh = proxy_data.get("mesh", null) as ArrayMesh
	if not proxy_mesh:
		return

	var w_mi := MeshInstance3D.new()
	w_mi.name = "MergedNPCWeapon_" + w_id
	w_mi.mesh = proxy_mesh
	w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w_mi.visibility_range_end = 48.0
	w_mi.position = Vector3(0.0, 0.056, -0.008)
	w_mi.rotation = Vector3.ZERO
	parent_socket.add_child(w_mi)
	_weapon_visual = w_mi
	_is_armed = true

	_weapon_underbarrel_local = proxy_data.get("underbarrel_local", Vector3(0.0, 0.02, -0.28))

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.42)
	_muzzle_light.light_energy = 2.6
	_muzzle_light.omni_range = 4.0
	_muzzle_light.visible = false
	_muzzle_light.position = proxy_data.get("muzzle_local", Vector3(0.0, 0.04, -0.45))
	_weapon_visual.add_child(_muzzle_light)


func _slot_to_socket_name(slot: String) -> String:
	match slot:
		"optic": return "Socket_Optic"
		"muzzle": return "Socket_Muzzle"
		"mag": return "Socket_Mag"
		"stock": return "Socket_Stock"
		"underbarrel": return "Socket_Underbarrel"
		"tactical": return "Socket_Tactical"
	return ""


func _build_fallback_hitbox() -> void:
	_fallback_hitbox = SabronisBoneHitbox.new()
	_fallback_hitbox.name = "FallbackHitbox"
	_fallback_hitbox.owner_npc = self
	_fallback_hitbox.bone_name = "Torso"
	_fallback_hitbox.damage_multiplier = 1.0
	_fallback_hitbox.collision_layer = 8
	_fallback_hitbox.collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.78
	col.shape = cap
	col.position = Vector3(0.0, 0.89, 0.0)
	_fallback_hitbox.add_child(col)
	_fallback_hitbox_col = col
	add_child(_fallback_hitbox)


func _set_detailed_hitboxes_enabled(enable: bool) -> void:
	if enable and _hitbox_bodies.is_empty() and _skeleton:
		_build_per_bone_hitboxes()
	_detailed_hitboxes_active = enable
	for hb in _hitbox_bodies:
		if is_instance_valid(hb):
			hb.collision_layer = 8 if enable else 0
			for ch in hb.get_children():
				if ch is CollisionShape3D:
					(ch as CollisionShape3D).disabled = not enable
	for ba in _hitbox_attachs:
		if is_instance_valid(ba):
			if enable:
				var bn: String = str(ba.get_meta("target_bone", ""))
				if not bn.is_empty() and _skeleton:
					ba.bone_idx = _skeleton.find_bone(bn)
			else:
				ba.bone_idx = -1
	if is_instance_valid(_fallback_hitbox):
		_fallback_hitbox.collision_layer = 0 if enable else 8
		if is_instance_valid(_fallback_hitbox_col):
			_fallback_hitbox_col.disabled = enable


func _build_per_bone_hitboxes() -> void:
	for spec in RAGDOLL_SPECS:
		var b_name: String = str(spec["bone"])
		var b_idx: int = _skeleton.find_bone(b_name)
		if b_idx < 0:
			continue

		var att := BoneAttachment3D.new()
		att.name = "HitAttach_%s" % b_name
		att.bone_name = b_name
		att.set_meta("target_bone", b_name)
		_skeleton.add_child(att)
		_hitbox_attachs.append(att)

		var hitbox := SabronisBoneHitbox.new()
		hitbox.name = "Hitbox_%s" % b_name
		hitbox.owner_npc = self
		hitbox.bone_name = b_name
		hitbox.damage_multiplier = float(HITBOX_MULTIPLIERS.get(b_name, 1.0))
		hitbox.collision_layer = 8
		hitbox.collision_mask = 0

		var col := CollisionShape3D.new()
		var seg_info := _get_bone_segment_xform(b_name, str(spec.get("child", "")), float(spec.get("height", 0.22)))
		var radius: float = float(spec["radius"]) * 1.18
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(radius * 2.05, float(seg_info["length"]) * 1.02)
		col.shape = cap
		hitbox.add_child(col)
		hitbox.transform = seg_info["xform"]

		att.add_child(hitbox)
		_hitbox_bodies.append(hitbox)


func _build_physical_ragdoll() -> void:
	_phys_sim = PhysicalBoneSimulator3D.new()
	_phys_sim.name = "RagdollSimulator"
	_skeleton.add_child(_phys_sim)
	_phys_sim.physical_bones_add_collision_exception(get_rid())

	for spec in RAGDOLL_SPECS:
		var b_name: String = str(spec["bone"])
		var b_idx: int = _skeleton.find_bone(b_name)
		if b_idx < 0:
			continue

		var pb := PhysicalBone3D.new()
		pb.name = "Phys_%s" % b_name
		pb.bone_name = b_name
		pb.scale = Vector3.ONE
		pb.mass = float(spec["mass"])
		pb.friction = 0.85
		pb.bounce = 0.0
		pb.linear_damp_mode = PhysicalBone3D.DAMP_MODE_REPLACE
		pb.linear_damp = 1.8
		pb.angular_damp_mode = PhysicalBone3D.DAMP_MODE_REPLACE
		pb.angular_damp = 3.2
		pb.can_sleep = true
		# Layer 8 (128) = Ragdoll, Mask = Layer 1 (World floor/walls ONLY)
		pb.collision_layer = 128
		pb.collision_mask = 1

		var seg_info := _get_bone_segment_xform(b_name, str(spec.get("child", "")), float(spec.get("height", 0.20)))
		var body_xform: Transform3D = seg_info["xform"]
		pb.body_offset = body_xform
		pb.transform = _skeleton.get_bone_global_rest(b_idx) * body_xform

		var b_x: Vector3 = body_xform.basis.x
		var b_y: Vector3 = body_xform.basis.y
		var b_z: Vector3 = body_xform.basis.z
		var j_type: String = str(spec["joint"])
		if j_type == "cone":
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			# Align ConeTwist +X twist axis along bone axis (b_y) so swing_span limits bend symmetrically
			var cone_basis := Basis(b_y, b_z, b_x).orthonormalized()
			pb.joint_offset = body_xform.affine_inverse() * Transform3D(cone_basis, Vector3.ZERO)
			pb.set("joint_constraints/swing_span", float(spec.get("swing", 45.0)))
			pb.set("joint_constraints/twist_span", float(spec.get("twist", 30.0)))
			pb.set("joint_constraints/bias", float(spec.get("bias", 0.3)))
			pb.set("joint_constraints/softness", float(spec.get("softness", 0.85)))
			pb.set("joint_constraints/relaxation", 1.0)
		elif j_type == "hinge":
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
			# Align Hinge +Z rotation axis along anatomical lateral axis (b_x)
			var hx: Vector3 = b_y.cross(b_x).normalized()
			var hinge_basis := Basis(hx, b_y, b_x).orthonormalized()
			pb.joint_offset = body_xform.affine_inverse() * Transform3D(hinge_basis, Vector3.ZERO)
			pb.set("joint_constraints/angular_limit_enabled", true)
			pb.set("joint_constraints/angular_limit_lower", float(spec.get("lower", -90.0)))
			pb.set("joint_constraints/angular_limit_upper", float(spec.get("upper", 90.0)))
			pb.set("joint_constraints/angular_limit_bias", 0.3)
			pb.set("joint_constraints/angular_limit_softness", 0.9)
			pb.set("joint_constraints/angular_limit_relaxation", 1.0)
		elif j_type == "pin":
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_PIN
			pb.joint_offset = body_xform.affine_inverse()
			pb.set("joint_constraints/bias", float(spec.get("bias", 0.3)))
			pb.set("joint_constraints/damping", 1.0)
		else:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE

		var col := CollisionShape3D.new()
		col.scale = Vector3.ONE
		var cap := CapsuleShape3D.new()
		var radius: float = float(spec["radius"]) * 0.85
		cap.radius = radius
		cap.height = maxf(radius * 2.05, float(seg_info["length"]) * 0.80)
		col.shape = cap
		pb.add_child(col)

		_phys_sim.add_child(pb)
		_phys_bones[b_name] = pb

	# Exempt ALL bones within the same corpse from colliding with each other
	var all_pbs: Array = _phys_bones.values()
	for i in range(all_pbs.size()):
		var pb_a: PhysicalBone3D = all_pbs[i] as PhysicalBone3D
		if not pb_a:
			continue
		for j in range(i + 1, all_pbs.size()):
			var pb_b: PhysicalBone3D = all_pbs[j] as PhysicalBone3D
			if pb_b:
				pb_a.add_collision_exception_with(pb_b)
				pb_b.add_collision_exception_with(pb_a)


func _get_bone_segment_xform(bone_name: String, child_name: String, default_len: float) -> Dictionary:
	var dir := Vector3(0.0, default_len, 0.0)
	var b_idx: int = _skeleton.find_bone(bone_name)
	var c_idx: int = _skeleton.find_bone(child_name) if not child_name.is_empty() else -1
	if b_idx >= 0 and c_idx >= 0:
		dir = _skeleton.get_bone_rest(c_idx).origin
	elif bone_name == "Head":
		dir = Vector3(0.0, 0.18, 0.0)
	elif bone_name == "Hips":
		dir = Vector3(0.0, 0.12, 0.0)

	var length: float = maxf(0.10, dir.length())
	var mid: Vector3 = dir * 0.5
	var y_axis: Vector3 = dir.normalized()
	var ref_x := Vector3.RIGHT if absf(y_axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var z_axis: Vector3 = ref_x.cross(y_axis).normalized()
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var seg_basis := Basis(x_axis, y_axis, z_axis).orthonormalized()
	return {"xform": Transform3D(seg_basis, mid), "length": length}


func _setup_trader_interaction() -> void:
	if archetype != "npc_trader":
		return
	var trader_area := SabronisInteractProxy.new()
	trader_area.name = "TraderInteractProxy"
	trader_area.collision_layer = 2
	trader_area.collision_mask = 0
	trader_area.target_npc = self
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 1.75, 0.75)
	col.shape = box
	col.position = Vector3(0.0, 0.9, 0.0)
	trader_area.add_child(col)
	add_child(trader_area)


func get_interact_prompt() -> String:
	if state == AIState.DISABLED:
		return "Periksa Mayat (%s)" % display_name
	if archetype == "npc_trader":
		return "Talk / Trade (%s)" % display_name
	return display_name


func interact(_player: Node) -> Dictionary:
	if state == AIState.DISABLED and _corpse_container:
		return _corpse_container.interact(_player)
	if archetype == "npc_trader":
		trader_interacted.emit(self)
		return {"ok": true, "open_ui": "trader", "message": "Viktor: \"Gear ready, Operator.\""}
	return {"ok": false}


func _process(delta: float) -> void:
	if _chatter_reply_timer > 0.0:
		_tick_chatter_reply(delta)
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0 and is_instance_valid(_muzzle_light):
			_muzzle_light.visible = false

	if _hit_react_timer > 0.0:
		_hit_react_timer -= delta

	if _recoil_kick > 0.0:
		_recoil_kick = move_toward(_recoil_kick, 0.0, delta * 9.0)

	if far_cull_distance > 0.0 and _cached_player_dist > far_cull_distance + 8.0 and not model_holder.visible:
		_far_process_poll_t -= delta
		if _far_process_poll_t > 0.0:
			return
		_far_process_poll_t = 0.20

	if not is_instance_valid(_target_player):
		_target_player = _find_player()

	var d_far: float = global_position.distance_to(_target_player.global_position) if is_instance_valid(_target_player) else 999.0
	_cached_player_dist = d_far

	if far_cull_distance > 0.0 and is_instance_valid(_target_player):
		if d_far > far_cull_distance:
			if model_holder.visible:
				model_holder.visible = false
			if status_label and status_label.visible:
				status_label.visible = false
			if is_instance_valid(_dropped_weapon_body) and _dropped_weapon_body.visible:
				_dropped_weapon_body.visible = false
			if _anim_player:
				if _anim_player.active:
					_anim_player.active = false
				if _anim_player.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
					_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			return
		else:
			if not model_holder.visible:
				model_holder.visible = true
			if is_instance_valid(_dropped_weapon_body) and not _dropped_weapon_body.visible:
				_dropped_weapon_body.visible = true
			if status_label:
				status_label.visible = show_status_label and d_far <= 24.0 and state != AIState.DISABLED
			if state != AIState.DISABLED and _anim_player:
				if d_far <= 26.0 and _rust_batch_lod_tier >= 3:
					if _anim_player.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE:
						_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
					if not _anim_player.active:
						_anim_player.active = true
				elif d_far <= 55.0 and _rust_batch_lod_tier >= 2:
					if _anim_player.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
						_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
					if not _anim_player.active:
						_anim_player.active = true
					_anim_lod_accum += delta
					if _anim_lod_accum >= 0.066:
						_anim_player.advance(_anim_lod_accum)
						_anim_lod_accum = 0.0
				else:
					if _anim_player.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
						_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
					if _anim_player.active:
						_anim_player.active = false
	elif status_label:
		status_label.visible = show_status_label and d_far <= 24.0 and state != AIState.DISABLED

	if state == AIState.DISABLED:
		return

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if horiz_speed > 0.2:
		_walk_bob_time += delta * (horiz_speed * 2.9)

	# Flinch before arm IK if torso flinches so arms move coherently with chest
	if _flinch_weight > 0.001 and _skeleton and _flinch_bone_idx >= 0:
		_flinch_weight = move_toward(_flinch_weight, 0.0, delta * 7.0)
		var base_rot: Quaternion = _skeleton.get_bone_pose_rotation(_flinch_bone_idx)
		_skeleton.set_bone_pose_rotation(_flinch_bone_idx, base_rot.slerp(base_rot * _flinch_rot, _flinch_weight))

	# Tactical 2-mode upper-body weapon hold & 2-bone IK overlay (skip beyond 38m on mobile)
	if _is_armed and _skeleton and is_instance_valid(_weapon_visual) and d_far <= 38.0:
		_apply_upper_body_weapon_pose(delta, horiz_speed)


func _apply_upper_body_weapon_pose(delta: float, horiz_speed: float) -> void:
	var target_ready: float = 0.0
	if state in [AIState.AWARE, AIState.INVESTIGATE, AIState.ENGAGED, AIState.RETREAT]:
		target_ready = 1.0
	elif _anim_player and _anim_player.current_animation in ["Aim_Shoot", "Run"]:
		target_ready = 1.0

	_tactical_ready = move_toward(_tactical_ready, target_ready, delta / 0.25)
	var blend: float = smoothstep(0.0, 1.0, _tactical_ready)
	var combat_stance_scale: float = 0.45 if _hit_react_timer > 0.0 else 1.0

	var spine_idx: int = _ik_b_spine
	var chest_idx: int = _ik_b_chest
	var neck_idx: int = _ik_b_neck
	var head_idx: int = _ik_b_head
	var sh_r_idx: int = _ik_b_sh_r
	var ua_r_idx: int = _ik_b_ua_r
	var la_r_idx: int = _ik_b_la_r
	var hd_r_idx: int = _ik_b_hd_r
	var sh_l_idx: int = _ik_b_sh_l
	var ua_l_idx: int = _ik_b_ua_l
	var la_l_idx: int = _ik_b_la_l
	var hd_l_idx: int = _ik_b_hd_l

	if chest_idx < 0 or ua_r_idx < 0 or la_r_idx < 0 or hd_r_idx < 0 or ua_l_idx < 0 or la_l_idx < 0 or hd_l_idx < 0:
		return

	# Subtle aim pitch toward active combat target (player or opposing faction bot)
	var aim_pitch_rad: float = 0.0
	var aim_t: Node3D = _combat_target if is_instance_valid(_combat_target) else _target_player
	if state == AIState.ENGAGED and aim_t and is_instance_valid(aim_t):
		var dy: float = (aim_t.global_position.y + 1.32) - (global_position.y + 1.35)
		var hd: float = maxf(1.5, Vector2(aim_t.global_position.x - global_position.x, aim_t.global_position.z - global_position.z).length())
		aim_pitch_rad = clampf(atan2(dy, hd), deg_to_rad(-20.0), deg_to_rad(20.0))

	# 1) Upper spine/chest/shoulders/head blend (legs/hips remain driven by AnimationPlayer)
	var torso_w: float = blend * 0.85 * combat_stance_scale
	if spine_idx >= 0:
		var anim_s: Quaternion = _skeleton.get_bone_pose_rotation(spine_idx)
		var ready_s := Quaternion.from_euler(Vector3(deg_to_rad(-3.0), deg_to_rad(6.0), 0.0))
		_skeleton.set_bone_pose_rotation(spine_idx, anim_s.slerp(ready_s, torso_w))
	var anim_c: Quaternion = _skeleton.get_bone_pose_rotation(chest_idx)
	var ready_c := Quaternion.from_euler(Vector3(deg_to_rad(-4.0), deg_to_rad(11.0), 0.0))
	_skeleton.set_bone_pose_rotation(chest_idx, anim_c.slerp(ready_c, torso_w))

	if neck_idx >= 0:
		var anim_n: Quaternion = _skeleton.get_bone_pose_rotation(neck_idx)
		var ready_n := Quaternion.from_euler(Vector3(deg_to_rad(3.0), deg_to_rad(-7.0), 0.0))
		_skeleton.set_bone_pose_rotation(neck_idx, anim_n.slerp(ready_n, torso_w))
	if head_idx >= 0:
		var anim_h: Quaternion = _skeleton.get_bone_pose_rotation(head_idx)
		var ready_h := Quaternion.from_euler(Vector3(deg_to_rad(3.0) + aim_pitch_rad * 0.5, deg_to_rad(-10.0), 0.0))
		_skeleton.set_bone_pose_rotation(head_idx, anim_h.slerp(ready_h, torso_w))

	if sh_r_idx >= 0:
		var ready_sr := Quaternion.from_euler(Vector3(0.0, deg_to_rad(-3.0), 0.0))
		_skeleton.set_bone_pose_rotation(sh_r_idx, Quaternion.IDENTITY.slerp(ready_sr, blend))
	if sh_l_idx >= 0:
		var carry_sl := Quaternion.from_euler(Vector3(0.0, deg_to_rad(6.0), 0.0))
		var ready_sl := Quaternion.from_euler(Vector3(0.0, deg_to_rad(14.0), deg_to_rad(2.0)))
		_skeleton.set_bone_pose_rotation(sh_l_idx, carry_sl.slerp(ready_sl, blend))

	# 2) Compute weapon root target in Skeleton3D space anchored to live Chest origin
	var chest_pos: Vector3 = _skeleton.get_bone_global_pose(chest_idx).origin
	var walk_amt: float = clampf(horiz_speed / maxf(0.1, float(_config.get("walk_speed", 2.2))), 0.0, 1.3)
	var bob_y: float = sin(_walk_bob_time * 2.0) * 0.011 * walk_amt * (1.0 - 0.55 * blend)
	var bob_x: float = cos(_walk_bob_time) * 0.009 * walk_amt * (1.0 - 0.55 * blend)
	var bob_pitch: float = sin(_walk_bob_time * 2.0) * deg_to_rad(1.4) * walk_amt * (1.0 - 0.6 * blend)

	# Mode A: Relaxed Patrol Carry (diagonal across front chest, stock tucked inside forearm)
	var pos_a: Vector3 = chest_pos + Vector3(-0.085 + bob_x, -0.110 + bob_y, -0.265)
	var fwd_a: Vector3 = Vector3(0.52, -0.19 + sin(bob_pitch), -0.83).normalized()
	var up_a: Vector3 = Vector3(0.12, 0.98, 0.08).normalized()

	# Mode B: Alert High-Ready / Combat Aim (buttstock in right shoulder pocket, barrel straight forward)
	var recoil_back: float = 0.024 * _recoil_kick
	var recoil_up_rad: float = deg_to_rad(4.2) * _recoil_kick
	var pos_b: Vector3 = chest_pos + Vector3(-0.125, -0.035 + bob_y * 0.5, -0.245 + recoil_back)
	var ready_pitch: float = aim_pitch_rad if state == AIState.ENGAGED else deg_to_rad(-2.5)
	var pitch_total: float = ready_pitch + recoil_up_rad
	var fwd_b: Vector3 = Vector3(0.015, sin(pitch_total), -cos(pitch_total)).normalized()
	var up_b: Vector3 = Vector3(-0.08, 0.996, 0.0).normalized()

	var w_pos: Vector3 = pos_a.lerp(pos_b, blend)
	var w_fwd: Vector3 = fwd_a.slerp(fwd_b, blend).normalized()
	var w_up_ref: Vector3 = up_a.slerp(up_b, blend).normalized()
	var w_z: Vector3 = -w_fwd
	var w_x: Vector3 = w_up_ref.cross(w_z).normalized()
	var w_y: Vector3 = w_z.cross(w_x).normalized()
	var w_basis := Basis(w_x, w_y, w_z).orthonormalized()

	# 3) Solve Right Arm (UpperArm_R -> LowerArm_R -> Hand_R) to rifle pistol grip
	var sh_r_pos: Vector3 = _skeleton.get_bone_global_pose(ua_r_idx).origin
	var wr_r_target: Vector3 = w_pos - w_basis * PALM_IN_HAND_R
	var pole_r: Vector3 = Vector3(-0.75, -0.55, 0.35).lerp(Vector3(-0.5, -0.75, 0.45), blend)
	_solve_two_bone_ik(sh_r_pos, wr_r_target, _len_ua_r, _len_la_r, pole_r)
	var el_r: Vector3 = _ik_elbow
	var d1_r: Vector3 = (el_r - sh_r_pos).normalized()
	var d2_r: Vector3 = (_ik_wrist - el_r).normalized()
	var hinge_r: Vector3 = d1_r.cross(d2_r)
	if hinge_r.length() < 0.05:
		hinge_r = Vector3.RIGHT
	hinge_r = hinge_r.normalized()
	var b_ua_r: Basis = _basis_from_down_and_hinge(d1_r, hinge_r) * _rest_basis_ua_r.transposed()
	var b_la_r: Basis = _basis_from_down_and_hinge(d2_r, hinge_r) * _rest_basis_la_r.transposed()
	_set_bone_global_basis(ua_r_idx, b_ua_r)
	_set_bone_global_basis(la_r_idx, b_la_r)
	_set_bone_global_basis(hd_r_idx, w_basis)

	# 4) Solve Left Arm (UpperArm_L -> LowerArm_L -> Hand_L) to weapon underbarrel / handguard
	var sh_l_pos: Vector3 = _skeleton.get_bone_global_pose(ua_l_idx).origin
	var hg_pos: Vector3 = w_pos + w_basis * _weapon_underbarrel_local
	var w_left: Vector3 = w_fwd.cross(w_y).normalized()
	var x_hl: Vector3 = -w_y
	var y_hl: Vector3 = (w_left * 0.85 - w_y * 0.45).normalized()
	var z_hl: Vector3 = x_hl.cross(y_hl).normalized()
	x_hl = y_hl.cross(z_hl).normalized()
	var b_hand_l := Basis(x_hl, y_hl, z_hl).orthonormalized()
	var wr_l_target: Vector3 = hg_pos - b_hand_l * PALM_IN_HAND_L - w_y * 0.014

	_solve_two_bone_ik(sh_l_pos, wr_l_target, _len_ua_l, _len_la_l, Vector3(0.35, -0.85, 0.35))
	var el_l: Vector3 = _ik_elbow
	var d1_l: Vector3 = (el_l - sh_l_pos).normalized()
	var d2_l: Vector3 = (_ik_wrist - el_l).normalized()
	var hinge_l: Vector3 = d1_l.cross(d2_l)
	if hinge_l.length() < 0.05:
		hinge_l = Vector3.RIGHT
	hinge_l = hinge_l.normalized()
	var b_ua_l: Basis = _basis_from_down_and_hinge(d1_l, hinge_l) * _rest_basis_ua_l.transposed()
	var b_la_l: Basis = _basis_from_down_and_hinge(d2_l, hinge_l) * _rest_basis_la_l.transposed()
	_set_bone_global_basis(ua_l_idx, b_ua_l)
	_set_bone_global_basis(la_l_idx, b_la_l)
	_set_bone_global_basis(hd_l_idx, b_hand_l)


func _basis_from_down_and_hinge(down_dir: Vector3, hinge_x: Vector3) -> Basis:
	var y_ax: Vector3 = -down_dir.normalized()
	var z_ax: Vector3 = hinge_x.cross(y_ax)
	if z_ax.length() < 0.001:
		z_ax = Vector3.FORWARD.cross(y_ax)
	z_ax = z_ax.normalized()
	var x_ax: Vector3 = y_ax.cross(z_ax).normalized()
	return Basis(x_ax, y_ax, z_ax).orthonormalized()


func _solve_two_bone_ik(shoulder_pos: Vector3, wrist_target: Vector3, l1: float, l2: float, pole_dir: Vector3) -> void:
	var to_t: Vector3 = wrist_target - shoulder_pos
	var dist: float = to_t.length()
	var max_d: float = (l1 + l2) * 0.985
	var min_d: float = absf(l1 - l2) + 0.03
	var d: float = clampf(dist, min_d, max_d)
	var dir_t: Vector3 = to_t.normalized() if dist > 0.001 else Vector3.DOWN
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var bend_proj: Vector3 = pole_dir - dir_t * pole_dir.dot(dir_t)
	if bend_proj.length() < 0.001:
		bend_proj = Vector3.BACK.cross(dir_t)
	var bend_dir: Vector3 = bend_proj.normalized()
	_ik_elbow = shoulder_pos + dir_t * (l1 * cos_a) + bend_dir * (l1 * sin_a)
	_ik_wrist = shoulder_pos + dir_t * d


func _set_bone_global_basis(bone_idx: int, desired_global_basis: Basis) -> void:
	var parent_idx: int = _skeleton.get_bone_parent(bone_idx)
	var parent_basis := Basis.IDENTITY
	if parent_idx >= 0:
		parent_basis = _skeleton.get_bone_global_pose(parent_idx).basis
	var rest_basis: Basis = _skeleton.get_bone_rest(bone_idx).basis
	var base_global: Basis = (parent_basis * rest_basis).orthonormalized()
	var local_rot: Quaternion = (base_global.inverse() * desired_global_basis).orthonormalized().get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(bone_idx, local_rot)


func _physics_process(delta: float) -> void:
	if state == AIState.DISABLED:
		if not _ragdoll_settled:
			_process_ragdoll_safety(delta)
		return

	if far_cull_distance > 0.0 and _cached_player_dist > far_cull_distance + 8.0:
		_far_phys_poll_t -= delta
		if _far_phys_poll_t > 0.0:
			return
		_far_phys_poll_t = 0.20

	if not is_instance_valid(_target_player):
		_target_player = _find_player()

	var dist_p: float = global_position.distance_to(_target_player.global_position) if is_instance_valid(_target_player) else 999.0
	_cached_player_dist = dist_p

	if lazy_ragdoll:
		if not _detailed_hitboxes_active and dist_p <= 28.0:
			_set_detailed_hitboxes_enabled(true)
		elif _detailed_hitboxes_active and dist_p >= 34.0:
			_set_detailed_hitboxes_enabled(false)

	# Simulation LOD (Tier 1 < 85m full, Tier 2 85-160m reduced tick, Tier 3 > 160m sleep)
	if far_cull_distance > 0.0 and dist_p > far_cull_distance:
		return
	if dist_p > 85.0:
		_sim_lod_timer -= delta
		if _sim_lod_timer > 0.0:
			return
		_sim_lod_timer = 0.35
		delta = 0.35
	elif dist_p > 34.0 and state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
		_ai_half_tick = not _ai_half_tick
		if _ai_half_tick:
			return
		delta *= 2.0

	if _aim_lock_timer > 0.0:
		_aim_lock_timer = maxf(0.0, _aim_lock_timer - delta)
	if _tactical_rush_timer > 0.0:
		_tactical_rush_timer = maxf(0.0, _tactical_rush_timer - delta)
	if _reaction_delay_timer > 0.0:
		_reaction_delay_timer = maxf(0.0, _reaction_delay_timer - delta)
	if _counter_snipe_timer > 0.0:
		_counter_snipe_timer = maxf(0.0, _counter_snipe_timer - delta)

	# PMC Stamina Management (alternates natural sprint & walk like a human player)
	if bot_tier == BotTier.PMC:
		if _pmc_sprinting:
			_pmc_stamina = maxf(0.0, _pmc_stamina - delta * 18.0)
			if _pmc_stamina <= 15.0:
				_pmc_sprinting = false
		else:
			_pmc_stamina = minf(100.0, _pmc_stamina + delta * 14.0)
			if _pmc_stamina >= 80.0 and state in [AIState.PATROL, AIState.INVESTIGATE]:
				_pmc_sprinting = true

	_sensor_timer -= delta
	var sensor_interval: float = 0.08 if dist_p <= 34.0 else 0.24
	if _sensor_timer <= 0.0:
		_sensor_timer = sensor_interval
		var best_t: Node3D = _acquire_best_target()
		if best_t != null:
			var switched_far: bool = (is_instance_valid(_combat_target) and _combat_target != best_t)
			_combat_target = best_t
			_last_seen_player = true
			if switched_far:
				_target_exposed_time = 0.0
		else:
			if is_instance_valid(_combat_target) and _is_target_alive(_combat_target):
				_last_seen_player = _check_vision_los(_combat_target)
			else:
				_combat_target = null
				_last_seen_player = false
	var has_los_target: bool = _last_seen_player and is_instance_valid(_combat_target) and _is_target_alive(_combat_target)
	var is_hostile: bool = bool(_config.get("hostile", false))

	# Non-Instant Visual Detection Meter (0.0 -> 1.0) + Anti-Repeek LKP check
	if has_los_target:
		var t_pos: Vector3 = _combat_target.global_position
		var is_repeek: bool = (_aim_lock_timer > 0.0 and t_pos.distance_to(_lkp) <= 3.5)
		if is_repeek or state == AIState.ENGAGED:
			_detection_meter = 1.0
			if is_repeek:
				_reaction_delay_timer = 0.0 # Anti-Repeek: instant fire when re-peeking same angle!
		else:
			# Silent flank check: if target appeared far from old LKP, reset detection cleanly
			if _aim_lock_timer > 0.0 and t_pos.distance_to(_lkp) > 5.5:
				_detection_meter = minf(_detection_meter, 0.20)
				_aim_lock_timer = 0.0
			_update_detection_meter(_combat_target, delta)
		_lkp = t_pos
		_memory_timer = 30.0 if bot_tier == BotTier.PMC else 20.0
		_search_sweeps_left = 3 if bot_tier == BotTier.PMC else 2
		_search_pause_timer = 0.0
		_target_exposed_time += delta
	else:
		if _memory_timer > 0.0:
			_memory_timer = maxf(0.0, _memory_timer - delta)
		var decay_rate: float = 0.14 if _memory_timer > 0.0 else 0.45
		_detection_meter = maxf(0.0, _detection_meter - delta * decay_rate)
		_target_exposed_time = maxf(0.0, _target_exposed_time - delta * 1.2)

	var can_see_target: bool = has_los_target and (_detection_meter >= 1.0 or state == AIState.ENGAGED)

	if not combat_active and is_hostile:
		# Passive testing mode: allow patrolling/looting/idling without shooting
		if state in [AIState.AWARE, AIState.INVESTIGATE, AIState.ENGAGED, AIState.RETREAT, AIState.HEALING]:
			state = AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE
			_update_status_label()

	match state:
		AIState.IDLE:
			velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
			_play_anim("Idle", false)
			if combat_active and is_hostile and can_see_target:
				_start_engaged_with_reaction()
			elif is_hostile and (not _patrol_points.is_empty() or (bot_tier == BotTier.PMC and not _loot_waypoints.is_empty())):
				_state_timer += delta
				if _state_timer > 1.5:
					_enter_state(AIState.PATROL)

		AIState.PATROL:
			if combat_active and is_hostile and can_see_target:
				_start_engaged_with_reaction()
			elif bot_tier == BotTier.PMC and not _loot_waypoints.is_empty():
				var lwp: Vector3 = _loot_waypoints[_loot_wp_idx % _loot_waypoints.size()]
				var p_spd: float = float(_config["run_speed"]) * 0.92 if _pmc_sprinting else float(_config["walk_speed"]) * 1.12
				_move_toward_point(lwp, p_spd, delta, "Run" if _pmc_sprinting else "Walk")
				if Vector2(lwp.x - global_position.x, lwp.z - global_position.z).length() < 1.35:
					_looting_duration = randf_range(4.0, 7.5)
					_loot_glance_timer = randf_range(1.2, 2.2)
					_enter_state(AIState.LOOTING)
			elif _patrol_points.is_empty():
				_enter_state(AIState.IDLE)
			else:
				var wp: Vector3 = _patrol_points[_patrol_idx]
				_move_toward_point(wp, float(_config["walk_speed"]), delta, "Walk")
				if Vector2(wp.x - global_position.x, wp.z - global_position.z).length() < 0.7:
					_patrol_idx = (_patrol_idx + 1) % _patrol_points.size()
					_enter_state(AIState.IDLE)

		AIState.LOOTING:
			velocity.x = lerpf(velocity.x, 0.0, delta * 9.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 9.0)
			_play_anim("Idle", false)
			_state_timer += delta
			# Human-like cautious glancing toward doors/entry while looting
			_loot_glance_timer -= delta
			if _loot_glance_timer <= 0.0:
				_loot_glance_timer = randf_range(1.4, 2.6)
				rotation.y += randf_range(-1.1, 1.1)
			if combat_active and is_hostile and can_see_target:
				_start_engaged_with_reaction()
			elif _state_timer >= _looting_duration:
				_inject_fake_pmc_loot()
				if not _loot_waypoints.is_empty():
					_loot_wp_idx = (_loot_wp_idx + 1) % _loot_waypoints.size()
				_enter_state(AIState.PATROL)

		AIState.AWARE:
			velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
			_face_point(_investigate_pos, delta * 1.4)
			_play_anim("Idle", false)
			_state_timer += delta
			if combat_active and is_hostile and can_see_target:
				_start_engaged_with_reaction()
			elif _state_timer > 0.65:
				if _tactical_rush_timer > 0.0 or _investigate_pos.distance_to(global_position) > 2.0:
					_enter_state(AIState.INVESTIGATE)
				else:
					_enter_state(AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE)

		AIState.INVESTIGATE:
			if combat_active and is_hostile and can_see_target:
				_start_engaged_with_reaction()
			elif bot_tier == BotTier.SCAV and global_position.distance_to(_spawn_origin) > _max_leash_radius and _memory_timer <= 0.0:
				_enter_state(AIState.PATROL if not _patrol_points.is_empty() else AIState.IDLE)
			elif _search_pause_timer > 0.0:
				# Scanning left/right at LKP or sweep point before moving to next sweep
				_search_pause_timer -= delta
				velocity.x = lerpf(velocity.x, 0.0, delta * 9.0)
				velocity.z = lerpf(velocity.z, 0.0, delta * 9.0)
				rotation.y += sin(float(Time.get_ticks_msec()) * 0.004) * delta * 2.2
				_play_anim("Aim_Shoot", false)
				if _search_pause_timer <= 0.0:
					if _memory_timer > 0.0 and _search_sweeps_left > 0:
						_search_sweeps_left -= 1
						_search_sweep_idx = (_search_sweep_idx + 1) % 4
						var next_sw: Vector3 = _pick_tactical_sweep_point()
						_investigate_pos = next_sw
						_state_timer = 0.0
					else:
						_enter_state(AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE)
			else:
				var rush_mode: bool = (bot_tier == BotTier.PMC and (_tactical_rush_timer > 0.0 or _pmc_sprinting or _memory_timer > 12.0))
				var inv_spd: float = float(_config["run_speed"]) * 0.92 if rush_mode else float(_config["walk_speed"]) * 1.15
				_move_toward_point(_investigate_pos, inv_spd, delta, "Run" if rush_mode else "Walk")
				_state_timer += delta
				var dist_inv: float = Vector2(_investigate_pos.x - global_position.x, _investigate_pos.z - global_position.z).length()
				if dist_inv < 1.6 or _state_timer > 8.5:
					if _memory_timer > 0.0 and _search_sweeps_left > 0:
						_search_pause_timer = randf_range(1.0, 1.6)
					else:
						_enter_state(AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE)

		AIState.ENGAGED:
			if not combat_active or not is_instance_valid(_combat_target) or not _is_target_alive(_combat_target):
				if is_instance_valid(_combat_target) and not _is_target_alive(_combat_target):
					speak_voice("kill")
				_combat_target = null
				_stalemate_timer = 0.0
				_enter_state(AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE)
			elif bot_tier == BotTier.PMC and _heals_remaining > 0 and hp < max_hp * 0.65:
				# Arena Breakout Survival Priority: PMC seeks cover & heals when HP < 65%
				_wants_heal = true
				_retreat_no_los_timer = 0.0
				_cover_target = _find_best_cover_point(_lkp if _lkp != Vector3.ZERO else _combat_target.global_position)
				_has_cover_target = true
				_enter_state(AIState.RETREAT)
			elif bot_tier == BotTier.SCAV and global_position.distance_to(_spawn_origin) > _max_leash_radius:
				_combat_target = null
				_enter_state(AIState.PATROL if not _patrol_points.is_empty() else AIState.IDLE)
			elif hp <= max_hp * 0.25 and not _has_retreated:
				_has_retreated = true
				_cover_target = _find_best_cover_point(_combat_target.global_position)
				_has_cover_target = true
				_enter_state(AIState.RETREAT)
			elif not has_los_target:
				# Blackboard Anti-Repeek: hold aim on LKP briefly before advancing
				if _aim_lock_timer <= 0.0:
					_aim_lock_timer = randf_range(4.5, 7.5)
				_investigate_pos = _lkp if _lkp != Vector3.ZERO else _combat_target.global_position
				_face_point(_investigate_pos, delta * 2.0)
				velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
				velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
				_play_anim("Aim_Shoot", false)
				_stalemate_timer += delta
				_engaged_los_lost_time += delta
				if _stalemate_timer >= 2.2 or _tactical_rush_timer > 0.0:
					_stalemate_timer = 0.0
					_enter_state(AIState.INVESTIGATE)
			else:
				_stalemate_timer += delta
				if _stalemate_timer >= 12.0 and bot_tier == BotTier.PMC:
					# Stalemate Breaker: push/flank or rotate after 12s with no kill
					_stalemate_timer = 0.0
					_tactical_rush_timer = 4.0
				_process_combat(delta)

		AIState.RETREAT:
			var threat_pos: Vector3 = _combat_target.global_position if is_instance_valid(_combat_target) else (_target_player.global_position if is_instance_valid(_target_player) else _investigate_pos)
			var retreat_target: Vector3 = _cover_target if _has_cover_target else Vector3.ZERO
			if not _has_cover_target:
				var away_dir: Vector3 = (global_position - threat_pos)
				away_dir.y = 0.0
				if away_dir.length() < 0.1:
					away_dir = Vector3.BACK
				retreat_target = global_position + away_dir.normalized() * 7.0
			_move_toward_point(retreat_target, float(_config["run_speed"]), delta, "Run")
			_state_timer += delta
			if not can_see_target:
				_retreat_no_los_timer += delta
			else:
				_retreat_no_los_timer = 0.0
			if _wants_heal and _heals_remaining > 0 and (_state_timer >= 1.8 or _retreat_no_los_timer >= 0.75):
				_heal_timer = 3.0
				_enter_state(AIState.HEALING)
				if SabronisAudio and SabronisAudio.has_method("play_medkit_use"):
					SabronisAudio.call("play_medkit_use")
			elif archetype == "npc_civilian":
				if _state_timer > 4.5:
					_enter_state(AIState.IDLE)
			elif _state_timer > 3.5 or (global_position.distance_to(threat_pos) > 16.0 and _state_timer > 1.5):
				if combat_active and is_hostile and can_see_target:
					_enter_state(AIState.ENGAGED)
				else:
					_enter_state(AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE)

		AIState.HEALING:
			velocity.x = lerpf(velocity.x, 0.0, delta * 10.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 10.0)
			_play_anim("Idle", false)
			_heal_timer -= delta
			if _heal_timer <= 0.0:
				_heals_remaining = maxi(0, _heals_remaining - 1)
				_wants_heal = false
				hp = minf(max_hp, hp + max_hp * 0.35)
				_update_status_label()
				if combat_active and is_hostile and can_see_target:
					_enter_state(AIState.ENGAGED)
				else:
					_enter_state(AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE)

	if state == AIState.IDLE and is_on_floor() and Vector2(velocity.x, velocity.z).length() < 0.02:
		velocity = Vector3.ZERO
	elif dist_p > 42.0 and state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
		# V19 Mobile Physics LOD: far non-combat bots step cleanly along navmesh without Jolt move_and_slide()
		global_position += Vector3(velocity.x, 0.0, velocity.z) * delta
		_last_wall_normal = Vector3.ZERO
	else:
		if is_on_floor():
			_try_step_up(delta)
		if not is_on_floor():
			velocity.y -= 18.0 * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		if is_on_wall():
			var wn: Vector3 = get_wall_normal()
			wn.y = 0.0
			_last_wall_normal = wn.normalized() if wn.length_squared() > 0.01 else Vector3.ZERO
		else:
			_last_wall_normal = Vector3.ZERO


func _try_step_up(delta: float) -> void:
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	if horiz_vel.length_squared() < 0.01:
		return
	var probe_dir: Vector3 = horiz_vel.normalized()
	var m: Vector3 = horiz_vel * delta
	if m.length() < 0.22:
		m = probe_dir * 0.22

	var params := _step_motion_params
	var res := _step_motion_res
	var body_rid: RID = get_rid()

	# Check if horizontal movement is blocked by a curb / step / wall
	params.from = global_transform
	params.motion = m
	if not PhysicsServer3D.body_test_motion(body_rid, params, res):
		return
	if res.get_collision_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return

	# Stage 1: Test upward by MAX_STEP_HEIGHT (fallback 0.30m if ceiling), then forward
	var try_h: float = MAX_STEP_HEIGHT
	params.from = global_transform
	params.motion = Vector3(0.0, try_h, 0.0)
	if PhysicsServer3D.body_test_motion(body_rid, params, res):
		try_h = 0.30
		params.motion = Vector3(0.0, try_h, 0.0)
		if PhysicsServer3D.body_test_motion(body_rid, params, res):
			return

	var xf_up: Transform3D = global_transform.translated(Vector3(0.0, try_h, 0.0))
	params.from = xf_up
	params.motion = m
	if PhysicsServer3D.body_test_motion(body_rid, params, res):
		return

	# Stage 2: Test downward from top-forward position to find step surface
	params.from = xf_up.translated(m)
	params.motion = Vector3(0.0, -(try_h + 0.05), 0.0)
	if not PhysicsServer3D.body_test_motion(body_rid, params, res):
		return

	# Stage 3: Validate walkable floor normal & step height
	var floor_norm: Vector3 = res.get_collision_normal()
	var step_h: float = try_h + res.get_travel().y
	if floor_norm.angle_to(Vector3.UP) <= floor_max_angle and step_h > 0.02 and step_h <= MAX_STEP_HEIGHT:
		global_position.y += step_h
		var nudge := probe_dir * 0.02
		params.from = global_transform
		params.motion = nudge
		if not PhysicsServer3D.body_test_motion(body_rid, params, res):
			global_position += nudge


func _process_combat(delta: float) -> void:
	var target: Node3D = _combat_target if is_instance_valid(_combat_target) else _target_player
	if not is_instance_valid(target):
		return
	_face_point(target.global_position, delta * (2.2 if bot_tier == BotTier.PMC else 1.6))
	var dist: float = global_position.distance_to(target.global_position)
	var ideal_dist: float = 15.0 if bot_tier == BotTier.PMC else (7.0 if archetype == "npc_hostile" else 13.0)

	_engaged_los_lost_time = 0.0
	if _stalemate_timer >= (7.0 if bot_tier == BotTier.PMC else 6.0):
		speak_voice("taunt")
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(0.9, 1.9) if bot_tier == BotTier.PMC else randf_range(1.2, 2.5)
		_strafe_dir = -_strafe_dir
		if bot_tier == BotTier.PMC:
			speak_voice("flank")

	var move_vec := Vector3.ZERO
	var to_target := (target.global_position - global_position)
	to_target.y = 0.0
	var dir_f: Vector3 = to_target.normalized() if to_target.length() > 0.1 else Vector3.FORWARD
	var dir_r: Vector3 = dir_f.cross(Vector3.UP).normalized()

	if dist > ideal_dist + 2.5:
		move_vec = dir_f + dir_r * _strafe_dir * (0.65 if bot_tier == BotTier.PMC else 0.4)
	elif dist < ideal_dist - 2.0:
		move_vec = -dir_f * 0.6 + dir_r * _strafe_dir * 0.7
	elif bot_tier == BotTier.PMC or archetype in ["npc_patrol", "npc_hostile"]:
		move_vec = dir_r * _strafe_dir * (0.78 if bot_tier == BotTier.PMC else 0.55)

	if move_vec.length() > 0.1:
		var steered_dir: Vector3 = _compute_whisker_steering(move_vec.normalized())
		var spd: float = float(_config["walk_speed"]) * (1.24 if bot_tier == BotTier.PMC else (1.16 if is_elite else 1.05))
		velocity.x = steered_dir.x * spd
		velocity.z = steered_dir.z * spd
		_play_anim("Walk", false)
		_tick_bot_footstep_audio(delta, false)
	else:
		velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
		_play_anim("Aim_Shoot", false)

	if _reaction_delay_timer > 0.0:
		return
	_shoot_cooldown -= delta
	if _shoot_cooldown <= 0.0:
		var w_id_burst: String = str(_config.get("weapon_id", "wpn_sbr74m_base"))
		var is_shotgun_w: bool = ("shotgun" in w_id_burst)
		var is_semi_w: bool = ("dmr" in w_id_burst or "m92" in w_id_burst)
		if _burst_shots_left <= 0:
			if is_shotgun_w:
				_burst_shots_left = randi_range(1, 2)
			elif is_semi_w:
				_burst_shots_left = randi_range(2, 3)
			elif bot_tier == BotTier.PMC:
				_burst_shots_left = randi_range(4, 6)
			elif is_elite:
				_burst_shots_left = randi_range(4, 5)
			else:
				# V22/V23: All rifle/SMG bots fire crisp tactical bursts
				_burst_shots_left = randi_range(3, 5)
		_fire_at_target(target)
		_mag_shots_fired += 1
		_burst_shots_left -= 1
		if _burst_shots_left == 2:
			speak_voice("combat", "pmc_combat_01" if bot_tier == BotTier.PMC else "scav_combat_02")
		var mag_limit: int = 6 if is_shotgun_w else (14 if is_semi_w else 24)
		if _mag_shots_fired >= mag_limit:
			_mag_shots_fired = 0
			_burst_shots_left = 0
			_shoot_cooldown = 2.0
			speak_voice("reload")
		elif _burst_shots_left <= 0:
			_shoot_cooldown = randf_range(0.45, 0.80) if bot_tier == BotTier.PMC else (randf_range(0.55, 0.95) if is_elite else randf_range(0.75, 1.20))
		else:
			if is_shotgun_w:
				_shoot_cooldown = 0.48
			elif is_semi_w:
				_shoot_cooldown = 0.16 if (bot_tier == BotTier.PMC or is_elite) else 0.21
			else:
				_shoot_cooldown = 0.085 if bot_tier == BotTier.PMC else (0.10 if is_elite else 0.12)


func _fire_at_player() -> void:
	var t: Node3D = _combat_target if is_instance_valid(_combat_target) else _target_player
	if is_instance_valid(t):
		_fire_at_target(t)


func _fire_at_target(target: Node3D) -> void:
	if not is_instance_valid(target):
		return
	_recoil_kick = 1.0
	if is_instance_valid(_muzzle_light):
		_muzzle_light.visible = (_cached_player_dist <= 35.0)
		_muzzle_timer = 0.05

	var muzzle_pos: Vector3 = _muzzle_light.global_position if is_instance_valid(_muzzle_light) else (global_position + Vector3(0.0, 1.42, 0.0))
	var w_id: String = str(_config.get("weapon_id", "wpn_sbr74m_base"))
	if SabronisAudio:
		SabronisAudio.play_weapon_shot_3d(w_id, muzzle_pos, false)

	# Alert nearby bots so PMC vs Scav firefights dynamically draw attention
	for n in get_tree().get_nodes_in_group("npc_agents"):
		if n != self and n is SabronisNPCAgent:
			(n as SabronisNPCAgent).notify_gunshot(muzzle_pos, 80.0, self)

	var eye := global_position + Vector3(0.0, 1.48, 0.0)
	var target_crouch: bool = bool(target.get("_is_crouching")) if "_is_crouching" in target else false
	var target_pos := target.global_position + Vector3(0.0, 0.78 if target_crouch else 1.25, 0.0)
	var base_dir := (target_pos - eye).normalized()
	var is_shotgun: bool = ("shotgun" in w_id.to_lower())
	var pellet_count: int = 6 if is_shotgun else 1
	# Aim Scaling (Time-to-Zero-In): Elite & PMC lock on fast and punish standing in the open
	var min_spread: float = 1.6 if bot_tier == BotTier.PMC else (2.0 if is_elite else float(_config.get("spread_deg", 3.2)))
	var init_spread: float = min_spread * (1.45 if bot_tier == BotTier.PMC else (1.65 if is_elite else 2.0))
	var zero_in_time: float = 0.85 if bot_tier == BotTier.PMC else (1.10 if is_elite else 1.80)
	var zero_in_t: float = clampf(_target_exposed_time / zero_in_time, 0.0, 1.0)
	var scaled_spread_deg: float = lerpf(init_spread, min_spread, zero_in_t)

	# Stormtrooper Rule (AI-vs-AI): slow kill time so distant bot firefights last 15-30s
	var is_ai_vs_ai: bool = (target is SabronisNPCAgent)
	var ai_dmg_mult: float = 1.0
	if is_ai_vs_ai:
		scaled_spread_deg *= 1.65
		ai_dmg_mult = 0.55

	var spread_rad := deg_to_rad(scaled_spread_deg * (1.45 if is_shotgun else 1.0))

	if SabronisVFX:
		SabronisVFX.spawn_muzzle_flash_3d(muzzle_pos, false)
		SabronisVFX.spawn_muzzle_smoke(muzzle_pos, base_dir, false)

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var base_dmg: float = (17.5 if bot_tier == BotTier.PMC else (15.5 if is_elite else (13.0 if archetype == "npc_hostile" else 11.0))) * ai_dmg_mult
	var per_pellet_dmg: float = (base_dmg / 2.6) if is_shotgun else base_dmg
	var exclude_rids: Array[RID] = [get_rid()]
	for hb in _hitbox_bodies:
		if is_instance_valid(hb):
			exclude_rids.append(hb.get_rid())
	if is_instance_valid(_fallback_hitbox):
		exclude_rids.append(_fallback_hitbox.get_rid())

	for p_i in range(pellet_count):
		var dir := (base_dir + Vector3(randf_range(-spread_rad, spread_rad), randf_range(-spread_rad, spread_rad), randf_range(-spread_rad, spread_rad))).normalized()
		var max_fire_range: float = 125.0 if (bot_tier == BotTier.PMC or is_elite) else 95.0
		var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * max_fire_range)
		q.collision_mask = 1 | 16 | 32
		q.exclude = exclude_rids
		var hit: Dictionary = space_state.intersect_ray(q)
		if not hit.is_empty():
			var col: Object = hit["collider"]
			var hpos: Vector3 = hit.get("position", target_pos)
			if col and col.has_method("take_damage"):
				var hit_zone: String = _roll_weighted_hit_zone()
				_stalemate_timer = 0.0
				col.call("take_damage", per_pellet_dmg, hit_zone)
			elif col is SabronisBoneHitbox:
				var bh := col as SabronisBoneHitbox
				if is_instance_valid(bh.owner_npc) and is_enemy_of(bh.owner_npc):
					bh.owner_npc.take_bullet_hit(per_pellet_dmg * 1.4, hpos, dir, bh.bone_name, 0.85, eye.distance_to(hpos), self)
			elif col is SabronisNPCAgent:
				var other_npc := col as SabronisNPCAgent
				if is_enemy_of(other_npc):
					other_npc.take_bullet_hit(per_pellet_dmg * 1.4, hpos, dir, "Torso", 0.85, eye.distance_to(hpos), self)
			elif col and p_i == 0:
				var hnorm: Vector3 = hit.get("normal", Vector3.UP)
				var surf: String = SabronisAudio.classify_surface(col) if SabronisAudio else "concrete"
				if SabronisVFX:
					SabronisVFX.spawn_bullet_impact(hpos, hnorm, surf, 0.95)
				if SabronisAudio:
					SabronisAudio.play_bullet_impact_3d(surf, hpos)


func notify_gunshot(origin: Vector3, noise_radius: float, shooter: Node3D = null) -> void:
	if state == AIState.DISABLED or shooter == self:
		return
	if shooter != null and shooter is SabronisNPCAgent and not is_enemy_of(shooter):
		return
	var hear_dist: float = minf(maxf(noise_radius, 65.0), 85.0)
	if global_position.distance_to(origin) > hear_dist:
		return
	if archetype == "npc_civilian":
		_investigate_pos = origin
		_enter_state(AIState.RETREAT)
	elif combat_active and bool(_config.get("hostile", false)) and state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
		_investigate_pos = origin
		if shooter != null and is_enemy_of(shooter) and global_position.distance_to(origin) <= 32.0:
			_combat_target = shooter
		_enter_state(AIState.AWARE)


func notify_footstep(origin: Vector3, noise_radius: float, mover: Node3D = null) -> void:
	if state == AIState.DISABLED or mover == self:
		return
	if mover != null and not is_enemy_of(mover):
		return
	var d: float = global_position.distance_to(origin)
	if d > noise_radius:
		return
	if archetype == "npc_civilian":
		if d < 8.0:
			_investigate_pos = origin
			_enter_state(AIState.RETREAT)
	elif combat_active and bool(_config.get("hostile", false)):
		if d < 4.0 and mover != null and _is_target_alive(mover):
			_combat_target = mover
			_investigate_pos = origin
			var to_m := origin - global_position
			to_m.y = 0.0
			if to_m.length() > 0.05:
				rotation.y = atan2(-to_m.x, -to_m.z)
			if state != AIState.ENGAGED and state != AIState.RETREAT:
				_enter_state(AIState.ENGAGED)
		elif state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
			_investigate_pos = origin
			_enter_state(AIState.AWARE)


func take_bullet_hit(damage: float, hit_pos: Vector3, hit_dir: Vector3, bone_name: String, caliber_scale: float, _distance: float = 0.0, attacker: Node3D = null) -> Dictionary:
	var resolved_bone: String = bone_name
	var dmg_final: float = damage
	if resolved_bone == "Torso":
		if hit_pos.y - global_position.y >= 1.44:
			resolved_bone = "Head"
			dmg_final *= 2.5
		else:
			resolved_bone = "Chest"

	_spawn_hit_impact_vfx(hit_pos, hit_dir, resolved_bone == "Head")

	if state == AIState.DISABLED:
		return {"bone": resolved_bone, "damage": 0.0, "is_headshot": resolved_bone == "Head"}

	if resolved_bone in ["Chest", "Spine"]:
		dmg_final *= float(_config.get("armor_chest", 1.0))
	elif resolved_bone == "Head":
		dmg_final *= float(_config.get("armor_head", 0.90))

	hp = maxf(0.0, hp - dmg_final)
	_update_status_label()

	# Instant Back-Hit / Flank Reaction + Threat Memory if still alive
	if hp > 0.0:
		_stalemate_timer = 0.0
		_detection_meter = 1.0
		_reaction_delay_timer = 0.0
		_counter_snipe_timer = 12.0
		_strafe_timer = 0.0 # Immediately evade/strafe sideways when taking fire
		_last_damage_received_time = float(Time.get_ticks_msec()) * 0.001
		if attacker != null and is_instance_valid(attacker):
			_last_damage_attacker = attacker
			_lkp = attacker.global_position
		if bot_tier == BotTier.SCAV and not is_elite and not _first_hit_staggered and combat_active and bool(_config.get("hostile", false)):
			_first_hit_staggered = true
			_shoot_cooldown = maxf(_shoot_cooldown, 0.16)
		var threat_dir: Vector3 = -hit_dir
		threat_dir.y = 0.0
		if threat_dir.length() > 0.05:
			# Snap-turn toward shooter immediately so bots never ignore hits from behind
			rotation.y = atan2(-threat_dir.x, -threat_dir.z)
		if archetype == "npc_civilian":
			_investigate_pos = hit_pos - hit_dir * 4.0
			_enter_state(AIState.RETREAT)
		elif combat_active and bool(_config.get("hostile", false)):
			if attacker != null and is_instance_valid(attacker) and is_enemy_of(attacker):
				_combat_target = attacker
				_investigate_pos = attacker.global_position
			elif is_instance_valid(_target_player) and _combat_target == null:
				_combat_target = _target_player
				_investigate_pos = _target_player.global_position
			else:
				_investigate_pos = hit_pos - hit_dir * 8.0
			_last_seen_player = true
			cancel_chatter()
			if bot_tier == BotTier.SCAV:
				speak_voice("combat", "scav_combat_04" if hp < max_hp * 0.65 else "scav_combat_01")
			_memory_timer = 30.0 if bot_tier == BotTier.PMC else 20.0
			_search_sweeps_left = 3 if bot_tier == BotTier.PMC else 2
			if state in [AIState.IDLE, AIState.PATROL, AIState.AWARE, AIState.INVESTIGATE, AIState.LOOTING, AIState.HEALING]:
				_enter_state(AIState.ENGAGED)

		_trigger_directional_flinch(resolved_bone, hit_dir, caliber_scale)
		if _hit_react_timer <= 0.0:
			_hit_react_timer = 0.30
			_play_anim("Hit_React", true)
	else:
		_trigger_death_ragdoll(resolved_bone, hit_pos, hit_dir, caliber_scale)
	return {"bone": resolved_bone, "damage": dmg_final, "is_headshot": resolved_bone == "Head"}


func _spawn_hit_impact_vfx(hit_pos: Vector3, hit_dir: Vector3, is_headshot: bool) -> void:
	if SabronisVFX:
		SabronisVFX.spawn_blood_mist(hit_pos, hit_dir, is_headshot)


func _trigger_directional_flinch(bone_name: String, hit_dir: Vector3, caliber_scale: float) -> void:
	if not _skeleton:
		return
	var b_idx: int = _skeleton.find_bone(bone_name)
	if b_idx < 0:
		b_idx = _skeleton.find_bone("Chest")
	if b_idx < 0:
		return

	var local_dir: Vector3 = _skeleton.global_transform.basis.inverse() * hit_dir.normalized()
	var axis: Vector3 = Vector3.UP.cross(local_dir)
	if axis.length() < 0.05:
		axis = Vector3.RIGHT
	_flinch_bone_idx = b_idx
	var angle_deg: float = clampf(22.0 * caliber_scale, 16.0, 34.0)
	_flinch_rot = Quaternion(axis.normalized(), deg_to_rad(angle_deg))
	_flinch_weight = 1.0


func _trigger_death_ragdoll(hit_bone: String, hit_pos: Vector3, hit_dir: Vector3, caliber_scale: float) -> void:
	state = AIState.DISABLED
	stop_voice_immediately()
	_flinch_weight = 0.0
	_recoil_kick = 0.0
	_ragdoll_elapsed = 0.0
	_ragdoll_settled = false
	_death_floor_y = global_position.y
	_pending_impulses.clear()
	_update_status_label()
	if GameState:
		GameState.record_npc_killed(archetype)
	died.emit(self, hit_bone)

	var pre_vel: Vector3 = velocity
	if pre_vel.length() > 1.5:
		pre_vel = pre_vel.normalized() * 1.5
	velocity = Vector3.ZERO
	if nav_agent:
		nav_agent.velocity = Vector3.ZERO
		nav_agent.set_physics_process(false)

	if _anim_player and is_instance_valid(_anim_player):
		_anim_player.stop()

	# Disable CharacterBody3D & all Hitboxes BEFORE starting ragdoll simulation
	collision_layer = 0
	collision_mask = 0
	if main_col:
		main_col.disabled = true

	if is_instance_valid(_fallback_hitbox):
		_fallback_hitbox.collision_layer = 0
		_fallback_hitbox.collision_mask = 0
	if is_instance_valid(_fallback_hitbox_col):
		_fallback_hitbox_col.disabled = true

	for hb in _hitbox_bodies:
		if is_instance_valid(hb):
			hb.collision_layer = 0
			hb.collision_mask = 0
			for ch in hb.get_children():
				if ch is CollisionShape3D:
					(ch as CollisionShape3D).disabled = true

	# Detach and drop rifle as independent RigidBody3D so it doesn't clip through ragdoll
	_drop_weapon_on_death(hit_dir)

	if lazy_ragdoll and not _phys_sim and _skeleton:
		_build_physical_ragdoll()

	if _phys_sim and is_instance_valid(_phys_sim):
		# Ensure no extra offsets on skeleton/model hierarchy and bind BoneAttachments cleanly
		_configure_bone_attachments()
		if _skeleton:
			# Relax unsimulated wrist/shoulder joints so dead hands don't stay twisted around an empty grip
			for relax_bn in ["Hand_R", "Hand_L"]:
				var r_idx: int = _bone_idx.get(relax_bn, -1)
				if r_idx >= 0:
					_skeleton.set_bone_pose_rotation(r_idx, _skeleton.get_bone_pose_rotation(r_idx).slerp(Quaternion.IDENTITY, 0.75))
			for sh_bn in ["Shoulder_R", "Shoulder_L"]:
				var s_idx: int = _bone_idx.get(sh_bn, -1)
				if s_idx >= 0:
					_skeleton.set_bone_pose_rotation(s_idx, Quaternion.IDENTITY)
			_skeleton.force_update_all_bone_transforms()
		_phys_sim.physical_bones_start_simulation()
		for pb in _phys_bones.values():
			if pb is PhysicalBone3D:
				var phys_b := pb as PhysicalBone3D
				if phys_b.global_position.y < _death_floor_y + 0.05:
					phys_b.global_position.y = _death_floor_y + 0.05
				phys_b.linear_velocity = pre_vel
				if is_instance_valid(_dropped_weapon_body):
					phys_b.add_collision_exception_with(_dropped_weapon_body)

		var imp_dir := Vector3(hit_dir.x, clampf(hit_dir.y, -0.15, 0.0), hit_dir.z)
		if imp_dir.length() < 0.05:
			imp_dir = Vector3.BACK
		imp_dir = imp_dir.normalized()

		var c_scale: float = clampf(caliber_scale, 0.5, 1.4)
		# Deflect kick if NPC is backed against a wall so ragdoll doesn't penetrate wall BoxShape3D
		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var wall_orig := global_position + Vector3(0.0, 1.0, 0.0)
		var wq := PhysicsRayQueryParameters3D.create(wall_orig, wall_orig + imp_dir * 0.85)
		wq.collision_mask = 1
		wq.exclude = [get_rid()]
		var whit: Dictionary = space_state.intersect_ray(wq)
		if not whit.is_empty():
			var wn: Vector3 = whit["normal"]
			if absf(wn.y) < 0.5:
				var slide: Vector3 = imp_dir - wn * imp_dir.dot(wn)
				if slide.length() > 0.05:
					imp_dir = slide.normalized()
				c_scale *= 0.45
				pre_vel = Vector3.ZERO
				for pb in _phys_bones.values():
					if pb is PhysicalBone3D:
						(pb as PhysicalBone3D).linear_velocity = Vector3.ZERO
		var chest_pb: PhysicalBone3D = _phys_bones.get("Chest", null)
		var spine_pb: PhysicalBone3D = _phys_bones.get("Spine", null)
		var hips_pb: PhysicalBone3D = _phys_bones.get("Hips", null)
		var head_pb: PhysicalBone3D = _phys_bones.get("Head", null)
		var target_pb: PhysicalBone3D = _phys_bones.get(hit_bone, chest_pb)

		# Queue controlled directional velocities per hit zone (no upward launch)
		if hit_bone == "Head":
			_queue_bone_kick(head_pb, imp_dir * (3.6 * c_scale))
			_queue_bone_kick(chest_pb, imp_dir * (2.2 * c_scale))
			_queue_bone_kick(spine_pb, imp_dir * (1.8 * c_scale))
			_queue_bone_kick(hips_pb, imp_dir * (1.4 * c_scale))
		elif hit_bone in ["UpperLeg_L", "LowerLeg_L", "UpperLeg_R", "LowerLeg_R"]:
			_queue_bone_kick(target_pb, imp_dir * (3.5 * c_scale))
			_queue_bone_kick(hips_pb, imp_dir * (1.6 * c_scale))
			_queue_bone_kick(spine_pb, Vector3(0.0, -0.4, 0.0))
			_queue_bone_kick(chest_pb, -imp_dir * (0.5 * c_scale) + Vector3(0.0, -0.6, 0.0))
		elif hit_bone in ["UpperArm_L", "LowerArm_L", "UpperArm_R", "LowerArm_R"]:
			_queue_bone_kick(target_pb, imp_dir * (3.2 * c_scale))
			_queue_bone_kick(chest_pb, imp_dir * (2.0 * c_scale), hit_pos)
			_queue_bone_kick(spine_pb, imp_dir * (1.6 * c_scale))
			_queue_bone_kick(hips_pb, imp_dir * (1.2 * c_scale))
		else:
			# Chest / Spine / Hips
			_queue_bone_kick(chest_pb, imp_dir * (2.8 * c_scale))
			_queue_bone_kick(spine_pb, imp_dir * (2.4 * c_scale))
			_queue_bone_kick(hips_pb, imp_dir * (2.0 * c_scale))
			_queue_bone_kick(head_pb, imp_dir * (1.2 * c_scale))

		_apply_pending_impulses(false)

	_spawn_lootable_corpse()


func _drop_weapon_on_death(hit_dir: Vector3) -> void:
	if not _weapon_visual or not is_instance_valid(_weapon_visual):
		return
	if is_instance_valid(_muzzle_light):
		_muzzle_light.visible = false

	var drop_xform: Transform3D = _weapon_visual.global_transform
	var old_parent: Node = _weapon_visual.get_parent()
	if old_parent:
		old_parent.remove_child(_weapon_visual)

	var aabb: AABB = _compute_visual_aabb(_weapon_visual)
	var drop_body := RigidBody3D.new()
	drop_body.name = "DroppedWeapon"
	drop_body.top_level = true
	drop_body.mass = 2.8
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.85
	phys_mat.bounce = 0.0
	drop_body.physics_material_override = phys_mat
	drop_body.linear_damp = 1.6
	drop_body.angular_damp = 2.8
	drop_body.can_sleep = true
	drop_body.collision_layer = 128
	drop_body.collision_mask = 1

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(0.06, aabb.size.x),
		maxf(0.12, aabb.size.y),
		maxf(0.38, aabb.size.z)
	)
	col.shape = box
	col.position = aabb.get_center()
	drop_body.add_child(col)

	_weapon_visual.transform = Transform3D.IDENTITY
	drop_body.add_child(_weapon_visual)
	add_child(drop_body)
	drop_body.global_transform = drop_xform
	_dropped_weapon_aabb_center = aabb.get_center()
	var side_kick: Vector3 = Vector3(-hit_dir.z, 0.0, hit_dir.x)
	if side_kick.length_squared() < 0.01:
		side_kick = Vector3.RIGHT
	side_kick = side_kick.normalized() * (1.0 if randf() > 0.5 else -1.0)
	drop_body.linear_velocity = Vector3(
		hit_dir.x * 1.25 + side_kick.x * 0.95,
		1.45,
		hit_dir.z * 1.25 + side_kick.z * 0.95
	)
	drop_body.angular_velocity = Vector3(
		randf_range(-2.6, 2.6),
		randf_range(-3.2, 3.2),
		randf_range(-2.6, 2.6)
	)
	_dropped_weapon_body = drop_body
	_weapon_visual = null
	_is_armed = false


func _compute_visual_aabb(root: Node3D) -> AABB:
	var out := AABB(Vector3(-0.03, -0.06, -0.30), Vector3(0.06, 0.14, 0.55))
	var has_b: bool = false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				var rel := _relative_xform(mi, root)
				var b: AABB = rel * mi.mesh.get_aabb()
				out = b if not has_b else out.merge(b)
				has_b = true
		for ch in cur.get_children():
			stack.append(ch)
	return out


func _relative_xform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur and cur != ancestor:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform


func _queue_bone_kick(pb: PhysicalBone3D, vel_delta: Vector3, torque_pos: Vector3 = Vector3.INF) -> void:
	if not pb or not is_instance_valid(pb):
		return
	_pending_impulses.append({"pb": pb, "vel": vel_delta, "pos": torque_pos})


func _apply_pending_impulses(only_if_zeroed: bool = false) -> void:
	for entry in _pending_impulses:
		var pb: PhysicalBone3D = entry["pb"]
		if not pb or not is_instance_valid(pb):
			continue
		if only_if_zeroed and pb.linear_velocity.length() > 0.45:
			continue
		var vel: Vector3 = (entry["vel"] as Vector3).limit_length(4.5)
		vel.y = minf(vel.y, 0.0)
		pb.linear_velocity = (pb.linear_velocity + vel).limit_length(6.0)
		var t_pos: Vector3 = entry["pos"]
		if t_pos != Vector3.INF:
			var offset: Vector3 = t_pos - pb.global_position
			var ang_spin: Vector3 = offset.cross(vel) * 2.5
			pb.angular_velocity = (pb.angular_velocity + ang_spin).limit_length(8.0)


func _process_ragdoll_safety(delta: float) -> void:
	# Re-apply queued velocity ONLY if Godot reset velocities during start_simulation()
	if _ragdoll_elapsed == 0.0 and not _pending_impulses.is_empty():
		_apply_pending_impulses(true)
		_pending_impulses.clear()

	_ragdoll_elapsed += delta
	var max_lin: float = 6.0 if _ragdoll_elapsed <= 0.5 else 4.5
	var max_ang: float = 8.0 if _ragdoll_elapsed <= 0.5 else 6.0
	var max_spd: float = 0.0
	var hips_pb: PhysicalBone3D = _phys_bones.get("Hips", null)
	var hips_pos: Vector3 = hips_pb.global_position if is_instance_valid(hips_pb) else global_position

	for pb in _phys_bones.values():
		if not (pb is PhysicalBone3D) or not is_instance_valid(pb):
			continue
		var phys := pb as PhysicalBone3D
		if phys.linear_velocity.length() > max_lin:
			phys.linear_velocity = phys.linear_velocity.normalized() * max_lin
		if phys.angular_velocity.length() > max_ang:
			phys.angular_velocity = phys.angular_velocity.normalized() * max_ang
		if phys.global_position.y < _death_floor_y - 2.5:
			var p: Vector3 = phys.global_position
			p.y = _death_floor_y - 2.5
			phys.global_position = p
			phys.linear_velocity.y = maxf(0.0, phys.linear_velocity.y)
		max_spd = maxf(max_spd, phys.linear_velocity.length())

	# Anatomical per-bone parent tether: prevents ANY bone/vest/limb from stretching past joint reach
	for pair in RAGDOLL_PARENT_TETHERS:
		var child_pb: PhysicalBone3D = _phys_bones.get(pair[0], null)
		var parent_pb: PhysicalBone3D = _phys_bones.get(pair[1], null)
		var max_d: float = float(pair[2])
		if is_instance_valid(child_pb) and is_instance_valid(parent_pb):
			var d_vec: Vector3 = child_pb.global_position - parent_pb.global_position
			if d_vec.length() > max_d:
				child_pb.global_position = parent_pb.global_position + d_vec.normalized() * max_d
				child_pb.linear_velocity *= 0.35

	if is_instance_valid(_dropped_weapon_body) and _dropped_weapon_body.global_position.y < _death_floor_y - 2.5:
		var wp: Vector3 = _dropped_weapon_body.global_position
		wp.y = _death_floor_y - 2.5
		_dropped_weapon_body.global_position = wp

	if is_instance_valid(_dropped_weapon_proxy):
		if is_instance_valid(_dropped_weapon_body):
			_sync_dropped_weapon_proxy()
		else:
			_dropped_weapon_proxy.queue_free()
			_dropped_weapon_proxy = null

	if is_instance_valid(_corpse_proxy):
		_corpse_proxy.global_position = Vector3(hips_pos.x, maxf(_death_floor_y + 0.12, hips_pos.y + 0.12), hips_pos.z)

	if _ragdoll_elapsed >= 3.8 or (_ragdoll_elapsed >= 0.85 and max_spd < 0.08 and hips_pos.y < _death_floor_y + 0.65):
		_settle_ragdoll()


func _settle_ragdoll() -> void:
	_ragdoll_settled = true
	if is_instance_valid(_dropped_weapon_body):
		_dropped_weapon_body.linear_velocity = Vector3.ZERO
		_dropped_weapon_body.angular_velocity = Vector3.ZERO
		_dropped_weapon_body.freeze = true
	for pb in _phys_bones.values():
		if pb is PhysicalBone3D and is_instance_valid(pb):
			var phys := pb as PhysicalBone3D
			phys.linear_velocity = Vector3.ZERO
			phys.angular_velocity = Vector3.ZERO
			phys.gravity_scale = 0.0
			phys.collision_layer = 0
			phys.collision_mask = 0
			phys.linear_damp = 25.0
			phys.angular_damp = 25.0
			phys.axis_lock_linear_x = true
			phys.axis_lock_linear_y = true
			phys.axis_lock_linear_z = true
			phys.axis_lock_angular_x = true
			phys.axis_lock_angular_y = true
			phys.axis_lock_angular_z = true
			phys.can_sleep = true
			PhysicsServer3D.body_set_mode(phys.get_rid(), PhysicsServer3D.BODY_MODE_STATIC)

	if is_instance_valid(_dropped_weapon_proxy) and is_instance_valid(_dropped_weapon_body):
		_sync_dropped_weapon_proxy()
	var hips_pb: PhysicalBone3D = _phys_bones.get("Hips", null)
	if hips_pb and is_instance_valid(_corpse_proxy):
		_corpse_proxy.global_position = Vector3(hips_pb.global_position.x, maxf(_death_floor_y + 0.12, hips_pb.global_position.y + 0.12), hips_pb.global_position.z)
	set_physics_process(false)



func _sync_dropped_weapon_proxy() -> void:
	if not is_instance_valid(_dropped_weapon_proxy) or not is_instance_valid(_dropped_weapon_body):
		return
	var world_center: Vector3 = _dropped_weapon_body.global_transform * _dropped_weapon_aabb_center
	_dropped_weapon_proxy.global_position = Vector3(
		world_center.x,
		maxf(_death_floor_y + 0.14, world_center.y + 0.08),
		world_center.z
	)
	_dropped_weapon_proxy.global_basis = _dropped_weapon_body.global_basis

func _spawn_lootable_corpse() -> void:
	var held_wid: String = str(_config.get("weapon_id", ""))
	var has_valid_weapon: bool = (not held_wid.is_empty() and ItemCatalog and ItemCatalog.get_item(held_wid) != null)
	var has_floor_weapon: bool = (has_valid_weapon and is_instance_valid(_dropped_weapon_body))

	# Dropped weapon on the floor is directly lootable via top-level synced Layer-2 proxy
	# (avoids Jolt StaticBody3D-under-RigidBody3D transform desync)
	if has_floor_weapon:
		var wpn_proxy := SabronisInteractProxy.new()
		wpn_proxy.name = "DroppedWeaponInteractProxy"
		wpn_proxy.add_to_group("sabronis_dropped_weapon_proxy")
		wpn_proxy.top_level = true
		wpn_proxy.collision_layer = 2
		wpn_proxy.collision_mask = 0
		wpn_proxy.pickup_item_id = held_wid
		wpn_proxy.pickup_quantity = 1
		wpn_proxy.pickup_attachments = _weapon_attachments.duplicate(true)
		wpn_proxy.pickup_owner_body = _dropped_weapon_body
		var wcol := CollisionShape3D.new()
		var wbox := BoxShape3D.new()
		wbox.size = Vector3(0.62, 0.46, 1.02)
		wcol.shape = wbox
		wpn_proxy.add_child(wcol)
		add_child(wpn_proxy)
		_dropped_weapon_proxy = wpn_proxy
		_sync_dropped_weapon_proxy()

	var loot_list: Array = []
	# Fallback: only put weapon in corpse container if no physical dropped weapon exists on the floor
	if has_valid_weapon and not has_floor_weapon:
		loot_list.append([held_wid, 1])
	for entry in _config.get("loot", []):
		loot_list.append(entry)
	for inj in _injected_pmc_loot:
		loot_list.append(inj)
	if loot_list.is_empty():
		return

	_corpse_container = SabronisLootContainer.new()
	_corpse_container.name = "CorpseData"
	_corpse_container.display_name = "Mayat %s" % display_name
	_corpse_container.is_open = true
	_corpse_container.show_label = false
	_corpse_container.skip_visual_model = true
	_corpse_container.initial_items = loot_list
	add_child(_corpse_container)

	_corpse_proxy = SabronisInteractProxy.new()
	_corpse_proxy.name = "CorpseInteractProxy"
	_corpse_proxy.collision_layer = 2
	_corpse_proxy.collision_mask = 0
	_corpse_proxy.target_npc = self
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.90, 0.42, 0.90)
	col.shape = box
	_corpse_proxy.add_child(col)
	add_child(_corpse_proxy)
	var hips_pb: PhysicalBone3D = _phys_bones.get("Hips", null)
	_corpse_proxy.global_position = (hips_pb.global_position if hips_pb else global_position) + Vector3(0.0, 0.25, 0.0)


func _enter_state(next_state: AIState) -> void:
	var prev_state: AIState = state
	state = next_state
	_state_timer = 0.0
	_update_status_label()
	if next_state not in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
		cancel_chatter()
	if next_state == AIState.ENGAGED and prev_state != AIState.ENGAGED:
		_had_engaged_contact = true
		_engaged_los_lost_time = 0.0
		var pref_spot: String = ""
		if bot_tier == BotTier.SCAV and is_instance_valid(_combat_target) and (_combat_target.is_in_group("player") or (_combat_target is SabronisNPCAgent and (_combat_target as SabronisNPCAgent).bot_tier == BotTier.PMC)):
			pref_spot = "scav_spot_06"
		elif bot_tier == BotTier.PMC and is_instance_valid(_combat_target) and global_position.distance_to(_combat_target.global_position) < 15.0:
			pref_spot = "pmc_spot_04"
		speak_voice("spot", pref_spot)
	elif next_state == AIState.AWARE and prev_state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
		speak_voice("alert")
	elif next_state == AIState.INVESTIGATE:
		if prev_state == AIState.ENGAGED and bot_tier == BotTier.SCAV and (_engaged_los_lost_time >= 4.5 or _memory_timer > 0.0):
			speak_voice("search")
		elif prev_state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
			speak_voice("alert")
	elif next_state == AIState.RETREAT:
		if bot_tier == BotTier.PMC and (_wants_heal or hp < max_hp * 0.40):
			speak_voice("heal")
		elif bot_tier == BotTier.SCAV:
			speak_voice("combat", "scav_combat_04")


func _open_nearby_door(max_dist: float = 1.85) -> void:
	var max_d2: float = max_dist * max_dist
	for d in get_tree().get_nodes_in_group("sabronis_doors"):
		if d is SabronisDoor and not (d as SabronisDoor).is_open:
			var door := d as SabronisDoor
			if global_position.distance_squared_to(door.global_position) <= max_d2:
				door.open_for_ai()


func set_loot_waypoints(points: Array[Vector3]) -> void:
	_loot_waypoints.clear()
	for pt in points:
		_loot_waypoints.append(pt)
	if _loot_waypoints.size() > 1:
		_loot_waypoints.shuffle()
	_loot_wp_idx = 0


func is_enemy_of(other: Node3D) -> bool:
	if other == null or other == self or not is_instance_valid(other):
		return false
	if other.is_in_group("player"):
		return bool(_config.get("hostile", false))
	if other is SabronisNPCAgent:
		var o_npc := other as SabronisNPCAgent
		if o_npc.state == AIState.DISABLED or o_npc.hp <= 0.0:
			return false
		if squad_id >= 0 and o_npc.squad_id == squad_id:
			return false
		if faction == "pmc":
			# Arena Breakout Faction Matrix: Bot PMC is hostile to Scavs AND rival non-squad PMCs!
			return o_npc.faction == "scav" or o_npc.faction == "pmc"
		if faction == "scav":
			return o_npc.faction == "pmc"
	return false


func _is_target_alive(t: Node3D) -> bool:
	if not is_instance_valid(t):
		return false
	if t is SabronisNPCAgent:
		var n := t as SabronisNPCAgent
		return n.state != AIState.DISABLED and n.hp > 0.0
	if "_is_dead" in t and bool(t.get("_is_dead")):
		return false
	return true


func _acquire_best_target() -> Node3D:
	# Arena Breakout Utility Threat Scoring: Distance (0..50) + LOS (30) + RecentDmg (40) + PlayerBias (+15)
	var best: Node3D = null
	var best_score: float = -1.0
	var now_s: float = float(Time.get_ticks_msec()) * 0.001
	var sight_r: float = float(_config.get("sight_range", 24.0))

	var candidates: Array[Node3D] = []
	if is_instance_valid(_target_player) and _is_target_alive(_target_player) and is_enemy_of(_target_player):
		candidates.append(_target_player)
	if is_instance_valid(_last_damage_attacker) and (now_s - _last_damage_received_time) < 4.5 and _last_damage_attacker != _target_player and _is_target_alive(_last_damage_attacker) and is_enemy_of(_last_damage_attacker):
		candidates.append(_last_damage_attacker)
	if _rust_batch_valid_until > now_s:
		if is_instance_valid(_rust_batch_hint_target) and _rust_batch_hint_target != self and not candidates.has(_rust_batch_hint_target) and is_enemy_of(_rust_batch_hint_target):
			candidates.append(_rust_batch_hint_target)
	else:
		var extras: Array = []
		var sight_sq: float = sight_r * sight_r
		for cand in get_tree().get_nodes_in_group("npc_agents"):
			if cand != self and cand is SabronisNPCAgent and not candidates.has(cand) and is_enemy_of(cand as Node3D):
				var d2: float = global_position.distance_squared_to((cand as Node3D).global_position)
				if d2 <= sight_sq:
					extras.append([d2, cand as Node3D])
		extras.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		var lim: int = mini(6, extras.size())
		for ei in range(lim):
			candidates.append(extras[ei][1] as Node3D)

	for c in candidates:
		var d: float = global_position.distance_to(c.global_position)
		if d > sight_r:
			continue
		if not _check_vision_los(c):
			continue
		var dist_norm: float = clampf(1.0 - (d / maxf(1.0, sight_r)), 0.0, 1.0)
		var score: float = dist_norm * 50.0 + 30.0
		if c == _last_damage_attacker and (now_s - _last_damage_received_time) < 4.5:
			score += 40.0
		if c.is_in_group("player"):
			score += 15.0 # Player Bias so AI never ignores human player standing right in front of them
		if score > best_score:
			best_score = score
			best = c
	return best


func _update_detection_meter(target: Node3D, delta: float) -> void:
	var to_t := target.global_position - global_position
	to_t.y = 0.0
	var dist: float = to_t.length()
	var sight_r: float = float(_config.get("sight_range", 24.0))
	var dist_factor: float = clampf(1.0 - (dist / maxf(1.0, sight_r)), 0.15, 1.0)

	var forward: Vector3 = -global_transform.basis.z
	var dot_f: float = forward.dot(to_t.normalized()) if dist > 0.05 else 1.0
	var cone_factor: float = 1.5 if dot_f >= cos(deg_to_rad(22.5)) else 0.6 # 45 deg inner vs peripheral cone

	var is_prone: bool = bool(target.get("_is_prone")) if "_is_prone" in target else false
	var is_crouch: bool = bool(target.get("_is_crouching")) if "_is_crouching" in target else false
	var posture_factor: float = 0.4 if is_prone else (0.7 if is_crouch else 1.0)

	var spd_factor: float = 1.0
	if target is CharacterBody3D:
		var h_spd: float = Vector2((target as CharacterBody3D).velocity.x, (target as CharacterBody3D).velocity.z).length()
		spd_factor = 1.35 if h_spd > 4.2 else (0.75 if h_spd < 0.35 else 1.0)

	var base_speed: float = 2.6 if bot_tier == BotTier.PMC else 1.65
	var gain: float = base_speed * dist_factor * cone_factor * posture_factor * spd_factor
	_detection_meter = minf(1.0, _detection_meter + gain * delta)


func _start_engaged_with_reaction() -> void:
	if state == AIState.ENGAGED:
		return
	if _aim_lock_timer <= 0.0:
		_reaction_delay_timer = randf_range(0.4, 0.8) if bot_tier == BotTier.PMC else randf_range(0.8, 1.4)
	_enter_state(AIState.ENGAGED)


func _roll_weighted_hit_zone() -> String:
	# Arena Breakout Anti-Aimbot Weighted Bone Selection
	var r: float = randf()
	if bot_tier == BotTier.PMC:
		# PMC: Chest 50%, Limbs 35%, Head 15%
		if r < 0.15:
			return "head"
		elif r < 0.65:
			return "torso"
	else:
		# Militan/Scav: Limbs 55%, Chest 40%, Head 5%
		if r < 0.05:
			return "head"
		elif r < 0.45:
			return "torso"
	var limbs := ["left_arm", "right_arm", "left_leg", "right_leg"]
	return limbs[randi() % limbs.size()]


func _inject_fake_pmc_loot() -> void:
	# Fake Loot Injection: simulate PMC looting without draining physical map containers
	if bot_tier != BotTier.PMC or _injected_pmc_loot.size() >= 4:
		return
	var pick: Array = PMC_FAKE_LOOT_POOL[randi() % PMC_FAKE_LOOT_POOL.size()]
	_injected_pmc_loot.append(pick.duplicate())


func _find_best_cover_point(threat_pos: Vector3) -> Vector3:
	# Dynamic Cover Query (EQS radial grid: IsBlockedFromLKP + distance + flank bonus)
	var w := get_world_3d()
	var fallback_dir := global_position - threat_pos
	fallback_dir.y = 0.0
	if fallback_dir.length_squared() < 0.05:
		fallback_dir = Vector3.BACK
	var best_pt: Vector3 = global_position + fallback_dir.normalized() * 8.0
	if not w or not w.direct_space_state:
		return best_pt
	var space_state: PhysicsDirectSpaceState3D = w.direct_space_state
	var best_score: float = -999.0
	var threat_eye: Vector3 = threat_pos + Vector3(0.0, 1.35, 0.0)
	var to_threat_xz := (threat_pos - global_position)
	to_threat_xz.y = 0.0
	var threat_dir: Vector3 = to_threat_xz.normalized() if to_threat_xz.length() > 0.1 else Vector3.FORWARD

	for i in range(8):
		var ang: float = float(i) * (TAU / 8.0)
		var radial := Vector3(cos(ang), 0.0, sin(ang))
		var dist_c: float = 10.0 if (i % 2 == 0) else 15.0
		var cand: Vector3 = global_position + radial * dist_c
		var cand_crouch: Vector3 = cand + Vector3(0.0, 0.90, 0.0)
		_whisker_query.from = cand_crouch
		_whisker_query.to = threat_eye
		_whisker_query.collision_mask = 1
		_whisker_query.exclude = [get_rid()]
		var hit: Dictionary = space_state.intersect_ray(_whisker_query)
		var blocked_from_lkp: float = 1.0 if not hit.is_empty() else 0.0
		var dist_score: float = clampf(1.0 - (dist_c / 25.0), 0.0, 1.0)
		var flank_dot: float = absf(radial.cross(threat_dir).y)
		var score: float = blocked_from_lkp * 60.0 + dist_score * 20.0 + flank_dot * 15.0
		if score > best_score:
			best_score = score
			best_pt = cand
	return best_pt


func notify_noise_event(origin: Vector3, radius: float, priority: String, action_type: String = "", sender: Node3D = null) -> void:
	if state == AIState.DISABLED or sender == self:
		return
	if sender != null and not is_enemy_of(sender):
		return
	var d: float = global_position.distance_to(origin)
	if d > radius:
		return
	if archetype == "npc_civilian":
		if priority in ["medium", "high"]:
			_investigate_pos = origin
			_enter_state(AIState.RETREAT)
		return
	if not combat_active or not bool(_config.get("hostile", false)):
		return
	match priority:
		"tactical":
			# Reload / Medkit within < 25m -> Bot PMC aggressively pushes vulnerable target!
			if bot_tier == BotTier.PMC and d <= 25.0:
				_tactical_rush_timer = 4.5
				_investigate_pos = origin
				_lkp = origin
				if sender != null:
					_combat_target = sender
				if state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING, AIState.AWARE]:
					_enter_state(AIState.INVESTIGATE)
		"high":
			notify_gunshot(origin, radius, sender)
		"medium":
			if state in [AIState.IDLE, AIState.PATROL, AIState.LOOTING]:
				_investigate_pos = origin
				_enter_state(AIState.INVESTIGATE)
		_:
			# Low priority: brief LookAt without abandoning post
			if state in [AIState.IDLE, AIState.PATROL]:
				_investigate_pos = origin
				_enter_state(AIState.AWARE)


func _compute_whisker_steering(desired_dir: Vector3) -> Vector3:
	var w := get_world_3d()
	if not w or not w.direct_space_state:
		return desired_dir
	var space_state: PhysicsDirectSpaceState3D = w.direct_space_state
	var origin := global_position + Vector3(0.0, 0.95, 0.0)
	var angles := [-50.0, -25.0, 0.0, 25.0, 50.0]
	var ray_len := 1.30
	var blocked_center := false
	var steer_sum := Vector3.ZERO
	var open_count := 0

	_whisker_query.collision_mask = 1
	_whisker_query.exclude = [get_rid()]

	for i in range(5):
		var r_dir := desired_dir.rotated(Vector3.UP, deg_to_rad(angles[i])).normalized()
		_whisker_query.from = origin
		_whisker_query.to = origin + r_dir * ray_len
		var hit: Dictionary = space_state.intersect_ray(_whisker_query)
		if hit.is_empty():
			_last_whisker_dists[i] = ray_len
			var weight: float = 1.6 if i == 2 else (1.15 if (i == 1 or i == 3) else 0.75)
			steer_sum += r_dir * weight
			open_count += 1
		else:
			_last_whisker_dists[i] = origin.distance_to(hit.get("position", origin))
			if i == 2:
				blocked_center = true
			var hnorm: Vector3 = hit.get("normal", -r_dir)
			hnorm.y = 0.0
			if hnorm.length_squared() > 0.01:
				# Smooth wall-slide repulsion away from shelf/pillar/doorframe
				steer_sum += hnorm.normalized() * (1.2 if i == 2 else 0.65)

	if not blocked_center and open_count >= 4:
		return desired_dir
	steer_sum.y = 0.0
	if steer_sum.length_squared() < 0.01:
		return desired_dir.cross(Vector3.UP).normalized() * _stuck_sidestep_dir
	return steer_sum.normalized()


func _pick_clear_whisker_side(forward_dir: Vector3) -> float:
	var w := get_world_3d()
	if not w or not w.direct_space_state:
		return -_stuck_sidestep_dir
	var space_state: PhysicsDirectSpaceState3D = w.direct_space_state
	var origin := global_position + Vector3(0.0, 0.95, 0.0)
	_whisker_query.collision_mask = 1
	_whisker_query.exclude = [get_rid()]
	var left_dir := forward_dir.rotated(Vector3.UP, deg_to_rad(50.0)).normalized()
	var right_dir := forward_dir.rotated(Vector3.UP, deg_to_rad(-50.0)).normalized()
	_whisker_query.from = origin
	_whisker_query.to = origin + left_dir * 1.4
	var hit_l: Dictionary = space_state.intersect_ray(_whisker_query)
	_whisker_query.to = origin + right_dir * 1.4
	var hit_r: Dictionary = space_state.intersect_ray(_whisker_query)
	var dist_l: float = origin.distance_to(hit_l["position"]) if not hit_l.is_empty() else 1.4
	var dist_r: float = origin.distance_to(hit_r["position"]) if not hit_r.is_empty() else 1.4
	return -1.0 if dist_l > dist_r else 1.0


func _tick_bot_footstep_audio(delta: float, is_running: bool) -> void:
	_bot_step_timer -= delta
	if _bot_step_timer > 0.0:
		return
	_bot_step_timer = 0.34 if is_running else 0.50
	if _cached_player_dist <= 30.0 and SabronisAudio and SabronisAudio.has_method("play_bot_footstep_3d"):
		SabronisAudio.call("play_bot_footstep_3d", global_position, is_running)


func _snap_to_navmesh(pt: Vector3) -> Vector3:
	if nav_agent:
		var nmap: RID = nav_agent.get_navigation_map()
		if nmap.is_valid():
			if NavigationServer3D.map_get_iteration_id(nmap) <= 0:
				return pt
			if nmap == _nav_snap_last_map and pt.distance_squared_to(_nav_snap_last_in) < 0.04:
				return _nav_snap_last_out
			var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nmap, pt)
			_nav_snap_last_map = nmap
			_nav_snap_last_in = pt
			if snapped != Vector3.ZERO and snapped.distance_squared_to(pt) < 400.0:
				_nav_snap_last_out = snapped
				return snapped
			_nav_snap_last_out = pt
	return pt


func _pick_tactical_sweep_point() -> Vector3:
	var raw_pt: Vector3 = _rust_search_point
	if raw_pt == Vector3.ZERO or raw_pt.distance_squared_to(_lkp) > 400.0:
		var ang: float = float(_search_sweep_idx) * (PI * 0.5) + 0.75
		var rad: float = 7.0 if bot_tier == BotTier.PMC else 5.5
		var base_lkp: Vector3 = _lkp if _lkp != Vector3.ZERO else _investigate_pos
		raw_pt = base_lkp + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
	return _snap_to_navmesh(raw_pt)


func _move_toward_point(target: Vector3, speed: float, delta: float, anim_name: String) -> void:
	var nav_target: Vector3 = _snap_to_navmesh(target)
	_current_move_target = nav_target
	_door_check_timer -= delta
	if _door_check_timer <= 0.0:
		_door_check_timer = 0.22
		_open_nearby_door(2.4)

	# Fast Anti-Stuck Watchdog (0.85s interval + Rust Corner-Escape)
	_stuck_check_timer += delta
	if _stuck_check_timer >= 0.85:
		var moved_h: float = Vector2(global_position.x - _stuck_last_pos.x, global_position.z - _stuck_last_pos.z).length()
		_stuck_last_pos = global_position
		_stuck_check_timer = 0.0
		if moved_h < 0.25:
			_stuck_strike_count += 1
			_open_nearby_door(2.8)
			var fwd_guess := (nav_target - global_position)
			fwd_guess.y = 0.0
			_stuck_sidestep_dir = _pick_clear_whisker_side(fwd_guess.normalized() if fwd_guess.length() > 0.05 else -global_transform.basis.z)
			_stuck_sidestep_timer = 0.65
			if _stuck_strike_count >= 2:
				_stuck_strike_count = 0
				_last_nav_target = Vector3(1e6, 0.0, 1e6)
				if state == AIState.PATROL:
					if bot_tier == BotTier.PMC and _loot_waypoints.size() > 1:
						_loot_wp_idx = (_loot_wp_idx + 1) % _loot_waypoints.size()
						nav_target = _snap_to_navmesh(_loot_waypoints[_loot_wp_idx])
					elif _patrol_points.size() > 1:
						_patrol_idx = (_patrol_idx + 1) % _patrol_points.size()
						nav_target = _snap_to_navmesh(_patrol_points[_patrol_idx])
				elif state == AIState.INVESTIGATE:
					if _memory_timer > 0.0 and _search_sweeps_left > 0:
						_search_sweeps_left -= 1
						_search_sweep_idx = (_search_sweep_idx + 1) % 4
						_investigate_pos = _pick_tactical_sweep_point()
						nav_target = _investigate_pos
						_state_timer = 0.0
					else:
						_enter_state(AIState.PATROL if (not _patrol_points.is_empty() or not _loot_waypoints.is_empty()) else AIState.IDLE)
		else:
			_stuck_strike_count = 0

	if nav_agent and _last_nav_target.distance_squared_to(nav_target) > 0.36:
		_last_nav_target = nav_target
		nav_agent.target_position = nav_target
	var next_pt: Vector3 = nav_target
	if nav_agent and not nav_agent.is_navigation_finished():
		next_pt = nav_agent.get_next_path_position()
	var diff := next_pt - global_position
	diff.y = 0.0
	if diff.length() < 0.05:
		diff = nav_target - global_position
		diff.y = 0.0
	if diff.length() > 0.05:
		var dir := diff.normalized()
		if _stuck_sidestep_timer > 0.0:
			_stuck_sidestep_timer -= delta
			if _rust_hunt_steer.length_squared() > 0.1:
				dir = _rust_hunt_steer.normalized()
			else:
				# Pure lateral + slight back-off escape (zero forward push into wall!)
				var side := dir.cross(Vector3.UP).normalized() * _stuck_sidestep_dir
				dir = (side * 0.92 - dir * 0.25).normalized()
		else:
			var now_w: float = float(Time.get_ticks_msec()) * 0.001
			if now_w >= _whisker_cache_until or dir.dot(_whisker_cache_dir) < 0.85 or global_position.distance_squared_to(_whisker_cache_pos) > 0.16:
				_whisker_cache_result = _compute_whisker_steering(dir)
				_whisker_cache_dir = dir
				_whisker_cache_pos = global_position
				_whisker_cache_until = now_w + WHISKER_INTERVAL
			dir = _whisker_cache_result
			if _rust_hunt_steer.length_squared() > 0.1 and (_last_wall_normal.length_squared() > 0.01 or _stuck_strike_count > 0):
				dir = (dir * 0.35 + _rust_hunt_steer * 0.65).normalized()
		# Hard Real-Time Wall-Normal Projection: never push back into a touched wall
		if _last_wall_normal.length_squared() > 0.01:
			var into_w: float = dir.dot(_last_wall_normal)
			if into_w < 0.12:
				var slide: Vector3 = dir - _last_wall_normal * into_w
				if slide.length_squared() < 0.04:
					slide = _last_wall_normal.cross(Vector3.UP).normalized() * _stuck_sidestep_dir
				dir = (slide.normalized() * 0.85 + _last_wall_normal * 0.42).normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		_face_point(global_position + dir, delta)
		_play_anim(anim_name, false)
		_tick_bot_footstep_audio(delta, anim_name == "Run")


func _face_point(pt: Vector3, delta: float) -> void:
	var diff := pt - global_position
	diff.y = 0.0
	if diff.length() < 0.05:
		return
	var target_yaw: float = atan2(-diff.x, -diff.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))


func _check_vision_los(target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false
	var eye := global_position + Vector3(0.0, 1.55, 0.0)
	var target_crouch: bool = bool(target.get("_is_crouching")) if "_is_crouching" in target else false
	var target_eye := target.global_position + Vector3(0.0, 0.90 if target_crouch else 1.40, 0.0)
	var to_target := target_eye - eye
	var dist: float = to_target.length()
	var eff_sight: float = float(_config.get("sight_range", 24.0))
	if _counter_snipe_timer > 0.0:
		eff_sight = maxf(eff_sight, 115.0 if (bot_tier == BotTier.PMC or is_elite) else 90.0)
	if dist > eff_sight:
		return false

	# Close Proximity Sixth-Sense (< 4.0m non-crouching enemy behind bot still triggers detection)
	var proximity_override: bool = (dist < 4.0 and not target_crouch)
	if not proximity_override:
		var forward: Vector3 = -global_transform.basis.z
		var cos_half: float = cos(deg_to_rad(float(_config.get("fov_deg", 100.0)) * 0.5))
		if forward.dot(to_target.normalized()) < cos_half:
			return false

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_los_query.from = eye
	_los_query.to = target_eye
	_los_query.collision_mask = 1
	_los_query.exclude = [get_rid()]
	var hit: Dictionary = space_state.intersect_ray(_los_query)
	if hit.is_empty():
		return true
	return hit["collider"] == target


func _find_player() -> Node3D:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Node3D:
		return players[0] as Node3D
	return null


func _play_anim(anim_name: String, force_restart: bool) -> void:
	if not _anim_player or not is_instance_valid(_anim_player):
		return
	if _hit_react_timer > 0.0 and anim_name != "Hit_React":
		return
	if not _anim_player.has_animation(anim_name):
		return
	if not force_restart and _anim_player.current_animation == anim_name and _anim_player.is_playing():
		return
	var anim: Animation = _anim_player.get_animation(anim_name)
	if anim:
		anim.loop_mode = Animation.LOOP_NONE if anim_name == "Hit_React" else Animation.LOOP_LINEAR
	_anim_player.play(anim_name, 0.14)


func _update_status_label() -> void:
	if not status_label:
		return
	status_label.visible = show_status_label
	if state == AIState.DISABLED:
		status_label.text = "%s [DOWN]" % display_name
		status_label.modulate = Color(0.85, 0.35, 0.32)
	else:
		var state_name: String = AIState.keys()[state]
		status_label.text = "%s (%d HP) [%s]" % [display_name, int(round(hp)), state_name]
		status_label.modulate = Color(0.75, 0.90, 0.72) if not bool(_config.get("hostile", false)) else Color(0.95, 0.80, 0.55)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	var found: Node = root.find_child("AnimationPlayer", true, false)
	return found as AnimationPlayer if found else null


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	for child in root.get_children():
		var res := _find_skeleton(child)
		if res:
			return res
	return null


var _rust_batch_target_idx: int = -1
var _rust_batch_steer: Vector3 = Vector3.ZERO
var _rust_batch_rec_state: int = 0
var _rust_batch_lod_tier: int = 3
var _rust_batch_hint_target: Node3D = null
var _rust_batch_valid_until: float = 0.0
var _last_whisker_dists: PackedFloat32Array = PackedFloat32Array([1.3, 1.3, 1.3, 1.3, 1.3])


var _memory_timer: float = 0.0
var _search_sweeps_left: int = 0
var _search_sweep_idx: int = 0
var _search_pause_timer: float = 0.0
var _last_wall_normal: Vector3 = Vector3.ZERO
var _current_move_target: Vector3 = Vector3.ZERO
var _rust_hunt_steer: Vector3 = Vector3.ZERO
var _rust_search_point: Vector3 = Vector3.ZERO
var _rust_keep_hunting: bool = false


func get_cached_whisker_dists() -> PackedFloat32Array:
	return _last_whisker_dists


func apply_rust_hunt_nav_hint(steer_dir: Vector3, search_pt: Vector3, keep_hunting: bool) -> void:
	_rust_hunt_steer = steer_dir
	_rust_search_point = search_pt
	_rust_keep_hunting = keep_hunting


func apply_rust_batch_hint(target_idx: int, steer_dir: Vector3, rec_state: int, lod_tier: int = 3, hinted_target: Node3D = null) -> void:
	_rust_batch_target_idx = target_idx
	_rust_batch_steer = steer_dir
	_rust_batch_rec_state = rec_state
	_rust_batch_lod_tier = lod_tier
	_rust_batch_hint_target = hinted_target
	_rust_batch_valid_until = float(Time.get_ticks_msec()) * 0.001 + 0.45


# ==============================================================================
# PHASE 16.5 — 42 SPATIAL BOT VOICE LINES + 2-WAY SCAV CHATTER + INSTANT INTERRUPT
# ==============================================================================
var _voice_player: AudioStreamPlayer3D = null
var _voice_cat_last_ms: Dictionary = {}
var _mag_shots_fired: int = 0
var _had_engaged_contact: bool = false
var _engaged_los_lost_time: float = 0.0
var _chatter_active: bool = false
var _chatter_reply_timer: float = 0.0
var _chatter_pending_reply: Dictionary = {}
var _chatter_partner: Node3D = null


func _setup_voice_player() -> void:
	if _voice_player != null:
		return
	_voice_player = AudioStreamPlayer3D.new()
	_voice_player.name = "VoicePlayer3D"
	_voice_player.position = Vector3(0.0, 1.55, 0.0)
	_voice_player.max_distance = 42.0
	_voice_player.unit_size = 7.5
	_voice_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_voice_player)


func get_voice_faction_key() -> String:
	return "pmc" if bot_tier == BotTier.PMC else "scav"


func stop_voice_immediately() -> void:
	cancel_chatter()
	if is_instance_valid(_voice_player) and _voice_player.playing:
		_voice_player.stop()


func cancel_chatter() -> void:
	var was_chat: bool = _chatter_active
	_chatter_active = false
	_chatter_reply_timer = 0.0
	_chatter_pending_reply.clear()
	var partner := _chatter_partner
	_chatter_partner = null
	if was_chat and is_instance_valid(_voice_player) and _voice_player.playing:
		_voice_player.stop()
	if is_instance_valid(partner) and partner != self and partner.has_method("cancel_chatter_from_partner"):
		partner.call("cancel_chatter_from_partner")


func cancel_chatter_from_partner() -> void:
	_chatter_active = false
	_chatter_reply_timer = 0.0
	_chatter_pending_reply.clear()
	_chatter_partner = null


func speak_voice(category: String, preferred_id: String = "", bypass_limiter: bool = false) -> bool:
	if state == AIState.DISABLED or hp <= 0.0:
		return false
	if not SabronisAudio or not SabronisAudio.has_method("pick_voice_clip"):
		return false
	if _voice_player == null:
		_setup_voice_player()
	var now_ms: int = Time.get_ticks_msec()
	var cd_sec: float = float(SabronisAudio.voice_cooldowns_sec.get(category, 6.0))
	var last_ms: int = int(_voice_cat_last_ms.get(category, -999999))
	if not bypass_limiter and (now_ms - last_ms) < int(cd_sec * 1000.0):
		return false
	var is_shout: bool = category in ["spot", "combat", "flank", "taunt", "reload", "heal", "kill"]
	if not bypass_limiter and not SabronisAudio.allow_bot_voice(category, is_shout):
		return false
	var fac: String = get_voice_faction_key()
	var clip_meta: Dictionary = SabronisAudio.pick_voice_clip(fac, category, preferred_id)
	if clip_meta.is_empty():
		return false
	var cid: String = str(clip_meta.get("id", ""))
	var st: AudioStream = SabronisAudio.get_voice_stream(cid)
	if st == null:
		return false
	_voice_cat_last_ms[category] = now_ms
	_voice_player.max_distance = float(clip_meta.get("audible_range_m", 42.0 if is_shout else 22.0))
	_voice_player.stream = st
	_voice_player.pitch_scale = randf_range(0.97, 1.03)
	_voice_player.volume_db = 1.0 if is_shout else -2.0
	_voice_player.play()
	SabronisAudio.notify_bot_voice_played(fac, category, clip_meta, global_position)
	return true


func start_chatter_pair(pair_data: Dictionary, partner: Node3D) -> bool:
	if state not in [AIState.IDLE, AIState.PATROL] or hp <= 0.0:
		return false
	if not is_instance_valid(partner) or partner == self:
		return false
	if partner is SabronisNPCAgent and ((partner as SabronisNPCAgent).state not in [AIState.IDLE, AIState.PATROL] or (partner as SabronisNPCAgent).hp <= 0.0):
		return false
	var opener: Dictionary = pair_data.get("opener", {}) as Dictionary
	var reply: Dictionary = pair_data.get("reply", {}) as Dictionary
	if opener.is_empty() or reply.is_empty():
		return false
	var op_id: String = str(opener.get("id", ""))
	var st: AudioStream = SabronisAudio.get_voice_stream(op_id) if SabronisAudio else null
	if st == null:
		return false
	if _voice_player == null:
		_setup_voice_player()
	_face_point(partner.global_position, 0.35)
	_chatter_active = true
	_chatter_partner = partner
	_chatter_pending_reply = reply.duplicate()
	_chatter_reply_timer = float(opener.get("duration_sec", 3.5)) + float(pair_data.get("reply_delay_sec", 0.45))
	_voice_player.max_distance = float(opener.get("audible_range_m", 22.0))
	_voice_player.stream = st
	_voice_player.pitch_scale = randf_range(0.97, 1.03)
	_voice_player.volume_db = -2.5
	_voice_player.play()
	SabronisAudio.notify_bot_voice_played("scav", "chat_pairs", opener, global_position)
	return true


func _tick_chatter_reply(delta: float) -> void:
	if state not in [AIState.IDLE, AIState.PATROL] or hp <= 0.0:
		cancel_chatter()
		return
	_chatter_reply_timer -= delta
	if _chatter_reply_timer > 0.0:
		return
	var partner := _chatter_partner
	var rep: Dictionary = _chatter_pending_reply.duplicate()
	_chatter_pending_reply.clear()
	_chatter_active = false
	_chatter_partner = null
	if is_instance_valid(partner) and partner is SabronisNPCAgent:
		var p_npc := partner as SabronisNPCAgent
		if p_npc.state in [AIState.IDLE, AIState.PATROL] and p_npc.hp > 0.0:
			p_npc.play_chatter_reply(rep, self)


func play_chatter_reply(reply_meta: Dictionary, opener_node: Node3D) -> bool:
	if state not in [AIState.IDLE, AIState.PATROL] or hp <= 0.0:
		return false
	var rep_id: String = str(reply_meta.get("id", ""))
	var st: AudioStream = SabronisAudio.get_voice_stream(rep_id) if SabronisAudio else null
	if st == null:
		return false
	if _voice_player == null:
		_setup_voice_player()
	if is_instance_valid(opener_node):
		_face_point(opener_node.global_position, 0.35)
	_chatter_active = true
	_voice_player.max_distance = float(reply_meta.get("audible_range_m", 22.0))
	_voice_player.stream = st
	_voice_player.pitch_scale = randf_range(0.97, 1.03)
	_voice_player.volume_db = -2.5
	_voice_player.play()
	SabronisAudio.notify_bot_voice_played("scav", "chat_pairs", reply_meta, global_position)
	return true
