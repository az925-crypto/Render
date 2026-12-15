extends Node

## Realistic Layered VFX Manager with Object Pooling (Android gl_compatibility safe).
## Uses all 6 textures in res://assets/vfx/ (no plain BoxMesh particles).

const TEX_MUZZLE_FLASH_PATH := "res://assets/vfx/vfx_muzzle_flash.png"
const TEX_SMOKE_PUFF_PATH := "res://assets/vfx/vfx_smoke_puff.png"
const TEX_SPARK_STREAK_PATH := "res://assets/vfx/vfx_spark_streak.png"
const TEX_BLOOD_MIST_PATH := "res://assets/vfx/vfx_blood_mist.png"
const TEX_HOLE_CONCRETE_PATH := "res://assets/vfx/vfx_bullet_hole_concrete.png"
const TEX_HOLE_METAL_PATH := "res://assets/vfx/vfx_bullet_hole_metal.png"

const DECAL_POOL_SIZE := 60
const SMOKE_POOL_SIZE := 18
const SPARK_POOL_SIZE := 18
const BLOOD_POOL_SIZE := 14
const FLASH_POOL_SIZE := 8

var active_decal_limit: int = 30

var textures: Dictionary = {} # String -> Texture2D
var failed_loads: Array[String] = []

var _mat_hole_concrete: StandardMaterial3D
var _mat_hole_metal: StandardMaterial3D
var _mat_muzzle_flash: StandardMaterial3D
var _mat_extraction_smoke: StandardMaterial3D

var _quad_decal: QuadMesh
var _quad_unit: QuadMesh
var _quad_spark: QuadMesh

var _world_scene_id: int = 0
var _world_root: Node3D = null

var _decal_pool: Array[MeshInstance3D] = []
var _decal_idx: int = 0

var _smoke_pool: Array[Dictionary] = []
var _smoke_idx: int = 0

var _spark_pool: Array[Dictionary] = []
var _spark_idx: int = 0

var _blood_pool: Array[Dictionary] = []
var _blood_idx: int = 0

var _flash_pool: Array[Dictionary] = []
var _flash_idx: int = 0


func _ready() -> void:
	_load_textures()
	_build_shared_resources()
	set_process(false)


func _load_textures() -> void:
	textures.clear()
	failed_loads.clear()
	var paths := {
		"muzzle_flash": TEX_MUZZLE_FLASH_PATH,
		"smoke_puff": TEX_SMOKE_PUFF_PATH,
		"spark_streak": TEX_SPARK_STREAK_PATH,
		"blood_mist": TEX_BLOOD_MIST_PATH,
		"hole_concrete": TEX_HOLE_CONCRETE_PATH,
		"hole_metal": TEX_HOLE_METAL_PATH
	}
	for k in paths.keys():
		var p: String = str(paths[k])
		var tex: Texture2D = ResourceLoader.load(p) as Texture2D
		if tex:
			textures[k] = tex
		else:
			failed_loads.append(k)
			push_warning("SabronisVFX: Failed to load texture '%s' (%s)" % [k, p])
	print("[SabronisVFX] Loaded %d/6 VFX textures." % textures.size())


func get_loaded_count() -> int:
	return textures.size()


func _build_shared_resources() -> void:
	_quad_decal = QuadMesh.new()
	_quad_decal.size = Vector2(0.09, 0.09)

	_quad_unit = QuadMesh.new()
	_quad_unit.size = Vector2(1.0, 1.0)

	_quad_spark = QuadMesh.new()
	_quad_spark.size = Vector2(0.035, 0.16)

	_mat_hole_concrete = StandardMaterial3D.new()
	_mat_hole_concrete.albedo_texture = textures.get("hole_concrete", null) as Texture2D
	_mat_hole_concrete.albedo_color = Color(0.88, 0.88, 0.88, 0.94)
	_mat_hole_concrete.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_hole_concrete.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_hole_concrete.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_mat_hole_metal = StandardMaterial3D.new()
	_mat_hole_metal.albedo_texture = textures.get("hole_metal", null) as Texture2D
	_mat_hole_metal.albedo_color = Color(0.95, 0.95, 0.95, 0.96)
	_mat_hole_metal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_hole_metal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_hole_metal.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_mat_muzzle_flash = StandardMaterial3D.new()
	_mat_muzzle_flash.albedo_texture = textures.get("muzzle_flash", null) as Texture2D
	_mat_muzzle_flash.albedo_color = Color(1.0, 0.92, 0.72, 0.95)
	_mat_muzzle_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_muzzle_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_muzzle_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_muzzle_flash.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat_muzzle_flash.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_extraction_smoke = StandardMaterial3D.new()
	_mat_extraction_smoke.albedo_texture = textures.get("smoke_puff", null) as Texture2D
	_mat_extraction_smoke.albedo_color = Color(0.235, 0.776, 0.478, 0.72)
	_mat_extraction_smoke.vertex_color_use_as_albedo = true
	_mat_extraction_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_extraction_smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_extraction_smoke.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat_extraction_smoke.billboard_keep_scale = true
	_mat_extraction_smoke.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED


func get_muzzle_flash_material() -> StandardMaterial3D:
	return _mat_muzzle_flash


func get_extraction_smoke_material() -> StandardMaterial3D:
	return _mat_extraction_smoke


func _ensure_world_pools() -> bool:
	var cs: Node = get_tree().current_scene
	if not cs or not is_instance_valid(cs):
		return false
	var cid: int = cs.get_instance_id()
	if _world_root != null and is_instance_valid(_world_root) and _world_scene_id == cid:
		return true

	_world_scene_id = cid
	_decal_pool.clear()
	_smoke_pool.clear()
	_spark_pool.clear()
	_blood_pool.clear()
	_flash_pool.clear()
	_decal_idx = 0
	_smoke_idx = 0
	_spark_idx = 0
	_blood_idx = 0
	_flash_idx = 0

	_world_root = Node3D.new()
	_world_root.name = "SabronisVFXPool"
	cs.add_child(_world_root)

	for i in range(DECAL_POOL_SIZE):
		var d := MeshInstance3D.new()
		d.name = "BulletDecal_%d" % i
		d.mesh = _quad_decal
		d.material_override = _mat_hole_concrete
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.visibility_range_end = 65.0
		d.visible = false
		_world_root.add_child(d)
		_decal_pool.append(d)

	for i in range(SMOKE_POOL_SIZE):
		var sm := MeshInstance3D.new()
		sm.name = "SmokePuff_%d" % i
		sm.mesh = _quad_unit
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = textures.get("smoke_puff", null) as Texture2D
		mat.albedo_color = Color(0.84, 0.85, 0.86, 0.45)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.material_override = mat
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.visibility_range_end = 85.0
		sm.visible = false
		_world_root.add_child(sm)
		_smoke_pool.append({
			"node": sm, "mat": mat, "active": false,
			"age": 0.0, "life": 0.45, "vel": Vector3.ZERO,
			"s0": 0.14, "s1": 0.42, "roll": 0.0, "base_col": Color(0.84, 0.85, 0.86, 0.45)
		})

	for i in range(SPARK_POOL_SIZE):
		var sp := MeshInstance3D.new()
		sp.name = "SparkStreak_%d" % i
		sp.mesh = _quad_spark
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = textures.get("spark_streak", null) as Texture2D
		mat.albedo_color = Color(1.0, 0.82, 0.42, 0.95)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		sp.material_override = mat
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.visibility_range_end = 75.0
		sp.visible = false
		_world_root.add_child(sp)
		_spark_pool.append({
			"node": sp, "mat": mat, "active": false,
			"age": 0.0, "life": 0.18, "vel": Vector3.ZERO
		})

	for i in range(BLOOD_POOL_SIZE):
		var bm := MeshInstance3D.new()
		bm.name = "BloodMist_%d" % i
		bm.mesh = _quad_unit
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = textures.get("blood_mist", null) as Texture2D
		mat.albedo_color = Color(0.75, 0.12, 0.12, 0.82)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.material_override = mat
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bm.visibility_range_end = 85.0
		bm.visible = false
		_world_root.add_child(bm)
		_blood_pool.append({
			"node": bm, "mat": mat, "active": false,
			"age": 0.0, "life": 0.28, "vel": Vector3.ZERO,
			"s0": 0.18, "s1": 0.48, "roll": 0.0, "base_col": Color(0.75, 0.12, 0.12, 0.82)
		})

	for i in range(FLASH_POOL_SIZE):
		var mf := MeshInstance3D.new()
		mf.name = "MuzzleFlash3D_%d" % i
		mf.mesh = _quad_unit
		mf.material_override = _mat_muzzle_flash
		mf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mf.visibility_range_end = 110.0
		mf.visible = false
		_world_root.add_child(mf)
		_flash_pool.append({
			"node": mf, "active": false, "age": 0.0, "life": 0.045, "roll": 0.0, "scale": 0.34
		})

	return true


func _process(delta: float) -> void:
	if _world_root == null or not is_instance_valid(_world_root):
		set_process(false)
		return

	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_basis: Basis = cam.global_transform.basis if cam else Basis.IDENTITY
	var any_active: bool = false

	# Update billboard smoke puffs
	for slot in _smoke_pool:
		if not bool(slot["active"]):
			continue
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		if not is_instance_valid(node):
			slot["active"] = false
			continue
		slot["age"] = float(slot["age"]) + delta
		var life: float = float(slot["life"])
		var t: float = clampf(float(slot["age"]) / maxf(0.01, life), 0.0, 1.0)
		if t >= 1.0:
			slot["active"] = false
			node.visible = false
			continue
		any_active = true
		var vel: Vector3 = slot["vel"] as Vector3
		node.global_position += vel * delta
		slot["vel"] = vel * (1.0 - clampf(delta * 3.5, 0.0, 0.9))
		var sc: float = lerpf(float(slot["s0"]), float(slot["s1"]), t)
		node.global_basis = cam_basis * Basis(Vector3.BACK, float(slot["roll"]))
		node.scale = Vector3(sc, sc, sc)
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		var col: Color = slot["base_col"] as Color
		col.a = col.a * (1.0 - t)
		mat.albedo_color = col

	# Update spark streaks
	for slot in _spark_pool:
		if not bool(slot["active"]):
			continue
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		if not is_instance_valid(node):
			slot["active"] = false
			continue
		slot["age"] = float(slot["age"]) + delta
		var t: float = clampf(float(slot["age"]) / maxf(0.01, float(slot["life"])), 0.0, 1.0)
		if t >= 1.0:
			slot["active"] = false
			node.visible = false
			continue
		any_active = true
		var vel: Vector3 = slot["vel"] as Vector3
		vel.y -= 12.0 * delta
		slot["vel"] = vel
		node.global_position += vel * delta
		if vel.length_squared() > 0.01 and cam:
			var to_cam: Vector3 = (cam.global_position - node.global_position).normalized()
			var up_axis: Vector3 = vel.normalized()
			var right_axis: Vector3 = up_axis.cross(to_cam)
			if right_axis.length_squared() > 0.001:
				right_axis = right_axis.normalized()
				var fwd_axis: Vector3 = right_axis.cross(up_axis).normalized()
				node.global_basis = Basis(right_axis, up_axis, fwd_axis)
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		mat.albedo_color = Color(1.0, lerpf(0.86, 0.45, t), 0.35, 1.0 - t)

	# Update blood mist puffs
	for slot in _blood_pool:
		if not bool(slot["active"]):
			continue
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		if not is_instance_valid(node):
			slot["active"] = false
			continue
		slot["age"] = float(slot["age"]) + delta
		var t: float = clampf(float(slot["age"]) / maxf(0.01, float(slot["life"])), 0.0, 1.0)
		if t >= 1.0:
			slot["active"] = false
			node.visible = false
			continue
		any_active = true
		var vel: Vector3 = slot["vel"] as Vector3
		vel.y -= 2.2 * delta
		slot["vel"] = vel * (1.0 - clampf(delta * 4.5, 0.0, 0.9))
		node.global_position += vel * delta
		var sc: float = lerpf(float(slot["s0"]), float(slot["s1"]), t)
		node.global_basis = cam_basis * Basis(Vector3.BACK, float(slot["roll"]))
		node.scale = Vector3(sc, sc, sc)
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		var col: Color = slot["base_col"] as Color
		col.a = col.a * (1.0 - t * t)
		mat.albedo_color = col

	# Update 3D NPC muzzle flashes
	for slot in _flash_pool:
		if not bool(slot["active"]):
			continue
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		if not is_instance_valid(node):
			slot["active"] = false
			continue
		slot["age"] = float(slot["age"]) + delta
		if float(slot["age"]) >= float(slot["life"]):
			slot["active"] = false
			node.visible = false
			continue
		any_active = true
		var sc: float = float(slot["scale"])
		node.global_basis = cam_basis * Basis(Vector3.BACK, float(slot["roll"]))
		node.scale = Vector3(sc, sc, sc)

	if not any_active:
		set_process(false)


func spawn_muzzle_smoke(world_pos: Vector3, forward_dir: Vector3, is_suppressed: bool = false) -> void:
	if not _ensure_world_pools() or _smoke_pool.is_empty():
		return
	var slot: Dictionary = _smoke_pool[_smoke_idx]
	_smoke_idx = (_smoke_idx + 1) % _smoke_pool.size()
	var node: MeshInstance3D = slot["node"] as MeshInstance3D
	var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
	if not is_instance_valid(node):
		return
	var sup_scale: float = 0.25 if is_suppressed else 1.0
	var dir_n: Vector3 = forward_dir.normalized() if forward_dir.length_squared() > 0.001 else Vector3.FORWARD
	node.global_position = world_pos + dir_n * (0.04 * sup_scale)
	node.visible = true
	slot["active"] = true
	slot["age"] = 0.0
	slot["life"] = 0.28 if is_suppressed else 0.44
	slot["vel"] = dir_n * (0.55 * sup_scale) + Vector3(randf_range(-0.08, 0.08), 0.38 * sup_scale, randf_range(-0.08, 0.08))
	slot["s0"] = 0.11 * sup_scale
	slot["s1"] = 0.34 * sup_scale
	slot["roll"] = randf_range(0.0, TAU)
	var col := Color(0.84, 0.85, 0.86, 0.24 if is_suppressed else 0.42)
	slot["base_col"] = col
	mat.albedo_color = col
	set_process(true)


func spawn_muzzle_flash_3d(world_pos: Vector3, is_suppressed: bool = false) -> void:
	if not _ensure_world_pools() or _flash_pool.is_empty():
		return
	var slot: Dictionary = _flash_pool[_flash_idx]
	_flash_idx = (_flash_idx + 1) % _flash_pool.size()
	var node: MeshInstance3D = slot["node"] as MeshInstance3D
	if not is_instance_valid(node):
		return
	node.global_position = world_pos
	node.visible = true
	slot["active"] = true
	slot["age"] = 0.0
	slot["life"] = 0.045
	slot["roll"] = randf_range(0.0, TAU)
	slot["scale"] = 0.09 if is_suppressed else 0.34
	set_process(true)


func set_decal_limit(limit: int) -> void:
	active_decal_limit = clampi(limit, 10, DECAL_POOL_SIZE)
	for i in range(active_decal_limit, _decal_pool.size()):
		var d: MeshInstance3D = _decal_pool[i]
		if is_instance_valid(d):
			d.visible = false
	if _decal_idx >= active_decal_limit:
		_decal_idx = 0


func spawn_bullet_impact(hit_pos: Vector3, hit_normal: Vector3, surface: String, caliber_scale: float = 1.0) -> void:
	if not _ensure_world_pools():
		return
	var n: Vector3 = hit_normal.normalized() if hit_normal.length_squared() > 0.001 else Vector3.UP

	# 1. Pooled Bullet Hole Decal Quad (offset 0.006m along normal)
	if not _decal_pool.is_empty():
		var cap: int = mini(active_decal_limit, _decal_pool.size())
		var decal: MeshInstance3D = _decal_pool[_decal_idx % cap]
		_decal_idx = (_decal_idx + 1) % cap
		if is_instance_valid(decal):
			decal.material_override = _mat_hole_metal if surface == "metal" else _mat_hole_concrete
			var ref_up: Vector3 = Vector3.RIGHT if absf(n.dot(Vector3.UP)) > 0.98 else Vector3.UP
			var right_ax: Vector3 = ref_up.cross(n).normalized()
			var up_ax: Vector3 = n.cross(right_ax).normalized()
			var basis := Basis(right_ax, up_ax, n) * Basis(Vector3.BACK, randf_range(0.0, TAU))
			var sc: float = clampf(caliber_scale, 0.75, 1.45)
			decal.global_transform = Transform3D(basis.scaled(Vector3(sc, sc, sc)), hit_pos + n * 0.006)
			decal.visible = true

	# 2. Surface-specific secondary VFX (metal sparks OR concrete/dirt dust puff)
	if surface == "metal":
		var spark_cnt: int = 4
		for _i in range(spark_cnt):
			if _spark_pool.is_empty():
				break
			var slot: Dictionary = _spark_pool[_spark_idx]
			_spark_idx = (_spark_idx + 1) % _spark_pool.size()
			var node: MeshInstance3D = slot["node"] as MeshInstance3D
			var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
			if not is_instance_valid(node):
				continue
			var jitter := Vector3(randf_range(-0.75, 0.75), randf_range(-0.35, 0.85), randf_range(-0.75, 0.75))
			var dir_s: Vector3 = (n + jitter).normalized()
			node.global_position = hit_pos + n * 0.02
			node.scale = Vector3.ONE
			node.visible = true
			slot["active"] = true
			slot["age"] = 0.0
			slot["life"] = randf_range(0.12, 0.22)
			slot["vel"] = dir_s * randf_range(3.5, 7.2)
			mat.albedo_color = Color(1.0, 0.86, 0.42, 0.95)
		set_process(true)
	elif not _smoke_pool.is_empty():
		var slot: Dictionary = _smoke_pool[_smoke_idx]
		_smoke_idx = (_smoke_idx + 1) % _smoke_pool.size()
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		if is_instance_valid(node):
			node.global_position = hit_pos + n * 0.03
			node.visible = true
			slot["active"] = true
			slot["age"] = 0.0
			slot["life"] = 0.36
			slot["vel"] = n * 0.9 + Vector3(0.0, 0.45, 0.0)
			slot["s0"] = 0.14
			slot["s1"] = 0.46
			slot["roll"] = randf_range(0.0, TAU)
			var col := Color(0.76, 0.72, 0.66, 0.48) if surface == "dirt" else Color(0.80, 0.80, 0.78, 0.46)
			slot["base_col"] = col
			mat.albedo_color = col
			set_process(true)


func spawn_blood_mist(hit_pos: Vector3, hit_dir: Vector3, is_headshot: bool = false) -> void:
	if not _ensure_world_pools() or _blood_pool.is_empty():
		return
	var puffs: int = 3 if is_headshot else 2
	var dir_n: Vector3 = hit_dir.normalized() if hit_dir.length_squared() > 0.001 else Vector3.BACK
	for i in range(puffs):
		var slot: Dictionary = _blood_pool[_blood_idx]
		_blood_idx = (_blood_idx + 1) % _blood_pool.size()
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		if not is_instance_valid(node):
			continue
		node.global_position = hit_pos + Vector3(randf_range(-0.04, 0.04), randf_range(-0.04, 0.04), randf_range(-0.04, 0.04))
		node.visible = true
		slot["active"] = true
		slot["age"] = 0.0
		slot["life"] = 0.30 if is_headshot else 0.24
		var spread := Vector3(randf_range(-0.55, 0.55), randf_range(-0.2, 0.65), randf_range(-0.55, 0.55))
		slot["vel"] = (dir_n * 1.4 + spread) * (1.2 if i == 0 else 0.85)
		slot["s0"] = 0.18 if is_headshot else 0.14
		slot["s1"] = 0.58 if is_headshot else 0.44
		slot["roll"] = randf_range(0.0, TAU)
		var col := Color(0.88, 0.10, 0.10, 0.88) if is_headshot else Color(0.74, 0.12, 0.12, 0.78)
		slot["base_col"] = col
		mat.albedo_color = col
	set_process(true)
