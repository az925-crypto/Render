extends AnimatableBody3D
class_name SabronisDoor

## Interactive hinged industrial door leaf. Defaults to 80 deg open toward building interior.

const DOOR_GLB_FALLBACK := "res://assets/environment/architecture/arch_industrial_door_leaf.glb"
const DOOR_OPEN_DEG := 80.0
const TWEEN_DURATION := 0.35

var is_open: bool = true

var _building_center: Vector3 = Vector3.ZERO
var _open_angle_rad: float = deg_to_rad(DOOR_OPEN_DEG)
var _current_angle: float = 0.0
var _hinge_pivot: Node3D
var _col_shape: CollisionShape3D
var _tween: Tween
static var _cached_door_scene: PackedScene = null


func setup(building_center: Vector3) -> void:
	_building_center = building_center
	if is_inside_tree():
		_update_open_direction()
		_set_hinge_angle(_open_angle_rad if is_open else 0.0)


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 1 | 16
	collision_mask = 0
	add_to_group("interactable")
	add_to_group("sabronis_doors")

	_hinge_pivot = Node3D.new()
	_hinge_pivot.name = "Hinge"
	add_child(_hinge_pivot)

	if _cached_door_scene == null:
		var path: String = DataManager.get_glb_path("arch_industrial_door_leaf.glb") if DataManager else ""
		if path.is_empty():
			path = DOOR_GLB_FALLBACK
		_cached_door_scene = load(path) as PackedScene
	if _cached_door_scene:
		var leaf_inst := _cached_door_scene.instantiate() as Node3D
		if leaf_inst:
			_hinge_pivot.add_child(leaf_inst)
			SabronisMeshOptimizer.optimize_static_prop(leaf_inst, "door:arch_industrial_door_leaf", 52.0, false)

	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.36, 2.32, 0.14)
	_col_shape.shape = box
	add_child(_col_shape)

	_update_open_direction()
	_set_hinge_angle(_open_angle_rad if is_open else 0.0)


func _update_open_direction() -> void:
	var local_center := Vector3(0.68, 1.16, 0.0)
	var pos_angle: float = deg_to_rad(DOOR_OPEN_DEG)
	var neg_angle: float = -deg_to_rad(DOOR_OPEN_DEG)
	var world_pos: Vector3 = global_transform * (Transform3D(Basis(Vector3.UP, pos_angle), Vector3.ZERO) * local_center)
	var world_neg: Vector3 = global_transform * (Transform3D(Basis(Vector3.UP, neg_angle), Vector3.ZERO) * local_center)
	var flat_center := Vector2(_building_center.x, _building_center.z)
	var dist_pos: float = Vector2(world_pos.x, world_pos.z).distance_to(flat_center)
	var dist_neg: float = Vector2(world_neg.x, world_neg.z).distance_to(flat_center)
	_open_angle_rad = pos_angle if dist_pos <= dist_neg else neg_angle


func _set_hinge_angle(angle: float) -> void:
	_current_angle = angle
	if _hinge_pivot:
		_hinge_pivot.rotation.y = angle
	if _col_shape:
		_col_shape.transform = Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0.68, 1.16, 0.0))


func get_interact_prompt() -> String:
	return "Tutup Pintu" if is_open else "Buka Pintu"


func get_interact_info() -> Dictionary:
	return {
		"kind": "door",
		"prompt": get_interact_prompt(),
		"display_name": "Pintu Industri",
		"item_id": "",
		"quantity": 0,
		"node": self
	}


func open_for_ai() -> void:
	if is_open:
		return
	is_open = true
	if SabronisAudio:
		SabronisAudio.play_sfx_3d("sfx_door_open", global_position, -4.0, 0.95, 1.05, 5.0, 90)
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_hinge_angle, _current_angle, _open_angle_rad, TWEEN_DURATION)


func interact(_player: Node) -> Dictionary:
	is_open = not is_open
	if SabronisAudio:
		SabronisAudio.play_sfx_3d("sfx_door_open", global_position, -2.0, 0.95, 1.05, 5.0, 120)
	var target_angle: float = _open_angle_rad if is_open else 0.0
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_hinge_angle, _current_angle, target_angle, TWEEN_DURATION)
	return {"ok": true, "message": "Pintu dibuka" if is_open else "Pintu ditutup"}
