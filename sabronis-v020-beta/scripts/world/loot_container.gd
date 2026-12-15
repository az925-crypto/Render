extends StaticBody3D
class_name SabronisLootContainer

## Animated container (.glb with Closed/Open clips) holding up to 8 loot slots.

const CONTAINER_MAX_SLOTS := 8

@export var container_id: String = "cont_supply_crate"
@export var display_name: String = "Supply Crate"
@export var initial_items: Array = [] # Array of [item_id, qty] or {"item_id", "quantity"}
@export var show_label: bool = false
@export var skip_visual_model: bool = false
@export var mesh_visibility_range: float = 0.0
@export var disable_shadow: bool = false

var is_open: bool = false
var loot_slots: Array[Dictionary] = []
var loot_grid: Dictionary = {}

var _model_node: Node3D
var _anim_player: AnimationPlayer
var _col_shape: CollisionShape3D
static var _packed_cache: Dictionary = {}
static var _aabb_cache: Dictionary = {}


func _ready() -> void:
	_init_loot_slots()
	if skip_visual_model:
		collision_layer = 0
		collision_mask = 0
		return
	add_to_group("interactable")
	collision_layer = 3
	collision_mask = 0
	_build_container()


func _init_loot_slots() -> void:
	loot_slots.clear()
	for _i in range(CONTAINER_MAX_SLOTS):
		loot_slots.append({})
	loot_grid = InventoryManager.make_grid("container", 6, 5)

	for entry in initial_items:
		var item_id: String = ""
		var qty: int = 1
		if entry is Array and entry.size() >= 2:
			item_id = str(entry[0])
			qty = int(entry[1])
		elif entry is Dictionary:
			item_id = str(entry.get("item_id", ""))
			qty = int(entry.get("quantity", 1))
		if not item_id.is_empty() and qty > 0:
			InventoryManager.add_item(item_id, qty, loot_slots, false)
			InventoryManager.add_item_to_grid(loot_grid, item_id, qty, false)


func _build_container() -> void:
	for child in get_children():
		child.queue_free()

	var path := "res://assets/props/containers/%s.glb" % container_id
	var aabb := AABB(Vector3(-0.4, 0.0, -0.35), Vector3(0.8, 0.65, 0.7))

	var packed: PackedScene = _packed_cache.get(container_id, null) as PackedScene
	if packed == null and ResourceLoader.exists(path):
		packed = load(path) as PackedScene
		if packed:
			_packed_cache[container_id] = packed
	if packed:
		_model_node = packed.instantiate()
		add_child(_model_node)
		_anim_player = _find_animation_player(_model_node)
		if _anim_player and _anim_player.has_animation("Closed"):
			var anim: Animation = _anim_player.get_animation("Closed")
			if anim:
				anim.loop_mode = Animation.LOOP_NONE
			_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			_anim_player.play("Closed")
			_anim_player.advance(0.0)
			_anim_player.stop()
			_anim_player.active = false
		if disable_shadow or mesh_visibility_range > 0.0:
			SabronisMeshOptimizer.set_render_limits_recursive(_model_node, mesh_visibility_range, disable_shadow)
		if _aabb_cache.has(container_id):
			aabb = _aabb_cache[container_id] as AABB
		else:
			var computed := _compute_aabb(_model_node)
			if computed.size.length() > 0.05:
				aabb = computed
			_aabb_cache[container_id] = aabb

	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(0.50, aabb.size.x + 0.08),
		maxf(0.50, aabb.size.y + 0.08),
		maxf(0.50, aabb.size.z + 0.08)
	)
	_col_shape.shape = box
	_col_shape.position = aabb.get_center()
	add_child(_col_shape)

	if show_label:
		var lbl := Label3D.new()
		lbl.text = display_name
		lbl.position = Vector3(0.0, maxf(0.75, aabb.position.y + aabb.size.y + 0.25), 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.pixel_size = 0.004
		lbl.font_size = 26
		lbl.outline_size = 5
		lbl.modulate = Color(0.82, 0.88, 0.78)
		lbl.visibility_range_end = 9.5
		add_child(lbl)


func get_interact_prompt() -> String:
	return "Periksa %s" % display_name if is_open else "Buka %s" % display_name


func get_interact_info() -> Dictionary:
	return {
		"kind": "container",
		"prompt": get_interact_prompt(),
		"display_name": display_name,
		"item_id": "",
		"quantity": 0,
		"node": self
	}


func interact(_player: Node) -> Dictionary:
	if SabronisAudio:
		SabronisAudio.play_sfx_3d("sfx_container_open", global_position, -2.0, 0.95, 1.05, 5.0, 120)
	if not is_open:
		is_open = true
		if _anim_player and _anim_player.has_animation("Open"):
			_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
			_anim_player.active = true
			var anim: Animation = _anim_player.get_animation("Open")
			if anim:
				anim.loop_mode = Animation.LOOP_NONE
			_anim_player.play("Open", 0.08)
			if not _anim_player.animation_finished.is_connected(_on_open_anim_finished):
				_anim_player.animation_finished.connect(_on_open_anim_finished, CONNECT_ONE_SHOT)
	return {"ok": true, "open_container": self}


func _on_open_anim_finished(_anim_name: StringName) -> void:
	if _anim_player and is_instance_valid(_anim_player):
		_anim_player.stop()
		_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_anim_player.active = false


func has_any_items() -> bool:
	if not loot_grid.is_empty():
		return not (loot_grid.get("items", []) as Array).is_empty()
	for s in loot_slots:
		if not s.is_empty():
			return true
	return false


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


func _apply_render_cull(root: Node) -> void:
	if root is GeometryInstance3D:
		var gi := root as GeometryInstance3D
		if mesh_visibility_range > 0.0:
			gi.visibility_range_end = mesh_visibility_range
		if disable_shadow:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in root.get_children():
		_apply_render_cull(c)


func _compute_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var has_b: bool = false
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0] as Node
		var acc_xf: Transform3D = item[1] as Transform3D
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				var b: AABB = acc_xf * mi.mesh.get_aabb()
				out = b if not has_b else out.merge(b)
				has_b = true
		for c in cur.get_children():
			var child_xf: Transform3D = acc_xf * (c as Node3D).transform if c is Node3D else acc_xf
			stack.append([c, child_xf])
	return out
