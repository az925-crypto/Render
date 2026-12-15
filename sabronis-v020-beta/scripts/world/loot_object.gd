extends StaticBody3D
class_name SabronisLootObject

## World-placed or dropped loot .glb interactable via InteractionRay.

@export var item_id: String = "loot_elec_circuit_board"
@export var quantity: int = 1
@export var show_label: bool = false
@export var mesh_visibility_range: float = 45.0
@export var disable_shadow: bool = false

var _model_node: Node3D
var _col_shape: CollisionShape3D
static var _packed_cache: Dictionary = {}
static var _aabb_cache: Dictionary = {}


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("sabronis_loose_loot")
	# Layer 2 so player capsule (layer 1) doesn't trip on floor loot while LootShapeCast (mask 2) hits it
	collision_layer = 2
	collision_mask = 0
	_build_visual_and_collision()


func _build_visual_and_collision() -> void:
	for child in get_children():
		child.queue_free()

	var item: ItemData = ItemCatalog.get_item(item_id)
	var aabb := AABB(Vector3(-0.14, 0.0, -0.14), Vector3(0.28, 0.24, 0.28))

	if item and not item.model_path.is_empty():
		var packed: PackedScene = _packed_cache.get(item.model_path, null) as PackedScene
		if packed == null and ResourceLoader.exists(item.model_path):
			packed = load(item.model_path) as PackedScene
			if packed:
				_packed_cache[item.model_path] = packed
		if packed:
			_model_node = packed.instantiate()
			add_child(_model_node)
			SabronisMeshOptimizer.optimize_static_prop(_model_node, "loot:" + item_id, mesh_visibility_range, not disable_shadow)
			if _aabb_cache.has(item_id):
				aabb = _aabb_cache[item_id] as AABB
			else:
				var computed := _compute_aabb(_model_node)
				if computed.size.length() > 0.01:
					aabb = computed
				_aabb_cache[item_id] = aabb

	_col_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = maxf(0.45, aabb.size.length() * 0.5)
	_col_shape.shape = sphere
	_col_shape.position = aabb.get_center()
	add_child(_col_shape)


func get_interact_prompt() -> String:
	var item: ItemData = ItemCatalog.get_item(item_id)
	var title: String = item.display_name if item else item_id
	if quantity > 1:
		return "Ambil %s x%d" % [title, quantity]
	return "Ambil %s" % title


func get_interact_info() -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	var title: String = item.display_name if item else item_id
	return {
		"kind": "loot",
		"prompt": get_interact_prompt(),
		"display_name": title,
		"item_id": item_id,
		"quantity": quantity,
		"node": self
	}


func interact(_player: Node) -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	var title: String = item.display_name if item else item_id
	var added: int = InventoryManager.add_loot_to_player(item_id, quantity)
	if added >= quantity:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_loot_pickup", -2.0, 0.95, 1.05)
		queue_free()
		return {"ok": true, "message": "+%d %s" % [added, title]}
	elif added > 0:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_loot_pickup", -2.0, 0.95, 1.05)
		quantity -= added
		return {"ok": true, "message": "+%d %s (Tas penuh!)" % [added, title]}
	return {"ok": false, "message": "Tas / Rig penuh atau terlalu berat!"}


func _apply_render_cull(root: Node) -> void:
	if root is GeometryInstance3D:
		var gi := root as GeometryInstance3D
		if mesh_visibility_range > 0.0:
			gi.visibility_range_end = mesh_visibility_range
			gi.visibility_range_end_margin = 5.0
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if disable_shadow:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in root.get_children():
		_apply_render_cull(c)


func _compute_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var has_b: bool = false
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var cur: Node = pair[0]
		var rel_xf: Transform3D = pair[1]
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				var b: AABB = rel_xf * mi.mesh.get_aabb()
				out = b if not has_b else out.merge(b)
				has_b = true
		for c in cur.get_children():
			var child_xf: Transform3D = rel_xf * (c as Node3D).transform if c is Node3D else rel_xf
			stack.append([c, child_xf])
	return out
