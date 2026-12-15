extends Node3D
class_name SabronisBaseHideout

## Warm enclosed indoor Base Hideout bunker controller.
## Connects Player interactable stations (Trader, Stash, Gunsmith, Radio Deploy),
## seals the bunker ceiling & garage bays (ZERO sky/void leaks), adds warm tungsten
## lighting, and configures Viktor Kolesnikov behind the trader counter.

@onready var player: PlayerController = $Player
@onready var hud: TacticalHUD = $TacticalHUD
@onready var trader_npc: SabronisNPCAgent = $Stations/TraderStation/TraderNPC


func _ready() -> void:
	if GameState:
		GameState.session_mode = "base"
	if SabronisAudio:
		SabronisAudio.set_death_muffle(false)
	if player:
		player.safe_zone_mode = true
		player.sync_from_gamestate_loadout()
	if trader_npc:
		trader_npc.combat_active = false
		trader_npc.show_status_label = true
	_build_bunker_seal_and_lighting()
	var struct_root := get_node_or_null("Structure")
	if struct_root:
		SabronisMeshOptimizer.sanitize_materials_recursive(struct_root, "base_structure")
		var floor_tiles := struct_root.get_node_or_null("FloorTiles") as Node3D
		if floor_tiles:
			SabronisMeshOptimizer.disable_shadows_recursive(floor_tiles)
			_batch_static_meshes(floor_tiles, "MergedFloorTiles")
		for seal_group in ["BunkerCeilingRoot", "GarageDoorsRoot", "WindowShuttersRoot", "BunkerLampFixtures"]:
			var sg := struct_root.get_node_or_null(seal_group) as Node3D
			if sg:
				_batch_static_meshes(sg, "Merged_" + seal_group)
	var stations_root := get_node_or_null("Stations")
	if stations_root:
		SabronisMeshOptimizer.sanitize_materials_recursive(stations_root, "base_stations")
	if SabronisAudio:
		SabronisAudio.play_ambient("amb_novigrad_wind_loop", -26.0)
		SabronisAudio.play_lobby_bgm(1.2)
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if s_mgr:
		s_mgr.call("apply_to_current_scene", self)
		s_mgr.call_deferred("apply_to_current_scene")


func _build_bunker_seal_and_lighting() -> void:
	var struct_root := get_node_or_null("Structure") as Node3D
	if not struct_root:
		return

	# Remove any old floating Roof_1..4 truss fragments if still present
	for rname in ["Roof_1", "Roof_2", "Roof_3", "Roof_4"]:
		var old_r := struct_root.get_node_or_null(rname)
		if old_r:
			old_r.queue_free()

	# Shared bunker materials
	var mat_ceiling := StandardMaterial3D.new()
	mat_ceiling.albedo_color = Color("#1D2126")
	mat_ceiling.roughness = 0.92
	mat_ceiling.metallic = 0.12

	var mat_beam := StandardMaterial3D.new()
	mat_beam.albedo_color = Color("#24292F")
	mat_beam.roughness = 0.72
	mat_beam.metallic = 0.55

	var mat_shutter := StandardMaterial3D.new()
	mat_shutter.albedo_color = Color("#262B31")
	mat_shutter.roughness = 0.65
	mat_shutter.metallic = 0.58

	var mat_rib := StandardMaterial3D.new()
	mat_rib.albedo_color = Color("#1B1F24")
	mat_rib.roughness = 0.72
	mat_rib.metallic = 0.52

	var mat_backing := StandardMaterial3D.new()
	mat_backing.albedo_color = Color("#171A1F")
	mat_backing.roughness = 0.95
	mat_backing.metallic = 0.20

	var mat_hazard_yellow := StandardMaterial3D.new()
	mat_hazard_yellow.albedo_color = Color("#D9A426")
	mat_hazard_yellow.roughness = 0.55
	mat_hazard_yellow.metallic = 0.15

	var mat_hazard_black := StandardMaterial3D.new()
	mat_hazard_black.albedo_color = Color("#14171A")
	mat_hazard_black.roughness = 0.75

	var mat_lamp_glow := StandardMaterial3D.new()
	mat_lamp_glow.albedo_color = Color("#FFE3B3")
	mat_lamp_glow.emission_enabled = true
	mat_lamp_glow.emission = Color("#FFD699")
	mat_lamp_glow.emission_energy_multiplier = 2.4

	# 1. FULL SOLID CEILING SLAB + SEATED STEEL TRUSSES (ZERO floating, ZERO sky holes)
	var ceiling_root := Node3D.new()
	ceiling_root.name = "BunkerCeilingRoot"
	struct_root.add_child(ceiling_root)

	# Solid reinforced ceiling slab sitting flush on top of all 4 walls (wall height = 3.50m)
	_add_box_mesh(ceiling_root, "CeilingSlabSolid", Vector3(16.8, 0.36, 16.8), Vector3(0.0, 3.68, 0.0), mat_ceiling)

	# 4 full-span East-West steel I-beams seated flush on East/West wall tops & ceiling underside
	for bz in [-5.6, -1.85, 1.85, 5.6]:
		_add_box_mesh(ceiling_root, "TrussBeamEW", Vector3(16.0, 0.22, 0.26), Vector3(0.0, 3.39, bz), mat_beam)

	# 2 longitudinal North-South steel cross-beams connecting the trusses flush to the ceiling
	for bx in [-4.0, 4.0]:
		_add_box_mesh(ceiling_root, "TrussBeamNS", Vector3(0.22, 0.18, 16.0), Vector3(bx, 3.41, 0.0), mat_beam)

	# 2. CLOSED STEEL ROLLING SHUTTER GARAGE DOORS ON BOTH GATE BAYS (WS_1 & WS_2 at Z = +8.0)
	var garage_root := Node3D.new()
	garage_root.name = "GarageDoorsRoot"
	struct_root.add_child(garage_root)

	# Heavy solid rear steel backing wall behind both garage bays so ZERO gray void can ever show
	_add_box_mesh(garage_root, "GarageRearBacking", Vector3(8.4, 3.6, 0.24), Vector3(0.0, 1.80, 8.24), mat_backing)

	for side_idx in range(2):
		var gx: float = -2.0 if side_idx == 0 else 2.0
		var door_node := Node3D.new()
		door_node.name = "GarageDoor_Left" if side_idx == 0 else "GarageDoor_Right"
		door_node.position = Vector3(gx, 0.0, 8.0)
		garage_root.add_child(door_node)

		# Main closed steel shutter panel
		_add_box_mesh(door_node, "ShutterPanel", Vector3(3.72, 3.38, 0.16), Vector3(0.0, 1.69, 0.02), mat_shutter)
		# Heavy top header & side guide rails
		_add_box_mesh(door_node, "ShutterHeader", Vector3(3.86, 0.24, 0.24), Vector3(0.0, 3.38, -0.02), mat_rib)
		_add_box_mesh(door_node, "RailLeft", Vector3(0.14, 3.42, 0.22), Vector3(-1.86, 1.71, -0.02), mat_rib)
		_add_box_mesh(door_node, "RailRight", Vector3(0.14, 3.42, 0.22), Vector3(1.86, 1.71, -0.02), mat_rib)

		# 9 horizontal corrugated steel shutter slats
		for r in range(9):
			var ry: float = 0.48 + float(r) * 0.31
			_add_box_mesh(door_node, "Slat_%d" % r, Vector3(3.64, 0.05, 0.05), Vector3(0.0, ry, -0.07), mat_rib)

		# Yellow-black tactical hazard warning strip along the bottom of the shutter
		var strip_count: int = 12
		var seg_w: float = 3.60 / float(strip_count)
		for s in range(strip_count):
			var sx: float = -1.80 + seg_w * (float(s) + 0.5)
			var h_mat: StandardMaterial3D = mat_hazard_yellow if (s % 2 == 0) else mat_hazard_black
			_add_box_mesh(door_node, "Hazard_%d" % s, Vector3(seg_w - 0.005, 0.20, 0.04), Vector3(sx, 0.16, -0.075), h_mat)

		# Bottom heavy steel lock bar
		_add_box_mesh(door_node, "LockBar", Vector3(0.90, 0.06, 0.08), Vector3(0.0, 0.42, -0.10), mat_beam)

	# 3. SEAL EXTERIOR WINDOW BACKING PLATES (ZERO gray void through any bunker window)
	var shutters_root := Node3D.new()
	shutters_root.name = "WindowShuttersRoot"
	struct_root.add_child(shutters_root)
	_add_box_mesh(shutters_root, "NorthWindowSeal", Vector3(8.4, 3.55, 0.14), Vector3(0.0, 1.775, -8.22), mat_backing)
	_add_box_mesh(shutters_root, "WestWindowSeal", Vector3(0.14, 3.55, 8.4), Vector3(-8.22, 1.775, 0.0), mat_backing)
	_add_box_mesh(shutters_root, "EastWindowSeal", Vector3(0.14, 3.55, 8.4), Vector3(8.22, 1.775, 0.0), mat_backing)

	# 4. WARM ATMOSPHERIC TUNGSTEN BUNKER LIGHTING (#FFD699, shadow_enabled = false for Android)
	var light_specs := {
		"CeilingLight_Center": {"pos": Vector3(0.0, 3.22, 0.5), "energy": 2.25, "range": 14.5, "color": Color("#FFD699")},
		"CeilingLight_Trader": {"pos": Vector3(-4.6, 2.75, -4.4), "energy": 2.85, "range": 7.8, "color": Color("#FFD699")},
		"CeilingLight_Stash": {"pos": Vector3(4.6, 2.75, -4.8), "energy": 2.65, "range": 7.5, "color": Color("#FFD699")},
		"CeilingLight_Workshop": {"pos": Vector3(6.0, 2.60, -0.4), "energy": 2.80, "range": 7.2, "color": Color("#FFD699")},
		"CeilingLight_Radio": {"pos": Vector3(0.0, 2.55, -5.6), "energy": 2.55, "range": 7.0, "color": Color("#FFD699")}
	}
	var fixtures_root := Node3D.new()
	fixtures_root.name = "BunkerLampFixtures"
	struct_root.add_child(fixtures_root)

	for lname in light_specs.keys():
		var cfg: Dictionary = light_specs[lname] as Dictionary
		var lnode := get_node_or_null(lname) as OmniLight3D
		if lnode == null:
			lnode = OmniLight3D.new()
			lnode.name = lname
			add_child(lnode)
		lnode.position = cfg["pos"] as Vector3
		lnode.light_color = cfg["color"] as Color
		lnode.light_energy = float(cfg["energy"])
		lnode.omni_range = float(cfg["range"])
		lnode.omni_attenuation = 1.12
		lnode.shadow_enabled = false
		# V19 Mobile GLES3 Optimization: keep only 2 primary OmniLight3Ds active to avoid 7x per-pixel PBR shading
		lnode.visible = (lname in ["CeilingLight_Center", "CeilingLight_Workshop"])

		# Overhead industrial tungsten lamp fixture mounted flush under the ceiling
		var fpos: Vector3 = cfg["pos"] as Vector3
		_add_box_mesh(fixtures_root, lname + "_Housing", Vector3(1.15, 0.08, 0.22), Vector3(fpos.x, 3.44, fpos.z), mat_rib)
		_add_box_mesh(fixtures_root, lname + "_Bulb", Vector3(1.02, 0.04, 0.14), Vector3(fpos.x, 3.39, fpos.z), mat_lamp_glow)

	# Extra warm fill light near South Garage entrance so the steel shutters & generator glow warmly
	var south_light := get_node_or_null("CeilingLight_Garage") as OmniLight3D
	if south_light == null:
		south_light = OmniLight3D.new()
		south_light.name = "CeilingLight_Garage"
		add_child(south_light)
	south_light.position = Vector3(0.0, 3.10, 5.4)
	south_light.light_color = Color("#FFD699")
	south_light.light_energy = 1.95
	south_light.omni_range = 9.5
	south_light.omni_attenuation = 1.18
	south_light.shadow_enabled = false
	south_light.visible = false
	_add_box_mesh(fixtures_root, "CeilingLight_Garage_Housing", Vector3(1.25, 0.08, 0.22), Vector3(0.0, 3.44, 5.4), mat_rib)
	_add_box_mesh(fixtures_root, "CeilingLight_Garage_Bulb", Vector3(1.10, 0.04, 0.14), Vector3(0.0, 3.39, 5.4), mat_lamp_glow)


func _add_box_mesh(parent: Node3D, node_name: String, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _batch_static_meshes(root: Node3D, merged_name: String) -> void:
	if not root:
		return
	var mesh_nodes: Array[MeshInstance3D] = []
	var mat_order: Array[Material] = []
	var buckets: Dictionary = {} # int (mat instance_id or 0) -> {"mat": Material, "items": Array}
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var cur: Node = pair[0] as Node
		var p_xf: Transform3D = pair[1] as Transform3D
		var cur_xf: Transform3D = p_xf * (cur as Node3D).transform if (cur != root and cur is Node3D) else p_xf
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.visible and mi.skin == null and mi.mesh != null and mi.get_child_count() == 0:
				mesh_nodes.append(mi)
				for s_idx in range(mi.mesh.get_surface_count()):
					if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s_idx) != Mesh.PRIMITIVE_TRIANGLES:
						continue
					var mat: Material = mi.material_override
					if not mat:
						mat = mi.get_surface_override_material(s_idx)
					if not mat:
						mat = mi.mesh.surface_get_material(s_idx)
					var mkey: int = mat.get_instance_id() if mat else 0
					if not buckets.has(mkey):
						buckets[mkey] = {"mat": mat, "items": []}
						mat_order.append(mat)
					(buckets[mkey]["items"] as Array).append({"mesh": mi.mesh, "surf": s_idx, "xform": cur_xf})
		for ch in cur.get_children():
			stack.append([ch, cur_xf])

	if mesh_nodes.size() <= 1:
		return

	var out_mesh := ArrayMesh.new()
	for mat_ref in mat_order:
		var mkey: int = mat_ref.get_instance_id() if mat_ref else 0
		var b: Dictionary = buckets[mkey] as Dictionary
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it in (b["items"] as Array):
			st.append_from(it["mesh"] as Mesh, int(it["surf"]), it["xform"] as Transform3D)
		if b["mat"]:
			st.set_material(b["mat"] as Material)
		st.commit(out_mesh)

	if out_mesh.get_surface_count() == 0:
		return

	for mi in mesh_nodes:
		if mi.get_parent():
			mi.get_parent().remove_child(mi)
		mi.queue_free()

	var merged_mi := MeshInstance3D.new()
	merged_mi.name = merged_name
	merged_mi.mesh = out_mesh
	merged_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(merged_mi)
