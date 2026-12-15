extends Node3D
class_name SabronisNPCTestZone

## Spawns all 5 Phase-06 NPCs (Trader & Civilian in safe zone; Security, Patrol, Hostile
## in combat/ragdoll range with concrete cover & NavigationRegion3D) plus AI Passive/Combat
## toggle and Respawn controls.

const NPC_SCENE := preload("res://scenes/ai/npc_agent.tscn")

@export var default_combat_active: bool = false

var combat_active: bool = false
var _spawned_npcs: Array[SabronisNPCAgent] = []
var _npc_holder: Node3D


func _ready() -> void:
	combat_active = default_combat_active
	_build_navigation_floor()
	_build_tactical_cover()
	_npc_holder = Node3D.new()
	_npc_holder.name = "SpawnedNPCs"
	add_child(_npc_holder)
	respawn_all_npcs()


func _build_navigation_floor() -> void:
	var nav_region := NavigationRegion3D.new()
	nav_region.name = "RangeNavRegion"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.vertices = PackedVector3Array([
		Vector3(-16.0, 0.05, 13.0),
		Vector3(16.0, 0.05, 13.0),
		Vector3(16.0, 0.05, -58.0),
		Vector3(-16.0, 0.05, -58.0)
	])
	nav_mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)


func _build_tactical_cover() -> void:
	var cover_specs := [
		{"pos": Vector3(-7.5, 0.65, -14.5), "size": Vector3(2.8, 1.3, 0.55)},
		{"pos": Vector3(7.5, 0.65, -14.5), "size": Vector3(2.8, 1.3, 0.55)},
		{"pos": Vector3(-10.5, 0.9, -22.5), "size": Vector3(2.2, 1.8, 0.65)},
		{"pos": Vector3(10.5, 0.9, -22.5), "size": Vector3(2.2, 1.8, 0.65)}
	]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.25, 0.27)
	mat.roughness = 0.88

	for i in range(cover_specs.size()):
		var spec: Dictionary = cover_specs[i]
		var body := StaticBody3D.new()
		body.name = "CoverBlock_%d" % i
		body.position = spec["pos"]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec["size"]
		mi.mesh = bm
		mi.material_override = mat
		body.add_child(mi)
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = spec["size"]
		col.shape = bs
		body.add_child(col)
		add_child(body)


func respawn_all_npcs() -> void:
	for npc in _spawned_npcs:
		if is_instance_valid(npc):
			npc.queue_free()
	_spawned_npcs.clear()

	# Safe zone (Trader & Civilian near front-right)
	_spawn_npc("npc_trader", Vector3(4.5, 0.0, 4.5), Vector3(0.0, 0.0, 4.0))
	_spawn_npc("npc_civilian", Vector3(5.6, 0.0, 1.4), Vector3(0.0, 0.0, 4.0))

	# Combat & Ragdoll Test Zone downrange
	_spawn_npc("npc_security", Vector3(-7.8, 0.0, -18.5), Vector3(0.0, 0.0, 4.0))
	_spawn_npc("npc_patrol", Vector3(-1.5, 0.0, -21.5), Vector3(0.0, 0.0, 4.0))
	_spawn_npc("npc_hostile", Vector3(7.5, 0.0, -18.5), Vector3(0.0, 0.0, 4.0))


func _spawn_npc(arch: String, pos: Vector3, look_at_pt: Vector3) -> void:
	var npc := NPC_SCENE.instantiate() as SabronisNPCAgent
	npc.archetype = arch
	npc.combat_active = combat_active
	npc.position = pos
	var diff := look_at_pt - pos
	diff.y = 0.0
	if diff.length() > 0.05:
		npc.rotation.y = atan2(-diff.x, -diff.z)
	_npc_holder.add_child(npc)
	_spawned_npcs.append(npc)


func toggle_combat_mode() -> bool:
	combat_active = not combat_active
	for npc in _spawned_npcs:
		if is_instance_valid(npc):
			npc.combat_active = combat_active
	return combat_active
