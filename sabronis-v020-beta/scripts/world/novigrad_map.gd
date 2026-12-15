extends Node3D
class_name SabronisNovigradMap

## Procedural Data-Driven Builder for Novigrad Terraced Warzone (420m x 180m).
## Builds terraced ArrayMesh terrain + building plinths, MultiMeshInstance3D batches
## for 1,800+ world items & 1,000+ building modules, 100 loot containers, 144 loose loot,
## terrain NavigationMesh, 25 NPCs, 3 Extraction Zones, and Arena-Breakout cross-map Spawn.

const NPC_SCENE := preload("res://scenes/ai/npc_agent.tscn")

const POI_TO_ZONE := {
	"poi_1_west_outskirts": "outskirts",
	"poi_2_commercial_town": "commercial_street",
	"poi_3_motel_apartments": "residential_block",
	"poi_4_railway_yard": "railway_yard",
	"poi_5_factory_complex": "factory_complex",
	"poi_6_hilltop_villa": "residential_block"
}

const SOLID_BOX_ARCH := {
	"arch_factory_floor_slab.glb": [Vector3(4.0, 0.26, 4.0), Vector3(0.0, 0.13, 0.0)],
	"arch_factory_wall_solid.glb": [Vector3(4.0, 3.5, 0.30), Vector3(0.0, 1.75, 0.0)],
	"arch_res_wall_solid.glb": [Vector3(4.0, 3.5, 0.32), Vector3(0.0, 1.75, 0.0)],
	"arch_concrete_pillar.glb": [Vector3(0.55, 3.5, 0.55), Vector3(0.0, 1.75, 0.0)],
	"arch_comm_sidewalk_road.glb": [Vector3(4.0, 0.20, 4.0), Vector3(0.0, 0.05, 0.0)],
	"arch_rail_track_straight.glb": [Vector3(4.0, 0.22, 4.0), Vector3(0.0, 0.11, 0.0)],
	"arch_rail_platform.glb": [Vector3(4.0, 1.10, 4.0), Vector3(0.0, 0.55, 0.0)]
}

const TRIMESH_ARCH := [
	"arch_comm_doorway.glb",
	"arch_comm_storefront.glb",
	"arch_factory_gate_bay.glb",
	"arch_factory_wall_door.glb",
	"arch_factory_roof_truss.glb",
	"arch_res_balcony.glb"
]

const DOORWAY_RAMP_ARCH := [
	"arch_comm_doorway.glb",
	"arch_comm_storefront.glb",
	"arch_factory_gate_bay.glb",
	"arch_factory_wall_door.glb"
]

const DEBUG_DOOR_CHECK := false

const MULTI_BOX_ARCH := {
	"arch_res_wall_window.glb": [
		[Vector3(4.0, 1.05, 0.30), Vector3(0.0, 0.525, 0.0)],
		[Vector3(4.0, 1.05, 0.30), Vector3(0.0, 2.975, 0.0)],
		[Vector3(1.30, 1.40, 0.30), Vector3(-1.35, 1.75, 0.0)],
		[Vector3(1.30, 1.40, 0.30), Vector3(1.35, 1.75, 0.0)]
	],
	"arch_factory_wall_window.glb": [
		[Vector3(4.0, 1.03, 0.30), Vector3(0.0, 0.515, 0.0)],
		[Vector3(4.0, 0.89, 0.30), Vector3(0.0, 3.055, 0.0)],
		[Vector3(0.75, 1.58, 0.30), Vector3(-1.625, 1.82, 0.0)],
		[Vector3(0.75, 1.58, 0.30), Vector3(1.625, 1.82, 0.0)]
	],
	"arch_steel_catwalk.glb": [
		[Vector3(4.0, 0.22, 2.0), Vector3(0.0, 0.11, 0.0)]
	]
}

const WORLD_CHUNK_SIZE := 64.0
const MACRO_CHUNK_SIZE := 96.0

@onready var player: PlayerController = $Player
@onready var hud: TacticalHUD = $TacticalHUD
@onready var map_overlay: SabronisTacticalMapOverlay = $MapLayer/TacticalMapOverlay

var combat_active: bool = true
var _map_data: Dictionary = {}
var _perimeter_poly: Array[Vector2] = []
var _anchor_grid: Dictionary = {} # Vector2i -> Array[Vector4(x, z, y, weight)]
const ANCHOR_CELL := 8.0

var _glb_cache: Dictionary = {} # glb_name -> { "submeshes": Array, "aabb": AABB, "trimeshes": Array }
var _terrain_heights: PackedFloat32Array = PackedFloat32Array()
var _terrain_material: StandardMaterial3D = null
var _terrain_nx: int = 141
var _terrain_nz: int = 71
var _terrain_w: float = 540.0
var _terrain_d: float = 290.0

var _spawned_npcs: Array[SabronisNPCAgent] = []
var _perf_core: Object = null
var _ai_pos_buf := PackedVector3Array()
var _ai_fwd_buf := PackedVector3Array()
var _ai_fac_buf := PackedInt32Array()
var _ai_hp_buf := PackedFloat32Array()
var _ai_alive_buf := PackedByteArray()
var _ai_whisker_buf := PackedFloat32Array()
var _ai_gunshots_buf := PackedVector3Array()
var _hunt_tgt_buf := PackedVector3Array()
var _hunt_lkp_buf := PackedVector3Array()
var _hunt_mem_buf := PackedFloat32Array()
var _hunt_wn_buf := PackedVector3Array()
var _hunt_stuck_buf := PackedInt32Array()
var _hunt_sweep_buf := PackedInt32Array()
var _chatter_relaxed_buf := PackedByteArray()
var _chatter_pair_timer: float = 12.0
var _rust_batch_timer: float = 0.0
var _blob_shadow_mm: MultiMeshInstance3D = null
var _blob_shadow_timer: float = 0.0
var _cull_nodes: Array[Node3D] = []
var _cull_positions: PackedVector3Array = PackedVector3Array()
var _cull_max_dists: PackedFloat32Array = PackedFloat32Array()
var _indoor_loot_spots: Array[Vector3] = []
var _active_extractions: Dictionary = {}
var _raid_rng := RandomNumberGenerator.new()
var _player_spawn_pos: Vector3 = Vector3(-190.0, 0.35, 2.0)

const PLAYER_SPAWN_POOL := [
	{"name": "West Outskirts Road", "x": -190.0, "z": 2.0},
	{"name": "North-West Ridge", "x": -154.0, "z": -50.0},
	{"name": "South-West Valley", "x": -152.0, "z": 50.0},
	{"name": "North Railway Approach", "x": -62.0, "z": -66.0},
	{"name": "South Motel Approach", "x": -48.0, "z": 66.0},
	{"name": "East Highway Overlook", "x": 188.0, "z": 0.0},
	{"name": "North-East Factory Perimeter", "x": 166.0, "z": -52.0},
	{"name": "South-East Villa Approach", "x": 168.0, "z": 52.0}
]

const LOOSE_LOOT_FALLBACK_POOL := [
	"loot_med_bandage_roll", "loot_med_ifak_pouch", "loot_med_injector_stim",
	"loot_food_canned_ration", "loot_food_water_canteen", "loot_food_mre_pack",
	"loot_ind_copper_coil", "loot_ind_hydraulic_valve", "loot_elec_battery_pack",
	"loot_elec_circuit_board", "loot_doc_tactical_map", "loot_gear_ammo_box"
]


func _ready() -> void:
	_raid_rng.randomize()
	if DataManager:
		DataManager.reset_raid_rng()
	if GameState:
		if not GameState.deployed_explicitly:
			GameState.session_mode = "raid"
	combat_active = true
	if player:
		player.safe_zone_mode = false
		player.sync_from_gamestate_loadout()

	_map_data = DataManager.load_novigrad_map() if DataManager else {}
	if _map_data.is_empty():
		push_warning("NovigradMap: Could not load novigrad_warzone_420x180_map.json")
		return

	_parse_perimeter()
	_build_terraced_terrain()
	_build_perimeter_barriers()
	_build_navigation_mesh()

	_build_roads_rails_fences_walls_props_foliage_vehicles()
	_build_26_buildings_and_loot()
	_build_outdoor_containers()
	_build_extractions_and_spawn_player()
	_build_25_npcs()
	_init_rust_perf_core()

	if map_overlay and player:
		map_overlay.setup(player, _active_extractions)
	if hud and hud.has_node("TopCenterNPCControls"):
		var btn_ai := hud.get_node_or_null("TopCenterNPCControls/BtnAIToggle") as Button
		if btn_ai:
			btn_ai.text = "AI: COMBAT" if combat_active else "AI: PASSIVE"

	# Free mesh-extraction cache references cleanly after building all MultiMeshes
	_glb_cache.clear()
	if SabronisAudio:
		SabronisAudio.stop_lobby_bgm(1.0)
		SabronisAudio.play_ambient("amb_novigrad_wind_loop", -14.0, "amb_novigrad_forest_loop", -21.0)
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if s_mgr:
		s_mgr.call("apply_to_current_scene", self)
		s_mgr.call_deferred("apply_to_current_scene")


func toggle_combat_mode() -> bool:
	combat_active = not combat_active
	for npc in _spawned_npcs:
		if is_instance_valid(npc):
			npc.combat_active = combat_active
	return combat_active


# ---------------------------------------------------------------------------
# TERRAIN & ANCHOR INTERPOLATION (540m x 290m, 140 x 70 segments)
# ---------------------------------------------------------------------------

func _parse_perimeter() -> void:
	_perimeter_poly.clear()
	for p in _map_data.get("perimeter_polygon", []):
		_perimeter_poly.append(Vector2(float(p[0]), float(p[1])))


func _point_in_poly(x: float, z: float) -> bool:
	var inside: bool = false
	var n: int = _perimeter_poly.size()
	if n < 3:
		return true
	var j: int = n - 1
	for i in range(n):
		var pi: Vector2 = _perimeter_poly[i]
		var pj: Vector2 = _perimeter_poly[j]
		if ((pi.y > z) != (pj.y > z)) and (x < (pj.x - pi.x) * (z - pi.y) / (pj.y - pi.y + 0.00001) + pi.x):
			inside = not inside
		j = i
	return inside


func _dist_to_poly_edges(pt: Vector2) -> float:
	var min_d: float = 1e9
	var n: int = _perimeter_poly.size()
	for i in range(n):
		var a: Vector2 = _perimeter_poly[i]
		var b: Vector2 = _perimeter_poly[(i + 1) % n]
		var ab: Vector2 = b - a
		var denom: float = maxf(0.0001, ab.length_squared())
		var t: float = clampf((pt - a).dot(ab) / denom, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		min_d = minf(min_d, pt.distance_to(closest))
	return min_d


func _add_anchor(x: float, z: float, y: float, w: float = 1.0) -> void:
	if not _point_in_poly(x, z):
		return
	var cx: int = int(floor(x / ANCHOR_CELL))
	var cz: int = int(floor(z / ANCHOR_CELL))
	var key := Vector2i(cx, cz)
	if not _anchor_grid.has(key):
		_anchor_grid[key] = []
	(_anchor_grid[key] as Array).append(Vector4(x, z, y, w))


func _collect_terrain_anchors() -> void:
	_anchor_grid.clear()
	for key in ["roads", "rails", "fences", "props", "foliage", "vehicles"]:
		var wt: float = 1.8 if (key == "roads" or key == "rails") else 1.0
		for entry in _map_data.get(key, []):
			var pos: Array = entry["pos"]
			_add_anchor(float(pos[0]), float(pos[2]), float(pos[1]), wt)

	for bp in _map_data.get("building_placements", []):
		var by: float = float(bp["pos"][1]) - 0.08
		var aabb: Array = bp.get("world_aabb", [])
		if aabb.size() == 4:
			var x0: float = float(aabb[0])
			var x1: float = float(aabb[1])
			var z0: float = float(aabb[2])
			var z1: float = float(aabb[3])
			var gx: float = x0
			while gx <= x1 + 0.1:
				var gz: float = z0
				while gz <= z1 + 0.1:
					_add_anchor(gx, gz, by, 2.2)
					gz += 4.0
				gx += 4.0

	for poi in _map_data.get("pois", []):
		var px: float = float(poi["x"])
		var pz: float = float(poi["z"])
		var py: float = 0.0
		match str(poi["id"]):
			"poi_4_railway_yard", "poi_5_factory_complex":
				py = 5.0
			"poi_6_hilltop_villa":
				py = 6.5
		_add_anchor(px, pz, py, 0.8)


func _splat_anchor(sum_wy: PackedFloat32Array, sum_w: PackedFloat32Array, wx: float, wz: float, wy: float, wt: float, half_w: float, half_d: float, step_x: float, step_z: float) -> void:
	if not _point_in_poly(wx, wz):
		return
	var fx: float = clampf((wx + half_w) / step_x, 0.0, float(_terrain_nx - 1))
	var fz: float = clampf((wz + half_d) / step_z, 0.0, float(_terrain_nz - 1))
	var ix0: int = mini(int(floor(fx)), _terrain_nx - 1)
	var iz0: int = mini(int(floor(fz)), _terrain_nz - 1)
	var ix1: int = mini(ix0 + 1, _terrain_nx - 1)
	var iz1: int = mini(iz0 + 1, _terrain_nz - 1)
	var tx: float = fx - float(ix0)
	var tz: float = fz - float(iz0)
	var ws := [
		[iz0 * _terrain_nx + ix0, (1.0 - tx) * (1.0 - tz)],
		[iz0 * _terrain_nx + ix1, tx * (1.0 - tz)],
		[iz1 * _terrain_nx + ix0, (1.0 - tx) * tz],
		[iz1 * _terrain_nx + ix1, tx * tz]
	]
	for pair in ws:
		var idx: int = int(pair[0])
		var w: float = wt * maxf(0.05, float(pair[1]))
		sum_wy[idx] += w * wy
		sum_w[idx] += w


func _splat_dirt_radius(dirt_mask: PackedFloat32Array, wx: float, wz: float, rad: int, half_w: float, half_d: float, step_x: float, step_z: float) -> void:
	var cix: int = clampi(int(round((wx + half_w) / step_x)), 0, _terrain_nx - 1)
	var ciz: int = clampi(int(round((wz + half_d) / step_z)), 0, _terrain_nz - 1)
	var r_f: float = float(rad) + 0.5
	for dz in range(-rad, rad + 1):
		var nz: int = ciz + dz
		if nz < 0 or nz >= _terrain_nz:
			continue
		for dx in range(-rad, rad + 1):
			var nx: int = cix + dx
			if nx < 0 or nx >= _terrain_nx:
				continue
			var d: float = sqrt(float(dx * dx + dz * dz))
			var falloff: float = clampf(1.0 - d / r_f, 0.0, 1.0)
			if falloff > 0.0:
				var idx: int = nz * _terrain_nx + nx
				dirt_mask[idx] = maxf(dirt_mask[idx], falloff)


func _build_terraced_terrain() -> void:
	var tcfg: Dictionary = _map_data.get("terrain_config", {})
	var msz: Array = tcfg.get("mesh_size_m", [540, 290])
	var segs: Array = tcfg.get("segments", [140, 70])
	_terrain_w = float(msz[0])
	_terrain_d = float(msz[1])
	var sx: int = int(segs[0])
	var sz: int = int(segs[1])
	_terrain_nx = sx + 1
	_terrain_nz = sz + 1
	var max_mtn_y: float = float(tcfg.get("perimeter_mountain_max_y", 34.0))

	var total_verts: int = _terrain_nx * _terrain_nz
	_terrain_heights.resize(total_verts)
	var sum_wy := PackedFloat32Array()
	sum_wy.resize(total_verts)
	var sum_w := PackedFloat32Array()
	sum_w.resize(total_verts)
	var dirt_mask := PackedFloat32Array()
	dirt_mask.resize(total_verts)
	var contact_ao := PackedFloat32Array()
	contact_ao.resize(total_verts)

	var half_w: float = _terrain_w * 0.5
	var half_d: float = _terrain_d * 0.5
	var step_x: float = _terrain_w / float(sx)
	var step_z: float = _terrain_d / float(sz)

	# 1. Fast O(N_anchors) bilinear splat onto terrain grid + subtle ground contact AO
	for key in ["roads", "rails", "fences", "props", "foliage", "vehicles"]:
		var wt: float = 2.0 if (key == "roads" or key == "rails") else 1.0
		var is_worn_ground: bool = (key == "roads" or key == "rails" or key == "vehicles")
		for entry in _map_data.get(key, []):
			var pos: Array = entry["pos"]
			var px: float = float(pos[0])
			var pz: float = float(pos[2])
			var g_str: String = str(entry.get("glb", ""))
			_splat_anchor(sum_wy, sum_w, px, pz, float(pos[1]), wt, half_w, half_d, step_x, step_z)
			if is_worn_ground:
				_splat_dirt_radius(dirt_mask, px, pz, 2, half_w, half_d, step_x, step_z)
			if key in ["vehicles", "props"] or g_str in ["foliage_pine_tree.glb", "foliage_birch_dead_tree.glb"]:
				_splat_dirt_radius(contact_ao, px, pz, 1, half_w, half_d, step_x, step_z)

	for bp in _map_data.get("building_placements", []):
		var by: float = float(bp["pos"][1]) - 0.08
		var aabb: Array = bp.get("world_aabb", [])
		if aabb.size() == 4:
			var gx: float = float(aabb[0])
			while gx <= float(aabb[1]) + 0.1:
				var gz: float = float(aabb[2])
				while gz <= float(aabb[3]) + 0.1:
					_splat_anchor(sum_wy, sum_w, gx, gz, by, 2.5, half_w, half_d, step_x, step_z)
					_splat_dirt_radius(dirt_mask, gx, gz, 2, half_w, half_d, step_x, step_z)
					_splat_dirt_radius(contact_ao, gx, gz, 1, half_w, half_d, step_x, step_z)
					gz += 4.0
				gx += 4.0

	for poi in _map_data.get("pois", []):
		var py: float = 5.0 if str(poi["id"]) in ["poi_4_railway_yard", "poi_5_factory_complex"] else (6.5 if str(poi["id"]) == "poi_6_hilltop_villa" else 0.0)
		_splat_anchor(sum_wy, sum_w, float(poi["x"]), float(poi["z"]), py, 0.8, half_w, half_d, step_x, step_z)

	var locked := PackedByteArray()
	locked.resize(total_verts)
	for i in range(total_verts):
		if sum_w[i] > 0.0001:
			_terrain_heights[i] = sum_wy[i] / sum_w[i]
			locked[i] = 1
		else:
			_terrain_heights[i] = 0.0
			locked[i] = 0

	# 2. Fast iterative diffusion (~25ms) to smoothly bridge sparse gaps & edge rims
	var cur := _terrain_heights.duplicate()
	var next_h := PackedFloat32Array()
	next_h.resize(total_verts)
	var has_val := locked.duplicate()
	for _pass in range(18):
		for iz in range(_terrain_nz):
			var row_off: int = iz * _terrain_nx
			for ix in range(_terrain_nx):
				var idx: int = row_off + ix
				if locked[idx] == 1:
					next_h[idx] = cur[idx]
					continue
				var acc: float = 0.0
				var cnt: float = 0.0
				if ix > 0 and has_val[idx - 1] == 1:
					acc += cur[idx - 1]; cnt += 1.0
				if ix + 1 < _terrain_nx and has_val[idx + 1] == 1:
					acc += cur[idx + 1]; cnt += 1.0
				if iz > 0 and has_val[idx - _terrain_nx] == 1:
					acc += cur[idx - _terrain_nx]; cnt += 1.0
				if iz + 1 < _terrain_nz and has_val[idx + _terrain_nx] == 1:
					acc += cur[idx + _terrain_nx]; cnt += 1.0
				if cnt > 0.0:
					next_h[idx] = acc / cnt
					has_val[idx] = 1
				else:
					next_h[idx] = cur[idx]
		cur = next_h.duplicate()
	_terrain_heights = cur

	var verts := PackedVector3Array()
	verts.resize(total_verts)
	var normals := PackedVector3Array()
	normals.resize(total_verts)
	var colors := PackedColorArray()
	colors.resize(total_verts)

	for iz in range(_terrain_nz):
		var wz: float = -half_d + float(iz) * step_z
		for ix in range(_terrain_nx):
			var wx: float = -half_w + float(ix) * step_x
			var idx: int = iz * _terrain_nx + ix
			var h: float = _terrain_heights[idx]
			if not _point_in_poly(wx, wz):
				var d_out: float = _dist_to_poly_edges(Vector2(wx, wz))
				var t_mtn: float = clampf(d_out / 34.0, 0.0, 1.0)
				var ridge: float = pow(t_mtn, 1.32) * (max_mtn_y - h)
				var undul: float = (sin(wx * 0.055) * cos(wz * 0.068) + 0.45 * sin(wx * 0.12 - wz * 0.08)) * clampf(d_out / 16.0, 0.0, 1.0) * 3.0
				h = clampf(h + ridge + undul, -0.5, max_mtn_y + 2.0)
				_terrain_heights[idx] = h
			verts[idx] = Vector3(wx, h, wz)

	# Compute smooth finite-difference normals + Eastern-European industrial terrain vertex colors
	var uvs := PackedVector2Array()
	uvs.resize(total_verts)

	# Vertex colors modulate the multi-tone 256x256 procedural soil+grass albedo texture
	var col_olive_dry := Color(0.68, 0.72, 0.56) # rumput kusam steppe Eropa Timur
	var col_dirt_road := Color(0.70, 0.63, 0.53) # tanah kering kecoklatan zona industri
	var col_rock_slope := Color(0.60, 0.63, 0.65) # lereng bukit batu slate dingin

	for iz in range(_terrain_nz):
		for ix in range(_terrain_nx):
			var idx: int = iz * _terrain_nx + ix
			var hL: float = _terrain_heights[iz * _terrain_nx + maxi(0, ix - 1)]
			var hR: float = _terrain_heights[iz * _terrain_nx + mini(_terrain_nx - 1, ix + 1)]
			var hD: float = _terrain_heights[maxi(0, iz - 1) * _terrain_nx + ix]
			var hU: float = _terrain_heights[mini(_terrain_nz - 1, iz + 1) * _terrain_nx + ix]
			var n := Vector3((hL - hR) / (2.0 * step_x), 1.0, (hD - hU) / (2.0 * step_z)).normalized()
			normals[idx] = n

			var p: Vector3 = verts[idx]
			uvs[idx] = Vector2((p.x + half_w) / _terrain_w, (p.z + half_d) / _terrain_d)

			var slope: float = 1.0 - n.y
			var patch_t: float = clampf(0.5 + 0.5 * sin(p.x * 0.048 + p.z * 0.061) * cos(p.x * 0.033 - p.z * 0.044), 0.0, 1.0)
			var col: Color = col_olive_dry.lerp(col_dirt_road, patch_t * 0.38)
			if p.y >= 3.6:
				col = col.lerp(Color(0.66, 0.66, 0.54), 0.35)
			if dirt_mask[idx] > 0.05:
				col = col.lerp(col_dirt_road, clampf(dirt_mask[idx], 0.0, 0.92))
			if slope > 0.09 or p.y > 14.0:
				var rock_t: float = maxf(clampf((slope - 0.09) * 3.6, 0.0, 0.92), clampf((p.y - 14.0) / 14.0, 0.0, 0.85))
				col = col.lerp(col_rock_slope, rock_t)
			var ao_mult: float = 1.0 - 0.24 * clampf(contact_ao[idx], 0.0, 1.0)
			var micro: float = (0.90 + 0.10 * sin(p.x * 0.27 + p.z * 0.21) * cos(p.x * 0.11 - p.z * 0.17)) * ao_mult
			colors[idx] = Color(col.r * micro, col.g * micro, col.b * micro, 1.0)

	# Synchronous 256x256 seamless procedural soil + dry grass albedo texture (zero async blank frames, zero normal map cost)
	var noise_macro := FastNoiseLite.new()
	noise_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_macro.seed = 4207
	noise_macro.frequency = 0.032
	noise_macro.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise_macro.fractal_octaves = 4
	noise_macro.fractal_lacunarity = 2.35
	noise_macro.fractal_gain = 0.58

	var grad_albedo := Gradient.new()
	grad_albedo.offsets = PackedFloat32Array([0.0, 0.28, 0.54, 0.78, 1.0])
	grad_albedo.colors = PackedColorArray([
		Color(0.36, 0.33, 0.27, 1.0), # tanah lembap gelap / kerikil
		Color(0.50, 0.45, 0.37, 1.0), # tanah kering kecoklatan
		Color(0.47, 0.51, 0.37, 1.0), # rumput kusam zaitun
		Color(0.58, 0.54, 0.44, 1.0), # debu tanah industri
		Color(0.56, 0.58, 0.43, 1.0)  # rumput kering pucat
	])

	var tex_albedo := NoiseTexture2D.new()
	tex_albedo.width = 256
	tex_albedo.height = 256
	tex_albedo.seamless = true
	tex_albedo.seamless_blend_skirt = 0.15
	tex_albedo.generate_mipmaps = true
	tex_albedo.noise = noise_macro
	tex_albedo.color_ramp = grad_albedo

	var shared_terrain_mat := StandardMaterial3D.new()
	shared_terrain_mat.vertex_color_use_as_albedo = true
	shared_terrain_mat.albedo_texture = tex_albedo
	# Isotropic 5.0m x 5.0m tiling across 540m x 290m terrain so grit & soil patches look sharp close-up
	shared_terrain_mat.uv1_scale = Vector3(108.0, 58.0, 1.0)
	shared_terrain_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shared_terrain_mat.normal_enabled = false
	shared_terrain_mat.roughness = 0.94
	shared_terrain_mat.metallic = 0.0
	shared_terrain_mat.metallic_specular = 0.06
	_terrain_material = shared_terrain_mat

	# Partition terrain into 4 x 2 = 8 spatial chunks so frustum & physics BVH cull distant terrain
	var chunk_bx: int = 4
	var chunk_bz: int = 2
	var seg_x_step: int = int(ceil(float(sx) / float(chunk_bx)))
	var seg_z_step: int = int(ceil(float(sz) / float(chunk_bz)))

	for bz in range(chunk_bz):
		var z0: int = bz * seg_z_step
		var z1: int = mini(sz, (bz + 1) * seg_z_step)
		if z1 <= z0:
			continue
		for bx in range(chunk_bx):
			var x0: int = bx * seg_x_step
			var x1: int = mini(sx, (bx + 1) * seg_x_step)
			if x1 <= x0:
				continue
			var c_nx: int = (x1 - x0) + 1
			var c_nz: int = (z1 - z0) + 1
			var mid_ix: int = (x0 + x1) / 2
			var mid_iz: int = (z0 + z1) / 2
			var chunk_origin: Vector3 = verts[mid_iz * _terrain_nx + mid_ix]

			var c_verts := PackedVector3Array()
			var c_norms := PackedVector3Array()
			var c_cols := PackedColorArray()
			var c_uvs := PackedVector2Array()
			c_verts.resize(c_nx * c_nz)
			c_norms.resize(c_nx * c_nz)
			c_cols.resize(c_nx * c_nz)
			c_uvs.resize(c_nx * c_nz)

			for cz_i in range(c_nz):
				var src_iz: int = z0 + cz_i
				for cx_i in range(c_nx):
					var src_ix: int = x0 + cx_i
					var src_idx: int = src_iz * _terrain_nx + src_ix
					var dst_idx: int = cz_i * c_nx + cx_i
					c_verts[dst_idx] = verts[src_idx] - chunk_origin
					c_norms[dst_idx] = normals[src_idx]
					c_cols[dst_idx] = colors[src_idx]
					c_uvs[dst_idx] = uvs[src_idx]

			var c_sx: int = x1 - x0
			var c_sz: int = z1 - z0
			var c_indices := PackedInt32Array()
			c_indices.resize(c_sx * c_sz * 6)
			var ck: int = 0
			for cz_i in range(c_sz):
				for cx_i in range(c_sx):
					var i0: int = cz_i * c_nx + cx_i
					var i1: int = i0 + 1
					var i2: int = i0 + c_nx
					var i3: int = i2 + 1
					c_indices[ck] = i0; c_indices[ck + 1] = i1; c_indices[ck + 2] = i2
					c_indices[ck + 3] = i1; c_indices[ck + 4] = i3; c_indices[ck + 5] = i2
					ck += 6

			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = c_verts
			arrays[Mesh.ARRAY_NORMAL] = c_norms
			arrays[Mesh.ARRAY_COLOR] = c_cols
			arrays[Mesh.ARRAY_TEX_UV] = c_uvs
			arrays[Mesh.ARRAY_INDEX] = c_indices

			var arr_mesh := ArrayMesh.new()
			arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			arr_mesh.surface_set_material(0, shared_terrain_mat)

			var mi := MeshInstance3D.new()
			mi.name = "TerrainChunk_%d_%d" % [bx, bz]
			mi.position = chunk_origin
			mi.mesh = arr_mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			$TerrainRoot.add_child(mi)

			var body := StaticBody3D.new()
			body.name = "TerrainBodyChunk_%d_%d" % [bx, bz]
			body.position = chunk_origin
			body.collision_layer = 1 | 16
			body.collision_mask = 0
			var col := CollisionShape3D.new()
			col.shape = arr_mesh.create_trimesh_shape()
			body.add_child(col)
			$TerrainRoot.add_child(body)


func _sample_terrain_height(wx: float, wz: float) -> float:
	if _terrain_heights.is_empty():
		return 0.0
	var half_w: float = _terrain_w * 0.5
	var half_d: float = _terrain_d * 0.5
	var u: float = clampf((wx + half_w) / _terrain_w, 0.0, 0.9999) * float(_terrain_nx - 1)
	var v: float = clampf((wz + half_d) / _terrain_d, 0.0, 0.9999) * float(_terrain_nz - 1)
	var ix: int = int(floor(u))
	var iz: int = int(floor(v))
	var fx: float = u - float(ix)
	var fz: float = v - float(iz)
	var ix1: int = mini(ix + 1, _terrain_nx - 1)
	var iz1: int = mini(iz + 1, _terrain_nz - 1)
	var h00: float = _terrain_heights[iz * _terrain_nx + ix]
	var h10: float = _terrain_heights[iz * _terrain_nx + ix1]
	var h01: float = _terrain_heights[iz1 * _terrain_nx + ix]
	var h11: float = _terrain_heights[iz1 * _terrain_nx + ix1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


func _build_perimeter_barriers() -> void:
	var n: int = _perimeter_poly.size()
	if n < 3:
		return
	var body := StaticBody3D.new()
	body.name = "PerimeterPlayableBounds"
	body.collision_layer = 1 | 16
	body.collision_mask = 0
	for i in range(n):
		var a: Vector2 = _perimeter_poly[i]
		var b: Vector2 = _perimeter_poly[(i + 1) % n]
		var mid: Vector2 = (a + b) * 0.5
		var d: Vector2 = b - a
		var len_seg: float = d.length()
		var outward: Vector2 = Vector2(d.y, -d.x).normalized()
		if _point_in_poly(mid.x + outward.x * 2.0, mid.y + outward.y * 2.0):
			outward = -outward
		var wall_pt: Vector2 = mid + outward * 3.5
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(len_seg + 2.0, 16.0, 1.0)
		col.shape = box
		var yaw: float = atan2(-d.y, d.x)
		col.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(wall_pt.x, 7.0, wall_pt.y))
		body.add_child(col)
	$TerrainRoot.add_child(body)


func _build_navigation_mesh() -> void:
	var nav_region := NavigationRegion3D.new()
	nav_region.name = "NovigradNavRegion"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.34
	nav_mesh.agent_height = 1.85
	nav_mesh.agent_max_climb = 0.52
	nav_mesh.agent_max_slope = 52.0
	var step: float = 2.5
	var cols: int = int(floor(424.0 / step))
	var rows: int = int(floor(184.0 / step))
	var nx: int = cols + 1
	var nz: int = rows + 1

	var verts := PackedVector3Array()
	verts.resize(nx * nz)
	for iz in range(nz):
		var z: float = -92.0 + float(iz) * step
		for ix in range(nx):
			var x: float = -212.0 + float(ix) * step
			verts[iz * nx + ix] = Vector3(x, _sample_terrain_height(x, z) + 0.08, z)
	nav_mesh.vertices = verts

	for iz in range(rows):
		var cz: float = -92.0 + (float(iz) + 0.5) * step
		for ix in range(cols):
			var cx: float = -212.0 + (float(ix) + 0.5) * step
			if _point_in_poly(cx, cz):
				var i0: int = iz * nx + ix
				var i1: int = i0 + 1
				var i2: int = i0 + nx
				var i3: int = i2 + 1
				nav_mesh.add_polygon(PackedInt32Array([i0, i1, i3, i2]))

	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)


# ---------------------------------------------------------------------------
# GLB EXTRACTION & MULTIMESH BATCHING
# ---------------------------------------------------------------------------

func _get_glb_info(glb_name: String, build_trimesh: bool = false) -> Dictionary:
	if _glb_cache.has(glb_name):
		var existing: Dictionary = _glb_cache[glb_name]
		if build_trimesh and (existing["trimeshes"] as Array).is_empty():
			_populate_trimeshes_for_info(existing)
		return existing

	var info := {"submeshes": [], "aabb": AABB(), "trimeshes": []}
	var path: String = DataManager.get_glb_path(glb_name) if DataManager else ""
	if path.is_empty():
		_glb_cache[glb_name] = info
		return info
	var packed: PackedScene = load(path)
	if not packed:
		_glb_cache[glb_name] = info
		return info

	var inst := packed.instantiate() as Node3D
	if not inst:
		_glb_cache[glb_name] = info
		return info

	var opaque_entries: Array = []
	var glass_entries: Array = []
	var raw_submeshes: Array = []
	var combined_aabb := AABB()
	var has_aabb: bool = false
	var stack: Array = [[inst, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var parent_xf: Transform3D = item[1]
		var cur_xf: Transform3D = parent_xf * (cur as Node3D).transform if (cur != inst and cur is Node3D) else parent_xf
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				raw_submeshes.append({"mesh": mi.mesh, "local_xform": cur_xf, "node_name": cur.name})
				var is_glass: bool = ("glass" in cur.name.to_lower())
				if not is_glass and mi.mesh.get_surface_count() > 0:
					var m0: Material = mi.mesh.surface_get_material(0)
					if m0 is BaseMaterial3D and "glass" in (m0 as BaseMaterial3D).resource_name.to_lower() and (m0 as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
						is_glass = true
				var entry := {"mesh": mi.mesh, "xform": cur_xf}
				if is_glass:
					glass_entries.append(entry)
				else:
					opaque_entries.append(entry)
				var mb: AABB = cur_xf * mi.mesh.get_aabb()
				combined_aabb = mb if not has_aabb else combined_aabb.merge(mb)
				has_aabb = true
		for ch in cur.get_children():
			stack.append([ch, cur_xf])

	if not opaque_entries.is_empty():
		var op_mesh: ArrayMesh = SabronisMeshOptimizer.merge_mesh_entries(opaque_entries, "nv_op:" + glb_name, true)
		if op_mesh and op_mesh.get_surface_count() > 0:
			(info["submeshes"] as Array).append({"mesh": op_mesh, "local_xform": Transform3D.IDENTITY, "is_glass": false})
	if not glass_entries.is_empty():
		var gl_mesh: ArrayMesh = SabronisMeshOptimizer.merge_mesh_entries(glass_entries, "nv_gl:" + glb_name, false)
		if gl_mesh and gl_mesh.get_surface_count() > 0:
			(info["submeshes"] as Array).append({"mesh": gl_mesh, "local_xform": Transform3D.IDENTITY, "is_glass": true})

	info["raw_submeshes"] = raw_submeshes
	inst.free()
	info["aabb"] = combined_aabb
	if build_trimesh:
		_populate_trimeshes_for_info(info)
	_glb_cache[glb_name] = info
	return info


func _populate_trimeshes_for_info(info: Dictionary) -> void:
	var tms: Array = info["trimeshes"]
	if not tms.is_empty():
		return
	var src: Array = info.get("raw_submeshes", info["submeshes"]) as Array
	for sm in src:
		var nm: String = str(sm.get("node_name", "")).to_lower()
		# Never create trimesh blockers on glass panes, steel rails/gratings, or hazard accents
		if "glass" in nm or "rustedsteel" in nm or "grate" in nm:
			continue
		var m: Mesh = sm["mesh"]
		if m:
			var shape: ConcavePolygonShape3D = m.create_trimesh_shape()
			if shape:
				tms.append({"shape": shape, "local_xform": sm["local_xform"]})


func _chunk_key_for_pos(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / WORLD_CHUNK_SIZE)), int(floor(pos.z / WORLD_CHUNK_SIZE)))


func _add_chunked_collider(chunk_map: Dictionary, world_pos: Vector3, shape: Shape3D, world_xf: Transform3D) -> void:
	var ck: Vector2i = _chunk_key_for_pos(world_pos)
	if not chunk_map.has(ck):
		chunk_map[ck] = []
	(chunk_map[ck] as Array).append({"shape": shape, "xform": world_xf})


func _finalize_chunked_colliders(parent: Node3D, base_name: String, chunk_map: Dictionary, col_layer: int = 1 | 16) -> void:
	var folder := Node3D.new()
	folder.name = base_name
	parent.add_child(folder)
	for ck in chunk_map.keys():
		var entries: Array = chunk_map[ck]
		if entries.is_empty():
			continue
		var cx: float = (float((ck as Vector2i).x) + 0.5) * WORLD_CHUNK_SIZE
		var cz: float = (float((ck as Vector2i).y) + 0.5) * WORLD_CHUNK_SIZE
		var chunk_origin := Vector3(cx, 0.0, cz)
		var inv_origin := Transform3D(Basis.IDENTITY, -chunk_origin)

		var body := StaticBody3D.new()
		body.name = "%s_%d_%d" % [base_name, (ck as Vector2i).x, (ck as Vector2i).y]
		body.position = chunk_origin
		body.collision_layer = col_layer
		body.collision_mask = 0
		for e in entries:
			var col := CollisionShape3D.new()
			col.shape = e["shape"]
			col.transform = inv_origin * (e["xform"] as Transform3D)
			body.add_child(col)
		folder.add_child(body)


func _make_item_xform(entry: Dictionary, pitch_mode: String = "") -> Transform3D:
	var pos: Array = entry["pos"]
	var rot: float = float(entry.get("rot", 0.0))
	var sc: float = float(entry.get("scale", 1.0))
	var basis := Basis(Vector3.UP, deg_to_rad(rot))
	if pitch_mode == "road":
		var p_deg: float = float(entry.get("pitch", 0.0))
		if absf(p_deg) > 0.001:
			basis = basis * Basis(Vector3.BACK, deg_to_rad(p_deg))
	elif pitch_mode == "rail":
		var p_deg2: float = float(entry.get("pitch", 0.0))
		if absf(p_deg2) > 0.001:
			basis = basis * Basis(Vector3.RIGHT, -deg_to_rad(p_deg2))
	if absf(sc - 1.0) > 0.001:
		basis = basis.scaled(Vector3(sc, sc, sc))
	return Transform3D(basis, Vector3(float(pos[0]), float(pos[1]), float(pos[2])))


func _emit_multimesh_group(parent: Node3D, group_name: String, grouped_xforms: Dictionary, cast_shadow: bool, default_vis_range: float = 0.0, per_glb_vis_range: Dictionary = {}, chunk_size: float = WORLD_CHUNK_SIZE) -> void:
	var folder := Node3D.new()
	folder.name = group_name
	parent.add_child(folder)

	for glb_name in grouped_xforms.keys():
		var xf_list: Array = grouped_xforms[glb_name]
		if xf_list.is_empty():
			continue
		var info: Dictionary = _get_glb_info(str(glb_name), false)
		var submeshes: Array = info["submeshes"]
		var vis_end: float = float(per_glb_vis_range.get(str(glb_name), default_vis_range))

		# Bucket instances into spatial chunks so frustum & visibility culling work per sector
		var chunked: Dictionary = {}
		for xf_var in xf_list:
			var xf: Transform3D = xf_var as Transform3D
			var ck := Vector2i(int(floor(xf.origin.x / chunk_size)), int(floor(xf.origin.z / chunk_size)))
			if not chunked.has(ck):
				chunked[ck] = []
			(chunked[ck] as Array).append(xf)

		for ck in chunked.keys():
			var c_xfs: Array = chunked[ck]
			var avg_pos := Vector3.ZERO
			for xf_var in c_xfs:
				avg_pos += (xf_var as Transform3D).origin
			avg_pos /= float(c_xfs.size())
			var inv_chunk := Transform3D(Basis.IDENTITY, -avg_pos)

			for s_idx in range(submeshes.size()):
				var sm: Dictionary = submeshes[s_idx]
				var is_glass: bool = bool(sm.get("is_glass", false))
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = sm["mesh"]
				mm.instance_count = c_xfs.size()
				var loc_xf: Transform3D = sm["local_xform"]
				for i in range(c_xfs.size()):
					mm.set_instance_transform(i, inv_chunk * (c_xfs[i] as Transform3D) * loc_xf)

				var mmi := MultiMeshInstance3D.new()
				mmi.name = "%s_%d_%d_%d" % [str(glb_name).get_basename(), (ck as Vector2i).x, (ck as Vector2i).y, s_idx]
				mmi.position = avg_pos
				mmi.multimesh = mm
				var glb_s: String = str(glb_name)
				var is_big_tree: bool = (glb_s == "foliage_pine_tree.glb" or glb_s == "foliage_birch_dead_tree.glb")
				var is_large_cover_prop: bool = (glb_s in [
					"prop_bus_stop_shelter.glb",
					"prop_hesco_barrier.glb",
					"prop_jersey_barrier.glb",
					"prop_industrial_dumpster.glb",
					"prop_sandbag_wall.glb"
				])
				var is_forced_no_shadow: bool = (
					glb_s in [
						"foliage_dry_grass_tuft.glb",
						"foliage_overgrown_bush.glb",
						"arch_comm_sidewalk_road.glb",
						"arch_rail_track_straight.glb",
						"arch_rail_platform.glb",
						"prop_chainlink_fence.glb",
						"prop_concrete_utility_pole.glb",
						"prop_concrete_rubble_pile.glb",
						"prop_wood_pallet_stack.glb",
						"prop_steel_drum_cluster.glb",
						"prop_metal_shelf_industrial.glb"
					]
					or group_name in ["RoadsMultiMesh", "RailsMultiMesh", "FencesMultiMesh", "IndoorPropsMultiMesh"]
				)
				var skip_arch_shadow: bool = (glb_s in [
					"arch_concrete_pillar.glb", "arch_res_staircase.glb",
					"arch_factory_floor_slab.glb", "arch_res_balcony.glb", "arch_steel_catwalk.glb"
				])
				# Shadow caster hygiene: ONLY main buildings, vehicles / large cover props, and NPCs cast shadows (trees optional on HIGH)
				var wants_shadow: bool = (cast_shadow or is_large_cover_prop) and not is_forced_no_shadow and not is_glass and not skip_arch_shadow
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if wants_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if is_big_tree:
					mmi.set_meta("_sab_tree_caster", true)
				elif wants_shadow:
					mmi.set_meta("_sab_arch_caster", true)
				var tier: String = "macro"
				if is_glass:
					tier = "glass"
				elif glb_s == "foliage_dry_grass_tuft.glb":
					tier = "grass"
				elif glb_s in [
					"foliage_overgrown_bush.glb",
					"prop_concrete_rubble_pile.glb",
					"prop_wood_pallet_stack.glb",
					"prop_steel_drum_cluster.glb",
					"prop_metal_shelf_industrial.glb"
				] or group_name == "IndoorPropsMultiMesh":
					tier = "clutter"
				elif group_name in ["FencesMultiMesh", "PropsMultiMesh", "VehiclesMultiMesh"] or is_big_tree:
					tier = "prop"
				mmi.set_meta("_sab_vis_tier", tier)
				var sm_vis: float = minf(vis_end, 42.0) if (is_glass and vis_end > 0.0) else (42.0 if is_glass else vis_end)
				if tier == "grass":
					sm_vis = minf(sm_vis, 55.0) if sm_vis > 0.0 else 55.0
				elif tier == "clutter":
					sm_vis = minf(sm_vis, 68.0) if sm_vis > 0.0 else 68.0
				if sm_vis > 0.0:
					mmi.visibility_range_end = sm_vis
					mmi.visibility_range_end_margin = 6.0 if tier in ["grass", "clutter"] else 0.0
					mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if tier in ["grass", "clutter"] else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				folder.add_child(mmi)


func _build_roads_rails_fences_walls_props_foliage_vehicles() -> void:
	# 1. Foliage (790) -> walk-through grass/bush, trunk collider on trees (chunked)
	var fol_groups: Dictionary = {}
	var tree_chunks: Dictionary = {}
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.28
	trunk_shape.height = 4.6

	for entry in _map_data.get("foliage", []):
		var g: String = str(entry["glb"])
		var xf: Transform3D = _make_item_xform(entry)
		if not fol_groups.has(g):
			fol_groups[g] = []
		(fol_groups[g] as Array).append(xf)
		if g == "foliage_pine_tree.glb" or g == "foliage_birch_dead_tree.glb":
			var p: Array = entry["pos"]
			var t_pos := Vector3(float(p[0]), float(p[1]) + 2.3, float(p[2]))
			_add_chunked_collider(tree_chunks, t_pos, trunk_shape, Transform3D(Basis.IDENTITY, t_pos))

	_emit_multimesh_group($EnvironmentBatches, "FoliageMultiMesh", fol_groups, false, 145.0, {
		"foliage_dry_grass_tuft.glb": 45.0,
		"foliage_overgrown_bush.glb": 95.0,
		"foliage_pine_tree.glb": 145.0,
		"foliage_birch_dead_tree.glb": 145.0
	}, WORLD_CHUNK_SIZE)
	_finalize_chunked_colliders($EnvironmentBatches, "FoliageTreeColliders", tree_chunks)

	# 2. Roads (206) -> cast_shadow OFF
	var road_groups: Dictionary = {}
	var road_chunks: Dictionary = {}
	var road_box := BoxShape3D.new()
	road_box.size = Vector3(4.0, 0.20, 4.0)
	for entry in _map_data.get("roads", []):
		var g: String = str(entry["glb"])
		var xf: Transform3D = _make_item_xform(entry, "road")
		road_groups[g] = road_groups.get(g, [])
		(road_groups[g] as Array).append(xf)
		_add_chunked_collider(road_chunks, xf.origin, road_box, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0)))
	_emit_multimesh_group($EnvironmentBatches, "RoadsMultiMesh", road_groups, false, 195.0, {}, MACRO_CHUNK_SIZE)
	_finalize_chunked_colliders($EnvironmentBatches, "RoadColliders", road_chunks)

	# 3. Rails (184) -> cast_shadow OFF
	var rail_groups: Dictionary = {}
	var rail_chunks: Dictionary = {}
	var track_box := BoxShape3D.new()
	track_box.size = Vector3(4.0, 0.22, 4.0)
	var plat_box := BoxShape3D.new()
	plat_box.size = Vector3(4.0, 1.10, 4.0)
	for entry in _map_data.get("rails", []):
		var g: String = str(entry["glb"])
		var xf: Transform3D = _make_item_xform(entry, "rail")
		rail_groups[g] = rail_groups.get(g, [])
		(rail_groups[g] as Array).append(xf)
		if g == "arch_rail_platform.glb":
			_add_chunked_collider(rail_chunks, xf.origin, plat_box, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.55, 0.0)))
		else:
			_add_chunked_collider(rail_chunks, xf.origin, track_box, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.11, 0.0)))
	_emit_multimesh_group($EnvironmentBatches, "RailsMultiMesh", rail_groups, false, 195.0, {}, MACRO_CHUNK_SIZE)
	_finalize_chunked_colliders($EnvironmentBatches, "RailColliders", rail_chunks)

	# 4. Fences (301, cast_shadow OFF, bullet-transparent layer 16) & Compound Walls (174, solid layer 1|16)
	var fence_groups: Dictionary = {}
	var chainlink_chunks: Dictionary = {}
	var wall_chunks: Dictionary = {}
	var fence_box := BoxShape3D.new()
	fence_box.size = Vector3(4.0, 2.5, 0.22)
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(4.0, 3.5, 0.34)

	for entry in _map_data.get("fences", []):
		var g: String = str(entry["glb"])
		var xf: Transform3D = _make_item_xform(entry)
		fence_groups[g] = fence_groups.get(g, [])
		(fence_groups[g] as Array).append(xf)
		_add_chunked_collider(chainlink_chunks, xf.origin, fence_box, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.25, 0.0)))

	var cwall_groups: Dictionary = {}
	for entry in _map_data.get("compound_walls", []):
		var g: String = str(entry["glb"])
		var xf: Transform3D = _make_item_xform(entry)
		cwall_groups[g] = cwall_groups.get(g, [])
		(cwall_groups[g] as Array).append(xf)
		_add_chunked_collider(wall_chunks, xf.origin, wall_box, xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.75, 0.0)))

	_emit_multimesh_group($EnvironmentBatches, "FencesMultiMesh", fence_groups, false, 145.0, {}, WORLD_CHUNK_SIZE)
	_emit_multimesh_group($EnvironmentBatches, "CompoundWallsMultiMesh", cwall_groups, true, 195.0, {}, MACRO_CHUNK_SIZE)
	_finalize_chunked_colliders($EnvironmentBatches, "ChainlinkFenceColliders", chainlink_chunks, 16)
	_finalize_chunked_colliders($EnvironmentBatches, "CompoundWallColliders", wall_chunks, 1 | 16)

	# 5. Props (159, cast_shadow OFF) & Vehicles (38, cast_shadow ON) with AABB cover colliders
	_batch_cover_group("PropsMultiMesh", "PropColliders", _map_data.get("props", []), false, 145.0, {}, WORLD_CHUNK_SIZE)
	_batch_cover_group("VehiclesMultiMesh", "VehicleColliders", _map_data.get("vehicles", []), true, 145.0, {}, MACRO_CHUNK_SIZE)


func _batch_cover_group(mm_name: String, col_name: String, entries: Array, cast_shadow: bool, vis_range: float = 0.0, per_glb_vis: Dictionary = {}, chunk_sz: float = WORLD_CHUNK_SIZE) -> void:
	var groups: Dictionary = {}
	var collider_chunks: Dictionary = {}
	var shape_cache: Dictionary = {}

	for entry in entries:
		var g: String = str(entry["glb"])
		var xf: Transform3D = _make_item_xform(entry)
		groups[g] = groups.get(g, [])
		(groups[g] as Array).append(xf)
		if g == "prop_concrete_rubble_pile.glb":
			continue

		if not shape_cache.has(g):
			if g == "prop_concrete_utility_pole.glb":
				var pole_bs := BoxShape3D.new()
				pole_bs.size = Vector3(0.34, 6.0, 0.34)
				shape_cache[g] = [{"shape": pole_bs, "center": Vector3(0.0, 3.0, 0.0)}]
			else:
				# V19 Mobile Jolt Physics Optimization: use fast primitive AABB BoxShape3D for props & vehicles
				# (eliminates ~700,000 ConcavePolygonShape3D collision triangles while keeping TRIMESH_ARCH for doorways/windows)
				var info_ab: Dictionary = _get_glb_info(g, false)
				var ab_fb: AABB = info_ab["aabb"]
				var bs_fb := BoxShape3D.new()
				bs_fb.size = Vector3(maxf(0.30, ab_fb.size.x * 0.94), maxf(0.35, ab_fb.size.y * 0.94), maxf(0.30, ab_fb.size.z * 0.94))
				shape_cache[g] = [{"shape": bs_fb, "center": ab_fb.get_center()}]

		for scfg in (shape_cache[g] as Array):
			if scfg.has("xform"):
				_add_chunked_collider(collider_chunks, xf.origin, scfg["shape"], xf * (scfg["xform"] as Transform3D))
			else:
				_add_chunked_collider(collider_chunks, xf.origin, scfg["shape"], xf * Transform3D(Basis.IDENTITY, scfg["center"] as Vector3))

	_emit_multimesh_group($EnvironmentBatches, mm_name, groups, cast_shadow, vis_range, per_glb_vis, chunk_sz)
	_finalize_chunked_colliders($EnvironmentBatches, col_name, collider_chunks)


# ---------------------------------------------------------------------------
# 26 BUILDINGS, PLINTHS, 96 INDOOR CONTAINERS & 144 LOOSE LOOT
# ---------------------------------------------------------------------------

func _build_26_buildings_and_loot() -> void:
	var cat_map: Dictionary = {}
	for b in _map_data.get("buildings_catalog", []):
		cat_map[str(b["id"])] = b

	var arch_groups: Dictionary = {}
	var indoor_prop_entries: Array = []

	var arch_chunks: Dictionary = {}
	var guardrail_chunks: Dictionary = {}
	var solid_box_cache: Dictionary = {}
	var solid_occ_cache: Dictionary = {}
	var multi_box_cache: Dictionary = {}
	var occluders_root := Node3D.new()
	occluders_root.name = "OccludersRoot"
	$BuildingsRoot.add_child(occluders_root)

	var plinths_xforms: Array = []
	var plinth_chunks: Dictionary = {}
	var ramp_chunks: Dictionary = {}

	var doors_root := Node3D.new()
	doors_root.name = "Doors"
	$BuildingsRoot.add_child(doors_root)

	var containers_root := Node3D.new()
	containers_root.name = "IndoorContainers"
	$LootRoot.add_child(containers_root)

	var loose_root := Node3D.new()
	loose_root.name = "IndoorLooseLoot"
	$LootRoot.add_child(loose_root)

	var ramp_count: int = 0
	var door_count: int = 0
	var door_check_entries: Array = []

	for bp in _map_data.get("building_placements", []):
		var bid: String = str(bp["building_id"])
		if not cat_map.has(bid):
			continue
		var tpl: Dictionary = cat_map[bid]
		var b_pos: Array = bp["pos"]
		var by: float = float(b_pos[1])
		var b_rot: float = float(bp.get("rot", 0.0))
		var b_xf := Transform3D(Basis(Vector3.UP, deg_to_rad(b_rot)), Vector3(float(b_pos[0]), by, float(b_pos[2])))
		var zone_id: String = POI_TO_ZONE.get(str(bp.get("poi", "")), str(tpl.get("zone", "outskirts")))
		var b_center: Vector3 = b_xf.origin

		# Plinth foundation (never protrude above ground slab / door threshold)
		var pl: Dictionary = bp.get("plinth", {})
		if not pl.is_empty():
			var pw: float = float(pl.get("w", 8.0))
			var pd: float = float(pl.get("d", 8.0))
			var ph: float = float(pl.get("height", 2.0))
			var ptop: float = minf(float(pl.get("top_y", by - 0.24)), by - 0.02)
			var pcx: float = float(pl.get("cx", b_pos[0]))
			var pcz: float = float(pl.get("cz", b_pos[2]))
			b_center = Vector3(pcx, by, pcz)
			var p_center := Vector3(pcx, ptop - ph * 0.5, pcz)
			plinths_xforms.append(Transform3D(Basis.from_scale(Vector3(pw, ph, pd)), p_center))
			var pbox := BoxShape3D.new()
			pbox.size = Vector3(pw, ph, pd)
			_add_chunked_collider(plinth_chunks, p_center, pbox, Transform3D(Basis.IDENTITY, p_center))

		var arch_mods: Array = tpl.get("architecture_modules", [])

		# Architecture modules (trimesh for doorways/stairs, box colliders for solid/window walls, SabronisDoor for leaves)
		for m_entry in arch_mods:
			var g: String = str(m_entry["glb"])
			var m_xf: Transform3D = b_xf * _make_item_xform(m_entry)

			if g == "arch_industrial_door_leaf.glb":
				var door_xf: Transform3D = _compute_door_closed_xform(b_xf, m_entry, arch_mods, m_xf)
				var door := SabronisDoor.new()
				door.name = "Door_%d" % door_count
				door.transform = door_xf
				door.setup(b_center)
				doors_root.add_child(door)
				door_count += 1
				continue

			arch_groups[g] = arch_groups.get(g, [])
			(arch_groups[g] as Array).append(m_xf)

			if g == "arch_res_staircase.glb":
				_add_staircase_ramp_colliders(arch_chunks, m_xf)
			elif g in TRIMESH_ARCH:
				var info: Dictionary = _get_glb_info(g, true)
				for tm in (info["trimeshes"] as Array):
					_add_chunked_collider(arch_chunks, m_xf.origin, tm["shape"], m_xf * (tm["local_xform"] as Transform3D))
			elif SOLID_BOX_ARCH.has(g):
				if not solid_box_cache.has(g):
					var spec: Array = SOLID_BOX_ARCH[g]
					var bs := BoxShape3D.new()
					bs.size = spec[0]
					solid_box_cache[g] = {"shape": bs, "offset": spec[1]}
					var sz_v: Vector3 = spec[0]
					if maxf(sz_v.x, sz_v.z) >= 2.6 and sz_v.y >= 2.2:
						var bocc := BoxOccluder3D.new()
						bocc.size = Vector3(maxf(0.15, sz_v.x - 0.14), maxf(0.5, sz_v.y - 0.14), maxf(0.15, sz_v.z - 0.14))
						solid_occ_cache[g] = {"occ": bocc, "offset": spec[1]}
				var sdata: Dictionary = solid_box_cache[g]
				var wall_xf: Transform3D = m_xf * Transform3D(Basis.IDENTITY, sdata["offset"] as Vector3)
				_add_chunked_collider(arch_chunks, m_xf.origin, sdata["shape"], wall_xf)
				if solid_occ_cache.has(g):
					var odata: Dictionary = solid_occ_cache[g]
					var oi := OccluderInstance3D.new()
					oi.occluder = odata["occ"]
					oi.transform = wall_xf
					occluders_root.add_child(oi)
			elif MULTI_BOX_ARCH.has(g):
				if not multi_box_cache.has(g):
					var box_specs: Array = []
					for sp in (MULTI_BOX_ARCH[g] as Array):
						var mb := BoxShape3D.new()
						mb.size = sp[0]
						box_specs.append({"shape": mb, "offset": sp[1]})
					multi_box_cache[g] = box_specs
				for bspec in (multi_box_cache[g] as Array):
					_add_chunked_collider(arch_chunks, m_xf.origin, bspec["shape"], m_xf * Transform3D(Basis.IDENTITY, bspec["offset"] as Vector3))
				if g == "arch_steel_catwalk.glb":
					var rail_box := BoxShape3D.new()
					rail_box.size = Vector3(4.0, 1.0, 0.08)
					_add_chunked_collider(guardrail_chunks, m_xf.origin, rail_box, m_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.65, -0.96)))
					_add_chunked_collider(guardrail_chunks, m_xf.origin, rail_box, m_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.65, 0.96)))
			else:
				var info: Dictionary = _get_glb_info(g, true)
				for tm in (info["trimeshes"] as Array):
					_add_chunked_collider(arch_chunks, m_xf.origin, tm["shape"], m_xf * (tm["local_xform"] as Transform3D))

			if g in DOORWAY_RAMP_ARCH and int(m_entry.get("floor", 0)) == 0 and float(m_entry["pos"][1]) < 0.5:
				if _maybe_add_doorway_ramp(ramp_chunks, m_xf, by, b_center):
					ramp_count += 1
				if DEBUG_DOOR_CHECK and g != "arch_comm_storefront.glb":
					door_check_entries.append({"glb": g, "xform": m_xf, "by": by})

		# Indoor furniture/cover props transformed into world space
		for pr_entry in tpl.get("props", []):
			var w_xf: Transform3D = b_xf * _make_item_xform(pr_entry)
			var w_rot: float = b_rot + float(pr_entry.get("rot", 0.0))
			indoor_prop_entries.append({
				"glb": pr_entry["glb"],
				"pos": [w_xf.origin.x, w_xf.origin.y, w_xf.origin.z],
				"rot": w_rot
			})

		# Indoor containers
		for c_entry in tpl.get("containers", []):
			var c_glb: String = str(c_entry["glb"])
			var cid: String = c_glb.get_basename()
			var c_xf: Transform3D = b_xf * _make_item_xform(c_entry)
			var cont := SabronisLootContainer.new()
			cont.container_id = cid
			cont.display_name = str(c_entry.get("label", cid.replace("_", " ").capitalize()))
			cont.initial_items = DataManager.roll_container_loot(cid, zone_id) if DataManager else []
			cont.show_label = false
			cont.mesh_visibility_range = 32.0
			cont.disable_shadow = true
			cont.transform = c_xf
			containers_root.add_child(cont)
			_indoor_loot_spots.append(cont.global_position)

		# Indoor loose loot pickups (randomized per raid)
		for l_entry in tpl.get("loot", []):
			if _raid_rng.randf() > 0.85:
				continue
			var l_glb: String = str(l_entry["glb"])
			var item_id: String = l_glb.get_file().get_basename()
			if _raid_rng.randf() < 0.35:
				item_id = LOOSE_LOOT_FALLBACK_POOL[_raid_rng.randi_range(0, LOOSE_LOOT_FALLBACK_POOL.size() - 1)]
			if ItemCatalog.get_item(item_id) == null:
				push_warning("NovigradMap: Unknown loose loot item_id '%s' from %s" % [item_id, l_glb])
				continue
			var l_xf: Transform3D = b_xf * _make_item_xform(l_entry)
			var loot := SabronisLootObject.new()
			loot.item_id = item_id
			loot.quantity = 1
			loot.show_label = false
			loot.mesh_visibility_range = 18.0
			loot.disable_shadow = true
			loot.transform = l_xf
			loose_root.add_child(loot)

	_emit_multimesh_group($BuildingsRoot, "BuildingsArchMultiMesh", arch_groups, true, 195.0, {
		"arch_concrete_pillar.glb": 65.0,
		"arch_res_staircase.glb": 72.0,
		"arch_res_balcony.glb": 85.0
	}, MACRO_CHUNK_SIZE)
	_finalize_chunked_colliders($BuildingsRoot, "BuildingArchColliders", arch_chunks)
	_finalize_chunked_colliders($BuildingsRoot, "CatwalkGuardrailColliders", guardrail_chunks, 16)
	_batch_cover_group("IndoorPropsMultiMesh", "IndoorPropColliders", indoor_prop_entries, false, 95.0, {}, WORLD_CHUNK_SIZE)

	print("[NovigradMap] Doors spawned: %d, Doorway ramps created: %d" % [door_count, ramp_count])
	if DEBUG_DOOR_CHECK and not door_check_entries.is_empty():
		call_deferred("_run_debug_door_check", door_check_entries)

	# Chunked Plinth MultiMesh (so distant building foundations cull cleanly)
	if not plinths_xforms.is_empty():
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(1.0, 1.0, 1.0)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.32, 0.34, 0.35)
		pmat.roughness = 0.94
		pmat.metallic = 0.0
		pmat.metallic_specular = 0.06
		pmesh.material = pmat

		var p_chunked: Dictionary = {}
		for pxf_var in plinths_xforms:
			var pxf: Transform3D = pxf_var as Transform3D
			var ck: Vector2i = _chunk_key_for_pos(pxf.origin)
			if not p_chunked.has(ck):
				p_chunked[ck] = []
			(p_chunked[ck] as Array).append(pxf)

		var p_folder := Node3D.new()
		p_folder.name = "BuildingPlinthsMultiMesh"
		$BuildingsRoot.add_child(p_folder)
		for ck in p_chunked.keys():
			var c_list: Array = p_chunked[ck]
			var avg := Vector3.ZERO
			for pxf_var in c_list:
				avg += (pxf_var as Transform3D).origin
			avg /= float(c_list.size())
			var inv_p := Transform3D(Basis.IDENTITY, -avg)
			var pmm := MultiMesh.new()
			pmm.transform_format = MultiMesh.TRANSFORM_3D
			pmm.mesh = pmesh
			pmm.instance_count = c_list.size()
			for i in range(c_list.size()):
				pmm.set_instance_transform(i, inv_p * (c_list[i] as Transform3D))
			var pmmi := MultiMeshInstance3D.new()
			pmmi.name = "PlinthChunk_%d_%d" % [(ck as Vector2i).x, (ck as Vector2i).y]
			pmmi.position = avg
			pmmi.multimesh = pmm
			pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pmmi.set_meta("_sab_vis_tier", "macro")
			pmmi.visibility_range_end = 195.0
			p_folder.add_child(pmmi)

		_finalize_chunked_colliders($BuildingsRoot, "BuildingPlinthColliders", plinth_chunks)
	if not ramp_chunks.is_empty():
		_finalize_chunked_colliders($BuildingsRoot, "DoorwayRampColliders", ramp_chunks, 16)


func _compute_door_closed_xform(b_xf: Transform3D, leaf_entry: Dictionary, arch_mods: Array, fallback_xf: Transform3D) -> Transform3D:
	var lpos: Array = leaf_entry["pos"]
	var lx: float = float(lpos[0])
	var ly: float = float(lpos[1])
	var lz: float = float(lpos[2])
	var best_dist: float = 3.0
	var closed_rad: float = NAN
	for other in arch_mods:
		if str(other.get("glb", "")) != "arch_factory_gate_bay.glb":
			continue
		var gpos: Array = other["pos"]
		var dx: float = float(gpos[0]) - lx
		var dz: float = float(gpos[2]) - lz
		var d: float = sqrt(dx * dx + dz * dz)
		if d > 0.2 and d < best_dist:
			best_dist = d
			closed_rad = atan2(-dz, dx)
	if is_nan(closed_rad):
		return fallback_xf
	return b_xf * Transform3D(Basis(Vector3.UP, closed_rad), Vector3(lx, ly, lz))


func _add_staircase_ramp_colliders(arch_chunks: Dictionary, m_xf: Transform3D) -> void:
	# Smooth U-turn ramp colliders replacing jagged 90-degree trimesh steps of arch_res_staircase.glb
	# Local staircase geometry: Bottom Entry (-X,+Z Y=0.24) -> Mid-Landing (-Z Y=1.75) -> Top Exit (+X,+Z Y=3.74)
	_add_ramp_box(arch_chunks, m_xf, Vector3(-1.02, 0.24, 1.96), Vector3(-1.02, 1.75, -0.44), 1.92, 0.24)

	var mid_box := BoxShape3D.new()
	mid_box.size = Vector3(4.00, 0.24, 1.58)
	var mid_xf := m_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.63, -1.21))
	_add_chunked_collider(arch_chunks, mid_xf.origin, mid_box, mid_xf)

	_add_ramp_box(arch_chunks, m_xf, Vector3(1.02, 1.75, -0.47), Vector3(1.02, 3.75, 1.65), 1.92, 0.24)

	var exit_box := BoxShape3D.new()
	exit_box.size = Vector3(1.92, 0.24, 0.37)
	var exit_xf := m_xf * Transform3D(Basis.IDENTITY, Vector3(1.02, 3.63, 1.835))
	_add_chunked_collider(arch_chunks, exit_xf.origin, exit_box, exit_xf)


func _add_ramp_box(arch_chunks: Dictionary, m_xf: Transform3D, p0: Vector3, p1: Vector3, width: float, thickness: float) -> void:
	var vec: Vector3 = p1 - p0
	var ramp_len: float = vec.length()
	if ramp_len < 0.05:
		return
	var ramp_dir: Vector3 = vec / ramp_len
	var right_axis: Vector3 = Vector3.UP.cross(ramp_dir).normalized()
	var up_axis: Vector3 = ramp_dir.cross(right_axis).normalized()
	var ramp_basis := Basis(right_axis, up_axis, ramp_dir)
	var ramp_center: Vector3 = (p0 + p1) * 0.5 - up_axis * (thickness * 0.5)
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(width, thickness, ramp_len)
	var world_xf: Transform3D = m_xf * Transform3D(ramp_basis, ramp_center)
	_add_chunked_collider(arch_chunks, world_xf.origin, ramp_box, world_xf)


func _maybe_add_doorway_ramp(plinth_chunks: Dictionary, m_xf: Transform3D, by: float, b_center: Vector3) -> bool:
	var fwd_z := Vector3(m_xf.basis.z.x, 0.0, m_xf.basis.z.z)
	if fwd_z.length_squared() < 0.001:
		return false
	fwd_z = fwd_z.normalized()

	var p_pos: Vector3 = m_xf.origin + fwd_z * 1.2
	var p_neg: Vector3 = m_xf.origin - fwd_z * 1.2
	var c_2d := Vector2(b_center.x, b_center.z)
	var d_pos: float = Vector2(p_pos.x, p_pos.z).distance_to(c_2d)
	var d_neg: float = Vector2(p_neg.x, p_neg.z).distance_to(c_2d)
	var outer_dir: Vector3 = fwd_z if d_pos >= d_neg else -fwd_z
	var outer_probe: Vector3 = m_xf.origin + outer_dir * 1.2

	var slab_top: float = by + 0.26
	var h_outer: float = _sample_terrain_height(outer_probe.x, outer_probe.z)
	var delta_h: float = slab_top - h_outer
	if delta_h <= 0.25:
		return false

	var run: float = clampf(delta_h / tan(deg_to_rad(22.0)), 1.4, 4.2)
	var p_top := Vector3(m_xf.origin.x, slab_top, m_xf.origin.z) + outer_dir * 0.15
	var p_bot_xz := Vector3(m_xf.origin.x, 0.0, m_xf.origin.z) + outer_dir * (0.15 + run)
	var h_end: float = _sample_terrain_height(p_bot_xz.x, p_bot_xz.z) - 0.04
	var p_bot := Vector3(p_bot_xz.x, h_end, p_bot_xz.z)
	var ramp_vec: Vector3 = p_bot - p_top
	var ramp_len: float = ramp_vec.length()
	if ramp_len < 0.5:
		return false

	var ramp_dir: Vector3 = ramp_vec / ramp_len
	var right_axis: Vector3 = Vector3.UP.cross(ramp_dir).normalized()
	var up_axis: Vector3 = ramp_dir.cross(right_axis).normalized()
	var ramp_basis := Basis(right_axis, up_axis, ramp_dir)
	var ramp_center: Vector3 = (p_top + p_bot) * 0.5 - up_axis * 0.08
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(1.6, 0.16, ramp_len)
	_add_chunked_collider(plinth_chunks, ramp_center, ramp_box, Transform3D(ramp_basis, ramp_center))
	return true


func _run_debug_door_check(entries: Array) -> void:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var clear_count: int = 0
	var total: int = entries.size()
	for entry in entries:
		var m_xf: Transform3D = entry["xform"] as Transform3D
		var by: float = float(entry["by"])
		var g: String = str(entry["glb"])
		var fwd := Vector3(m_xf.basis.z.x, 0.0, m_xf.basis.z.z).normalized()
		var blocked_msg: String = ""
		for h in [0.6, 1.2, 1.7]:
			var p_mid := Vector3(m_xf.origin.x, by + h, m_xf.origin.z)
			var p_from: Vector3 = p_mid - fwd * 1.0
			var p_to: Vector3 = p_mid + fwd * 1.0
			var q := PhysicsRayQueryParameters3D.create(p_from, p_to)
			q.collision_mask = 1 | 16
			var hit: Dictionary = space_state.intersect_ray(q)
			if not hit.is_empty():
				var col: Object = hit.get("collider")
				var cname: String = col.name if col is Node else str(col)
				blocked_msg = "h=%.1f hit=%s at %s" % [h, cname, str(hit.get("position"))]
				break
		if blocked_msg.is_empty():
			clear_count += 1
		else:
			print("[DoorCheck] BLOCKED %s at %s: %s" % [g, str(m_xf.origin), blocked_msg])
	print("[DoorCheck] clear %d/%d" % [clear_count, total])


func _build_outdoor_containers() -> void:
	var out_root := Node3D.new()
	out_root.name = "OutdoorContainers"
	$LootRoot.add_child(out_root)
	for entry in _map_data.get("outdoor_containers", []):
		var cid: String = str(entry["glb"]).get_basename()
		var cont := SabronisLootContainer.new()
		cont.container_id = cid
		cont.display_name = str(entry.get("label", cid))
		cont.initial_items = DataManager.roll_container_loot(cid, "outskirts") if DataManager else []
		cont.show_label = false
		cont.mesh_visibility_range = 34.0
		cont.disable_shadow = true
		cont.transform = _make_item_xform(entry)
		out_root.add_child(cont)


# ---------------------------------------------------------------------------
# EXTRACTIONS (3), ARENA-BREAKOUT OPPOSITE SPAWN & 25 NPCs
# ---------------------------------------------------------------------------

func _is_point_clear_of_buildings(wx: float, wz: float, margin: float = 1.5) -> bool:
	for bp in _map_data.get("building_placements", []):
		var aabb: Array = bp.get("world_aabb", [])
		if aabb.size() == 4:
			if wx >= float(aabb[0]) - margin and wx <= float(aabb[1]) + margin and wz >= float(aabb[2]) - margin and wz <= float(aabb[3]) + margin:
				return false
	return true


func _build_extractions_and_spawn_player() -> void:
	# 1. Pick 1 random safe player spawn from 8 Novigrad sectors
	var valid_spawns: Array = []
	for sp in PLAYER_SPAWN_POOL:
		var sx: float = float(sp["x"])
		var sz: float = float(sp["z"])
		if _point_in_poly(sx, sz) and _is_point_clear_of_buildings(sx, sz, 2.0):
			valid_spawns.append(sp)
	if valid_spawns.is_empty():
		valid_spawns.append(PLAYER_SPAWN_POOL[0])

	var chosen_sp: Dictionary = valid_spawns[_raid_rng.randi_range(0, valid_spawns.size() - 1)]
	var spawn_x: float = float(chosen_sp["x"])
	var spawn_z: float = float(chosen_sp["z"])
	var spawn_y: float = maxf(0.05, _sample_terrain_height(spawn_x, spawn_z)) + 0.15
	_player_spawn_pos = Vector3(spawn_x, spawn_y, spawn_z)

	if player:
		player.global_position = _player_spawn_pos
		var to_center := Vector2(-spawn_x, -spawn_z)
		var yaw: float = atan2(-to_center.x, -to_center.y)
		player.set_initial_look_yaw(yaw)

	# 2. Dynamically activate 2-3 extraction points >= 180m from player spawn
	var ext_root := Node3D.new()
	ext_root.name = "ExtractionZones"
	add_child(ext_root)
	_active_extractions.clear()

	var all_exts: Array = _map_data.get("extractions", [])
	var far_eids: Array[String] = []
	var dist_pairs: Array = []
	for entry in all_exts:
		var eid: String = str(entry["id"])
		var pos: Array = entry["pos"]
		var d2d: float = Vector2(float(pos[0]) - spawn_x, float(pos[2]) - spawn_z).length()
		dist_pairs.append({"id": eid, "dist": d2d})
		if d2d >= 180.0:
			far_eids.append(eid)

	if far_eids.size() < 2:
		dist_pairs.sort_custom(func(a, b): return float(a["dist"]) > float(b["dist"]))
		far_eids.clear()
		for i in range(mini(3, dist_pairs.size())):
			far_eids.append(str(dist_pairs[i]["id"]))

	# Shuffle far_eids and activate 2-3
	for i in range(far_eids.size() - 1, 0, -1):
		var j: int = _raid_rng.randi_range(0, i)
		var tmp: String = far_eids[i]
		far_eids[i] = far_eids[j]
		far_eids[j] = tmp

	var active_target_count: int = mini(far_eids.size(), _raid_rng.randi_range(2, 3))
	var active_set: Dictionary = {}
	for i in range(active_target_count):
		active_set[far_eids[i]] = true

	for entry in all_exts:
		var eid: String = str(entry["id"])
		var is_active: bool = active_set.has(eid)
		_active_extractions[eid] = is_active
		var pos: Array = entry["pos"]
		var ez := SabronisExtractionZone.new()
		ez.name = eid
		ez.zone_name = str(entry.get("name", eid))
		ez.landmark_glb = str(entry.get("glb", "ext_armored_van.glb"))
		ez.landmark_rot_deg = float(entry.get("rot", 0.0))
		ez.active_for_raid = is_active
		ez.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		ext_root.add_child(ez)


func _build_25_npcs() -> void:
	var npc_root := Node3D.new()
	npc_root.name = "NovigradNPCs"
	add_child(npc_root)
	_spawned_npcs.clear()

	# Build a pool of 36+ valid NavMesh spawn candidates (existing NPC spots + POI/road/courtyard spots)
	var candidate_pts: Array[Vector3] = []
	for entry in _map_data.get("npcs", []):
		var pos: Array = entry["pos"]
		candidate_pts.append(Vector3(float(pos[0]), float(pos[1]), float(pos[2])))

	var extra_spots := [
		Vector2(-132.0, -4.0), Vector2(-118.0, 4.0), Vector2(-96.0, -2.0), Vector2(-74.0, 2.0),
		Vector2(-46.0, -6.0), Vector2(-22.0, 12.0), Vector2(4.0, 16.0), Vector2(30.0, 14.0),
		Vector2(-24.0, -52.0), Vector2(22.0, -52.0), Vector2(56.0, -44.0), Vector2(88.0, -22.0),
		Vector2(118.0, -24.0), Vector2(146.0, -18.0), Vector2(96.0, 24.0), Vector2(132.0, 20.0),
		Vector2(150.0, 42.0), Vector2(72.0, 32.0)
	]
	for sp in extra_spots:
		if _point_in_poly(sp.x, sp.y):
			candidate_pts.append(Vector3(sp.x, _sample_terrain_height(sp.x, sp.y), sp.y))

	# Filter >= 35m away from player spawn
	var safe_pts: Array[Vector3] = []
	for pt in candidate_pts:
		if Vector2(pt.x - _player_spawn_pos.x, pt.z - _player_spawn_pos.z).length() >= 35.0:
			safe_pts.append(pt)
	if safe_pts.is_empty():
		safe_pts = candidate_pts

	# Shuffle candidate spawn points each raid
	for i in range(safe_pts.size() - 1, 0, -1):
		var j: int = _raid_rng.randi_range(0, i)
		var tmp: Vector3 = safe_pts[i]
		safe_pts[i] = safe_pts[j]
		safe_pts[j] = tmp

	var npc_entries: Array = _map_data.get("npcs", [])
	for idx in range(npc_entries.size()):
		var entry: Dictionary = npc_entries[idx]
		var arch: String = str(entry["glb"]).get_basename()
		if arch in ["npc_trader", "npc_civilian"]:
			arch = "npc_hostile"
		var chosen_pt: Vector3 = safe_pts[idx % safe_pts.size()]
		var nx: float = chosen_pt.x
		var nz: float = chosen_pt.z
		var ny: float = maxf(chosen_pt.y, _sample_terrain_height(nx, nz))

		var npc := NPC_SCENE.instantiate() as SabronisNPCAgent
		npc.archetype = arch
		npc.custom_display_name = str(entry.get("name", ""))
		npc.combat_active = true
		npc.start_patrolling = true
		npc.lazy_ragdoll = true
		npc.far_cull_distance = 100.0
		npc.show_status_label = false
		npc.bot_tier = SabronisNPCAgent.BotTier.SCAV
		# V23: ~30% of Scavs spawn as armored Elite Veterans (harder & tankier, not all bots)
		npc.is_elite = (idx % 3 == 0)
		npc.faction = "scav"
		npc.position = Vector3(nx, ny, nz)
		npc.rotation_degrees = Vector3(0.0, _raid_rng.randf_range(0.0, 360.0), 0.0)
		npc_root.add_child(npc)
		_spawned_npcs.append(npc)

	# Spawn exactly 3 Rival PMC Operators in 3 tactical Novigrad sectors
	var pmc_zones := [
		{"name": "PMC Vanguard-1", "pos": Vector2(-104.0, -6.0), "color": Color(0.88, 0.26, 0.16)},
		{"name": "PMC Ghost-2", "pos": Vector2(8.0, 10.0), "color": Color(0.18, 0.58, 0.88)},
		{"name": "PMC Viper-3", "pos": Vector2(108.0, -14.0), "color": Color(0.86, 0.68, 0.16)}
	]
	var pmc_sq_idx: int = 100
	for pmc_cfg in pmc_zones:
		pmc_sq_idx += 1
		var base_p: Vector2 = pmc_cfg["pos"] as Vector2
		var px: float = base_p.x
		var pz: float = base_p.y
		# Ensure safe distance from player spawn (>= 32m) and clear of solid building cores
		if Vector2(px - _player_spawn_pos.x, pz - _player_spawn_pos.z).length() < 32.0:
			for alt in safe_pts:
				if Vector2(alt.x - _player_spawn_pos.x, alt.z - _player_spawn_pos.z).length() >= 40.0:
					px = alt.x
					pz = alt.z
					break
		var py: float = _sample_terrain_height(px, pz) + 0.05
		var pmc := NPC_SCENE.instantiate() as SabronisNPCAgent
		pmc.archetype = "npc_pmc"
		pmc.bot_tier = SabronisNPCAgent.BotTier.PMC
		pmc.faction = "pmc"
		pmc.squad_id = pmc_sq_idx
		pmc.pmc_accent_color = pmc_cfg["color"] as Color
		pmc.custom_display_name = str(pmc_cfg["name"])
		pmc.combat_active = true
		pmc.start_patrolling = true
		pmc.lazy_ragdoll = true
		pmc.far_cull_distance = 165.0
		pmc.show_status_label = false
		pmc.position = Vector3(px, py, pz)
		pmc.rotation_degrees = Vector3(0.0, _raid_rng.randf_range(0.0, 360.0), 0.0)
		npc_root.add_child(pmc)
		if pmc.has_method("set_loot_waypoints") and not _indoor_loot_spots.is_empty():
			pmc.set_loot_waypoints(_indoor_loot_spots)
		_spawned_npcs.append(pmc)


func _register_cull_node(node: Node3D, max_dist: float) -> void:
	if not is_instance_valid(node):
		return
	var pos: Vector3 = node.global_position
	if node is GeometryInstance3D:
		var aabb: AABB = (node as GeometryInstance3D).get_aabb()
		if aabb.size.length_squared() > 0.01:
			pos = node.global_transform * aabb.get_center()
	_cull_nodes.append(node)
	_cull_positions.append(pos)
	_cull_max_dists.append(max_dist)


func _init_rust_perf_core() -> void:
	if ClassDB.class_exists(&"SabronisPerfCore"):
		_perf_core = ClassDB.instantiate(&"SabronisPerfCore")
	_cull_nodes.clear()
	_cull_positions.clear()
	_cull_max_dists.clear()
	for n in get_tree().get_nodes_in_group("sabronis_loose_loot"):
		if n is Node3D:
			_register_cull_node(n as Node3D, 26.0)
	for n in get_tree().get_nodes_in_group("sabronis_doors"):
		if n is Node3D:
			_register_cull_node(n as Node3D, 65.0)
	for n in get_tree().get_nodes_in_group("sabronis_loot_container"):
		if n is Node3D:
			_register_cull_node(n as Node3D, 45.0)
	var ext_root := get_node_or_null("ExtractionZones")
	if ext_root:
		for ez in ext_root.get_children():
			if ez is Node3D:
				_register_cull_node(ez as Node3D, 120.0)
	_setup_contact_blob_shadows()
	var env_batches := get_node_or_null("EnvironmentBatches")
	if env_batches:
		for ch in env_batches.get_children():
			if ch is MultiMeshInstance3D:
				var mmi := ch as MultiMeshInstance3D
				if mmi.visibility_range_end > 0.0 and mmi.visibility_range_end <= 150.0:
					_register_cull_node(mmi, clampf(mmi.visibility_range_end + 12.0, 55.0, 155.0))


func _process(delta: float) -> void:
	_blob_shadow_timer += delta
	if _blob_shadow_timer >= 0.066:
		_blob_shadow_timer = 0.0
		_update_contact_blob_shadows()
	if _perf_core == null:
		return
	_rust_batch_timer += delta
	if _rust_batch_timer < 0.15:
		return
	_rust_batch_timer = 0.0

	var cam: Camera3D = get_viewport().get_camera_3d()
	if not cam:
		return
	var cam_pos: Vector3 = cam.global_position
	var cam_fwd: Vector3 = -cam.global_transform.basis.z

	# 1. Batch Distance + Frustum Culling via Rust SabronisPerfCore (Zero-Copy)
	if not _cull_nodes.is_empty():
		var vis_bytes: PackedByteArray = _perf_core.call(
			"evaluate_visibility_batch", cam_pos, cam_fwd, _cull_positions, _cull_max_dists, 0.20
		)
		var cnt: int = mini(_cull_nodes.size(), vis_bytes.size())
		for i in range(cnt):
			var node := _cull_nodes[i]
			if is_instance_valid(node):
				var want_vis: bool = (vis_bytes[i] > 0)
				if node.visible != want_vis:
					node.visible = want_vis

	# 2. Batch AI Perception, Steering & Bot LOD via Rust SabronisPerfCore (Zero-Alloc Buffers)
	var n_bots: int = _spawned_npcs.size()
	if n_bots > 0:
		if _ai_pos_buf.size() != n_bots:
			_ai_pos_buf.resize(n_bots)
			_ai_fwd_buf.resize(n_bots)
			_ai_fac_buf.resize(n_bots)
			_ai_hp_buf.resize(n_bots)
			_ai_alive_buf.resize(n_bots)
			_ai_whisker_buf.resize(n_bots * 5)
			_hunt_tgt_buf.resize(n_bots)
			_hunt_lkp_buf.resize(n_bots)
			_hunt_mem_buf.resize(n_bots)
			_hunt_wn_buf.resize(n_bots)
			_hunt_stuck_buf.resize(n_bots)
			_hunt_sweep_buf.resize(n_bots)
			_chatter_relaxed_buf.resize(n_bots)
		for i in range(n_bots):
			var npc := _spawned_npcs[i]
			if is_instance_valid(npc):
				_ai_pos_buf[i] = npc.global_position
				_ai_fwd_buf[i] = -npc.global_transform.basis.z
				_ai_fac_buf[i] = 1 if npc.bot_tier == SabronisNPCAgent.BotTier.PMC else 0
				_ai_hp_buf[i] = clampf(npc.hp / maxf(1.0, npc.max_hp), 0.0, 1.0)
				_ai_alive_buf[i] = 1 if (npc.state != SabronisNPCAgent.AIState.DISABLED and npc.hp > 0.0) else 0
				var wd: PackedFloat32Array = npc.get_cached_whisker_dists() if npc.has_method("get_cached_whisker_dists") else PackedFloat32Array()
				var base_w: int = i * 5
				for w in range(5):
					_ai_whisker_buf[base_w + w] = wd[w] if w < wd.size() else 1.30
				_hunt_tgt_buf[i] = npc._current_move_target if npc._current_move_target != Vector3.ZERO else npc.global_position
				_hunt_lkp_buf[i] = npc._lkp if npc._lkp != Vector3.ZERO else npc._investigate_pos
				_hunt_mem_buf[i] = npc._memory_timer
				_hunt_wn_buf[i] = npc._last_wall_normal
				_hunt_stuck_buf[i] = npc._stuck_strike_count
				_hunt_sweep_buf[i] = npc._search_sweep_idx
				_chatter_relaxed_buf[i] = 1 if (npc.hp > 0.0 and npc.state in [SabronisNPCAgent.AIState.IDLE, SabronisNPCAgent.AIState.PATROL]) else 0
			else:
				_ai_alive_buf[i] = 0
				var base_w: int = i * 5
				for w in range(5):
					_ai_whisker_buf[base_w + w] = 1.30
		var ai_res: Dictionary = _perf_core.call(
			"step_ai_batch", _ai_pos_buf, _ai_fwd_buf, _ai_fac_buf, _ai_hp_buf, _ai_alive_buf, _ai_whisker_buf, cam_pos, 10.0, _ai_gunshots_buf
		)
		var lod_bytes: PackedByteArray = _perf_core.call(
			"evaluate_bot_lod_batch", cam_pos, _ai_pos_buf, _ai_alive_buf, 160.0
		)
		var t_idx: PackedInt32Array = ai_res.get("target_indices", PackedInt32Array())
		var s_dirs: PackedVector3Array = ai_res.get("steer_dirs", PackedVector3Array())
		var r_states: PackedInt32Array = ai_res.get("recommended_states", PackedInt32Array())
		var out_n: int = mini(n_bots, mini(t_idx.size(), mini(s_dirs.size(), r_states.size())))
		for i in range(out_n):
			var npc := _spawned_npcs[i]
			if is_instance_valid(npc) and npc.has_method("apply_rust_batch_hint"):
				var ti: int = t_idx[i]
				var hinted_node: Node3D = null
				if ti >= 0 and ti < n_bots and is_instance_valid(_spawned_npcs[ti]):
					hinted_node = _spawned_npcs[ti]
				var lt: int = lod_bytes[i] if i < lod_bytes.size() else 3
				npc.apply_rust_batch_hint(ti, s_dirs[i], r_states[i], lt, hinted_node)
		var hunt_res: Dictionary = _perf_core.call(
			"compute_tactical_hunt_and_nav_batch",
			_ai_pos_buf, _ai_fwd_buf, _hunt_tgt_buf, _hunt_lkp_buf, _hunt_mem_buf,
			_ai_whisker_buf, _hunt_wn_buf, _hunt_stuck_buf, _ai_fac_buf, _hunt_sweep_buf
		)
		var h_steers: PackedVector3Array = hunt_res.get("steer_dirs", PackedVector3Array())
		var h_sweeps: PackedVector3Array = hunt_res.get("search_points", PackedVector3Array())
		var h_keep: PackedByteArray = hunt_res.get("should_keep_hunting", PackedByteArray())
		var h_n: int = mini(n_bots, mini(h_steers.size(), mini(h_sweeps.size(), h_keep.size())))
		for i in range(h_n):
			var npc := _spawned_npcs[i]
			if is_instance_valid(npc) and npc.has_method("apply_rust_hunt_nav_hint"):
				npc.apply_rust_hunt_nav_hint(h_steers[i], h_sweeps[i], h_keep[i] > 0)
		# 3. Rust-Accelerated Spatial 2-Way Scav Chatter Pair Scheduler (every 14-18s, cooldown 20s)
		_chatter_pair_timer -= 0.15
		if _chatter_pair_timer <= 0.0 and SabronisAudio and SabronisAudio.has_method("pick_chat_pair"):
			_chatter_pair_timer = randf_range(14.0, 20.0)
			var pair_idx: PackedInt32Array = _perf_core.call(
				"find_chatter_pair_batch", _ai_pos_buf, _ai_fac_buf, _chatter_relaxed_buf, cam_pos, 0, 12.0, 35.0
			)
			if pair_idx.size() >= 2 and pair_idx[0] >= 0 and pair_idx[1] >= 0:
				var bot_a := _spawned_npcs[pair_idx[0]]
				var bot_b := _spawned_npcs[pair_idx[1]]
				if is_instance_valid(bot_a) and is_instance_valid(bot_b) and bot_a.has_method("start_chatter_pair"):
					var pair_data: Dictionary = SabronisAudio.pick_chat_pair()
					if not pair_data.is_empty():
						bot_a.start_chatter_pair(pair_data, bot_b)


func _setup_contact_blob_shadows() -> void:
	if _blob_shadow_mm and is_instance_valid(_blob_shadow_mm):
		return
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var dx: float = (float(x) - 31.5) / 31.5
			var dy: float = (float(y) - 31.5) / 31.5
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(1.0 - smoothstep(0.18, 0.98, r), 0.0, 1.0) * 0.48
			img.set_pixel(x, y, Color(0.02, 0.03, 0.04, a))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var qm := QuadMesh.new()
	qm.size = Vector2(1.25, 1.25)
	qm.orientation = PlaneMesh.FACE_Y
	qm.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = 40
	mm.visible_instance_count = 0

	_blob_shadow_mm = MultiMeshInstance3D.new()
	_blob_shadow_mm.name = "ContactBlobShadowsMM"
	_blob_shadow_mm.multimesh = mm
	_blob_shadow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blob_shadow_mm.visibility_range_end = 52.0
	add_child(_blob_shadow_mm)


func _update_contact_blob_shadows() -> void:
	if not _blob_shadow_mm or not is_instance_valid(_blob_shadow_mm):
		return
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	var want_blob: bool = true
	if s_mgr:
		want_blob = bool(s_mgr.get("contact_shadows_enabled")) and not bool(s_mgr.get("shadows_enabled"))
	if not want_blob:
		if _blob_shadow_mm.visible:
			_blob_shadow_mm.visible = false
		return
	if not _blob_shadow_mm.visible:
		_blob_shadow_mm.visible = true
	var mm: MultiMesh = _blob_shadow_mm.multimesh
	if not mm:
		return
	var idx: int = 0
	var max_n: int = mm.instance_count
	for npc in get_tree().get_nodes_in_group("npc_agents"):
		if idx >= max_n:
			break
		if npc is Node3D and is_instance_valid(npc):
			var n3 := npc as Node3D
			var mh: Node3D = n3.get("model_holder") as Node3D
			if mh and mh.visible:
				var p: Vector3 = n3.global_position
				mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + 0.035, p.z)))
				idx += 1
	mm.visible_instance_count = idx
