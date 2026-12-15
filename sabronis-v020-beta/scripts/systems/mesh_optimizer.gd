extends RefCounted
class_name SabronisMeshOptimizer

## Runtime geometry batcher and render-state optimizer for Android gl_compatibility.
## Collapses dozens/hundreds of unmerged GLTF primitive MeshInstance3Ds sharing
## common materials into compact multi-surface ArrayMeshes without modifying .glb files.

static var _mesh_cache: Dictionary = {} # key -> ArrayMesh
static var _npc_weapon_cache: Dictionary = {} # weapon_id -> {"mesh": ArrayMesh, "underbarrel_local": Vector3, "muzzle_local": Vector3}
static var _sanitized_mat_cache: Dictionary = {} # String -> Material

const FORMAT_GROUP_MASK := (
	Mesh.ARRAY_FORMAT_NORMAL
	| Mesh.ARRAY_FORMAT_TANGENT
	| Mesh.ARRAY_FORMAT_TEX_UV
	| Mesh.ARRAY_FORMAT_TEX_UV2
	| Mesh.ARRAY_FORMAT_COLOR
)


static func clear_runtime_caches() -> void:
	_mesh_cache.clear()
	_npc_weapon_cache.clear()
	_sanitized_mat_cache.clear()


static func sanitize_tactical_material(mat: Material, context_hint: String = "", strip_opaque_double_sided: bool = false) -> Material:
	if not mat or not (mat is BaseMaterial3D):
		return mat
	var src := mat as BaseMaterial3D
	var hint_lc: String = (context_hint + "|" + src.resource_name).to_lower()
	var cache_id := "%s|h:%s|s:%d" % [_material_key(src), context_hint.to_lower(), 1 if strip_opaque_double_sided else 0]
	if _sanitized_mat_cache.has(cache_id):
		return _sanitized_mat_cache[cache_id] as Material

	var bm := src.duplicate() as BaseMaterial3D
	var is_glass_or_emit: bool = (
		"glass" in hint_lc
		or "beacon" in hint_lc
		or "crt" in hint_lc
		or bm.emission_enabled
	)
	var is_foliage_or_wire: bool = (
		"foliage" in hint_lc
		or "grass" in hint_lc
		or "bush" in hint_lc
		or "tree" in hint_lc
		or "pine" in hint_lc
		or "birch" in hint_lc
		or "chainlink" in hint_lc
		or "fence" in hint_lc
		or "wire" in hint_lc
	)

	if is_foliage_or_wire:
		# Prevent mobile alpha-blending overdraw: force ALPHA_SCISSOR on transparent foliage/fences
		if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			if bm.alpha_scissor_threshold <= 0.02:
				bm.alpha_scissor_threshold = 0.40
			else:
				bm.alpha_scissor_threshold = clampf(bm.alpha_scissor_threshold, 0.32, 0.50)
		if "chainlink" in hint_lc or "wire" in hint_lc or "fence" in hint_lc:
			bm.roughness = clampf(maxf(bm.roughness, 0.86), 0.86, 0.95)
			bm.metallic = minf(bm.metallic, 0.22)
			bm.metallic_specular = 0.10
		else:
			bm.roughness = clampf(maxf(bm.roughness, 0.92), 0.92, 0.97)
			bm.metallic = 0.0
			bm.metallic_specular = 0.05
	elif is_glass_or_emit:
		bm.metallic_specular = minf(bm.metallic_specular, 0.30)
	else:
		# Anti-plastic tactical pass for concrete, sidewalks, roads, barriers, walls, roofs & props
		var is_masonry_or_road: bool = (
			"concrete" in hint_lc
			or "asphalt" in hint_lc
			or "sidewalk" in hint_lc
			or "road" in hint_lc
			or "jersey" in hint_lc
			or "rubble" in hint_lc
			or "sandbag" in hint_lc
			or "plaster" in hint_lc
			or "brick" in hint_lc
			or "wood" in hint_lc
			or "pallet" in hint_lc
		)
		if is_masonry_or_road:
			bm.roughness = clampf(maxf(bm.roughness, 0.92), 0.90, 0.97)
			bm.metallic = 0.0
			bm.metallic_specular = 0.08
			# Soften overly bright raw concrete albedo slightly so curbs/barriers never look plastic white
			if ("concrete" in hint_lc or "jersey" in hint_lc) and bm.albedo_color.r > 0.94 and bm.albedo_color.g > 0.94:
				bm.albedo_color = Color(0.83, 0.84, 0.85, bm.albedo_color.a)
		else:
			bm.roughness = clampf(maxf(bm.roughness, 0.84), 0.82, 0.96)
			bm.metallic = minf(bm.metallic, 0.26)
			bm.metallic_specular = minf(bm.metallic_specular, 0.12)

		if strip_opaque_double_sided and bm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and bm.cull_mode == BaseMaterial3D.CULL_DISABLED:
			bm.cull_mode = BaseMaterial3D.CULL_BACK

	_sanitized_mat_cache[cache_id] = bm
	return bm


static func sanitize_materials_recursive(root: Node, context_hint: String = "") -> void:
	if not root:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.material_override is BaseMaterial3D:
				mi.material_override = sanitize_tactical_material(mi.material_override, context_hint + "|" + mi.name, false)
			elif mi.mesh:
				for s_i in range(mi.mesh.get_surface_count()):
					var smat: Material = mi.get_surface_override_material(s_i)
					if not smat:
						smat = mi.mesh.surface_get_material(s_i)
					if smat is BaseMaterial3D:
						mi.set_surface_override_material(s_i, sanitize_tactical_material(smat, context_hint + "|" + mi.name, false))
		for ch in cur.get_children():
			stack.append(ch)


static func disable_shadows_recursive(root: Node) -> void:
	if not root:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in cur.get_children():
			stack.append(ch)


static func set_render_limits_recursive(root: Node, vis_end: float, disable_shadows: bool = true) -> void:
	if not root:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			var gi := cur as GeometryInstance3D
			if vis_end > 0.0:
				gi.visibility_range_end = vis_end
			if disable_shadows:
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in cur.get_children():
			stack.append(ch)


static func _material_key(mat: Material) -> String:
	if not mat:
		return "mat_null"
	if not mat.resource_path.is_empty():
		return "p:" + mat.resource_path
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		var tex_id: int = bm.albedo_texture.get_rid().get_id() if bm.albedo_texture else 0
		var norm_id: int = bm.normal_texture.get_rid().get_id() if bm.normal_texture else 0
		var rough_id: int = bm.roughness_texture.get_rid().get_id() if bm.roughness_texture else 0
		var metal_id: int = bm.metallic_texture.get_rid().get_id() if bm.metallic_texture else 0
		var col := bm.albedo_color
		return "bm:%s|%.2f,%.2f,%.2f,%.2f|r%.2f|m%.2f|t%d|c%d|e%d|tx%d,%d,%d,%d" % [
			bm.resource_name,
			col.r, col.g, col.b, col.a,
			bm.roughness,
			bm.metallic,
			bm.transparency,
			bm.cull_mode,
			1 if bm.emission_enabled else 0,
			tex_id, norm_id, rough_id, metal_id
		]
	return "rid:%d" % mat.get_rid().get_id()


static func merge_mesh_entries(entries: Array, cache_key: String = "", strip_opaque_double_sided: bool = false) -> ArrayMesh:
	if not cache_key.is_empty() and _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh

	var buckets: Dictionary = {} # bucket_key -> {"mat": Material, "items": Array}
	var bucket_order: Array[String] = []

	for entry in entries:
		var m: Mesh = entry.get("mesh", null) as Mesh
		if not m:
			continue
		var xf: Transform3D = entry.get("xform", Transform3D.IDENTITY)
		for s_idx in range(m.get_surface_count()):
			if m.surface_get_primitive_type(s_idx) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat: Material = m.surface_get_material(s_idx)
			var fmt_sig: int = int(m.surface_get_format(s_idx)) & FORMAT_GROUP_MASK
			var b_key := "%s|f%d" % [_material_key(mat), fmt_sig]
			if not buckets.has(b_key):
				var chosen_mat: Material = sanitize_tactical_material(mat, cache_key, strip_opaque_double_sided)
				buckets[b_key] = {"mat": chosen_mat, "items": []}
				bucket_order.append(b_key)
			(buckets[b_key]["items"] as Array).append({"mesh": m, "surf": s_idx, "xform": xf})

	var out_mesh := ArrayMesh.new()
	for b_key in bucket_order:
		var b: Dictionary = buckets[b_key]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it in (b["items"] as Array):
			st.append_from(it["mesh"] as Mesh, int(it["surf"]), it["xform"] as Transform3D)
		if b["mat"]:
			st.set_material(b["mat"] as Material)
		st.commit(out_mesh)

	if not cache_key.is_empty() and out_mesh.get_surface_count() > 0:
		_mesh_cache[cache_key] = out_mesh
	return out_mesh


static func merge_direct_mesh_children(parent_node: Node3D, merged_name: String = "MergedSurfaceMesh", cache_key: String = "", cast_shadow: bool = false, vis_end: float = 0.0) -> MeshInstance3D:
	if not parent_node:
		return null
	var mesh_nodes: Array[MeshInstance3D] = []
	for ch in parent_node.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.skin == null and mi.mesh != null and mi.get_child_count() == 0:
				mesh_nodes.append(mi)

	if mesh_nodes.size() <= 1:
		for mi in mesh_nodes:
			if not cast_shadow:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end > 0.0:
				mi.visibility_range_end = vis_end
		return mesh_nodes[0] if mesh_nodes.size() == 1 else null

	var merged_mesh: ArrayMesh = null
	if not cache_key.is_empty() and _mesh_cache.has(cache_key):
		merged_mesh = _mesh_cache[cache_key] as ArrayMesh
	else:
		var entries: Array = []
		for mi in mesh_nodes:
			entries.append({"mesh": mi.mesh, "xform": mi.transform})
		merged_mesh = merge_mesh_entries(entries, cache_key, false)

	if not merged_mesh or merged_mesh.get_surface_count() == 0:
		return null

	for mi in mesh_nodes:
		parent_node.remove_child(mi)
		mi.queue_free()

	var combined := MeshInstance3D.new()
	combined.name = merged_name
	combined.mesh = merged_mesh
	combined.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		combined.visibility_range_end = vis_end
	parent_node.add_child(combined)
	return combined


static func _merge_subtree_excluding(anchor: Node3D, exclude_names: PackedStringArray, exclude_prefixes: PackedStringArray, cache_key: String, cast_shadow: bool, vis_end: float) -> void:
	if not anchor:
		return
	if not cache_key.is_empty() and _mesh_cache.has(cache_key):
		# Collect nodes to remove cleanly and swap in cached merged mesh
		var to_remove: Array[MeshInstance3D] = []
		var q1: Array[Node] = [anchor]
		while not q1.is_empty():
			var c: Node = q1.pop_back()
			if c != anchor and _is_stop_node(c.name, exclude_names, exclude_prefixes):
				continue
			if c is MeshInstance3D and (c as MeshInstance3D).skin == null and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).get_child_count() == 0:
				to_remove.append(c as MeshInstance3D)
			for ch in c.get_children():
				q1.append(ch)
		if to_remove.size() > 1:
			for mi in to_remove:
				if mi.get_parent():
					mi.get_parent().remove_child(mi)
				mi.queue_free()
			var cached_mi := MeshInstance3D.new()
			cached_mi.name = "Merged_" + anchor.name
			cached_mi.mesh = _mesh_cache[cache_key] as ArrayMesh
			cached_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end > 0.0:
				cached_mi.visibility_range_end = vis_end
			anchor.add_child(cached_mi)
			return

	var entries: Array = []
	var mesh_nodes: Array[MeshInstance3D] = []
	var stack: Array = [[anchor, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var p_xf: Transform3D = item[1]
		if cur != anchor and _is_stop_node(cur.name, exclude_names, exclude_prefixes):
			continue
		var cur_xf: Transform3D = p_xf * (cur as Node3D).transform if (cur != anchor and cur is Node3D) else p_xf
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.skin == null and mi.mesh != null and mi.get_child_count() == 0:
				entries.append({"mesh": mi.mesh, "xform": cur_xf})
				mesh_nodes.append(mi)
		for ch in cur.get_children():
			stack.append([ch, cur_xf])

	if mesh_nodes.size() <= 1:
		for mi in mesh_nodes:
			if not cast_shadow:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_end > 0.0:
				mi.visibility_range_end = vis_end
		return

	var merged := merge_mesh_entries(entries, cache_key, false)
	if not merged or merged.get_surface_count() == 0:
		return

	for mi in mesh_nodes:
		if mi.get_parent():
			mi.get_parent().remove_child(mi)
		mi.queue_free()

	var merged_mi := MeshInstance3D.new()
	merged_mi.name = "Merged_" + anchor.name
	merged_mi.mesh = merged
	merged_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		merged_mi.visibility_range_end = vis_end
	anchor.add_child(merged_mi)


static func _is_stop_node(node_name: String, exact: PackedStringArray, prefixes: PackedStringArray) -> bool:
	if node_name in exact:
		return true
	for p in prefixes:
		if node_name.begins_with(p):
			return true
	return false


static func optimize_fp_arms(arms_root: Node3D) -> void:
	if not arms_root:
		return
	var stack: Array[Node] = [arms_root]
	var parents: Array[Node3D] = []
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D:
			parents.append(cur as Node3D)
		for ch in cur.get_children():
			stack.append(ch)
	for p in parents:
		if not is_instance_valid(p):
			continue
		var ck := "fp_arms:%s" % p.name
		merge_direct_mesh_children(p, "Merged_" + p.name, ck, false, 0.0)
	disable_shadows_recursive(arms_root)


static func optimize_weapon_hierarchy(weapon_root: Node3D, weapon_id: String) -> void:
	if not weapon_root:
		return
	var w_root: Node3D = weapon_root if weapon_root.name == "WeaponRoot" else (weapon_root.find_child("WeaponRoot", true, false) as Node3D)
	if not w_root:
		w_root = weapon_root

	var stop_names := PackedStringArray(["MagMount", "Bolt", "Slide", "Pump", "AnimationPlayer"])
	var stop_prefixes := PackedStringArray(["Socket_", "Merged_"])
	_merge_subtree_excluding(w_root, stop_names, stop_prefixes, "wpn_static:%s" % weapon_id, false, 0.0)

	for sub_name in ["Bolt", "Slide", "Pump", "MagMount"]:
		var sub := weapon_root.find_child(sub_name, true, false) as Node3D
		if sub:
			var sp := PackedStringArray(["Socket_Mag", "Socket_Underbarrel", "Socket_Tactical", "Socket_Optic", "Socket_Muzzle", "Merged_"])
			_merge_subtree_excluding(sub, PackedStringArray(["AnimationPlayer"]), sp, "wpn_%s:%s" % [weapon_id, sub_name], false, 0.0)

	disable_shadows_recursive(weapon_root)


static func optimize_attachment(att_root: Node3D, attachment_id: String) -> void:
	if not att_root:
		return
	_merge_subtree_excluding(att_root, PackedStringArray(["AnimationPlayer"]), PackedStringArray(["Socket_", "Merged_"]), "att:%s" % attachment_id, false, 0.0)
	disable_shadows_recursive(att_root)


static func optimize_static_prop(root: Node3D, cache_key: String, vis_end: float = 0.0, cast_shadow: bool = false) -> void:
	if not root:
		return
	_merge_subtree_excluding(root, PackedStringArray(["AnimationPlayer"]), PackedStringArray(["Merged_"]), cache_key, cast_shadow, vis_end)
	set_render_limits_recursive(root, vis_end, not cast_shadow)


static func build_static_weapon_proxy_data(weapon_id: String, custom_attachments: Dictionary = {}) -> Dictionary:
	var w_data: WeaponBaseData = WeaponCatalog.get_weapon(weapon_id)
	var att_map: Dictionary = custom_attachments if not custom_attachments.is_empty() else (w_data.default_attachments if w_data else {})
	var cache_key: String = weapon_id
	if not att_map.is_empty():
		var skeys: Array = att_map.keys()
		skeys.sort()
		var parts: PackedStringArray = PackedStringArray()
		for sk in skeys:
			parts.append("%s=%s" % [str(sk), str(att_map[sk])])
		cache_key = weapon_id + "|" + ",".join(parts)
	if _npc_weapon_cache.has(cache_key):
		return _npc_weapon_cache[cache_key] as Dictionary

	var out := {"mesh": null, "underbarrel_local": Vector3(0.0, 0.02, -0.28), "muzzle_local": Vector3(0.0, 0.04, -0.45)}
	if not w_data or w_data.scene_path.is_empty():
		return out
	var w_packed: PackedScene = load(w_data.scene_path)
	if not w_packed:
		return out

	var inst := w_packed.instantiate() as Node3D
	if not inst:
		return out

	# Attach bot/default attachments into temp tree before flattening
	var slot_to_sock := {
		"optic": "Socket_Optic",
		"muzzle": "Socket_Muzzle",
		"mag": "Socket_Mag",
		"stock": "Socket_Stock",
		"underbarrel": "Socket_Underbarrel",
		"tactical": "Socket_Tactical"
	}
	for slot in att_map.keys():
		var att_id: String = str(att_map[slot])
		var att_data: WeaponAttachmentData = WeaponCatalog.get_attachment(att_id)
		if not att_data or att_data.scene_path.is_empty():
			continue
		var s_name: String = slot_to_sock.get(str(slot), "")
		if s_name.is_empty():
			continue
		var s_node: Node = inst.find_child(s_name, true, false)
		if s_node and s_node is Node3D:
			var ap: PackedScene = load(att_data.scene_path)
			if ap:
				(s_node as Node3D).add_child(ap.instantiate())

	# Collect relative socket positions + all meshes in weapon root space
	var entries: Array = []
	var stack: Array = [[inst, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var p_xf: Transform3D = item[1]
		var cur_xf: Transform3D = p_xf * (cur as Node3D).transform if (cur != inst and cur is Node3D) else p_xf
		if cur.name == "Socket_Underbarrel":
			out["underbarrel_local"] = Vector3(cur_xf.origin.x, cur_xf.origin.y, clampf(cur_xf.origin.z, -0.315, -0.18))
		elif cur.name == "Socket_MuzzleFlash" or cur.name == "Socket_Muzzle":
			if cur.name == "Socket_MuzzleFlash" or out["muzzle_local"] == Vector3(0.0, 0.04, -0.45):
				out["muzzle_local"] = cur_xf.origin
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				entries.append({"mesh": mi.mesh, "xform": cur_xf})
		for ch in cur.get_children():
			stack.append([ch, cur_xf])

	var merged: ArrayMesh = merge_mesh_entries(entries, "npc_wpn:" + cache_key, true)
	inst.free()
	out["mesh"] = merged
	_npc_weapon_cache[cache_key] = out
	return out


static func optimize_npc_visuals(model_root: Node3D, archetype: String) -> Dictionary:
	var result := {"body": null, "major_gear": [], "detail_gear": []}
	if not model_root:
		return result

	var stack: Array[Node] = [model_root]
	var bone_attachments: Array[BoneAttachment3D] = []
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is BoneAttachment3D:
			bone_attachments.append(cur as BoneAttachment3D)
		elif cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.skin != null:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				mi.visibility_range_end = 110.0
				result["body"] = mi
		for ch in cur.get_children():
			stack.append(ch)

	for ba in bone_attachments:
		if ba.name.begins_with("HitAttach_") or ba.name == "WeaponHandAttach":
			continue
		var major_entries: Array = []
		var detail_entries: Array = []
		var old_nodes: Array[MeshInstance3D] = []
		for ch in ba.get_children():
			if ch is MeshInstance3D:
				var mi := ch as MeshInstance3D
				if mi.skin == null and mi.mesh != null and mi.get_child_count() == 0:
					old_nodes.append(mi)
					var sz: float = (mi.transform * mi.mesh.get_aabb()).get_longest_axis_size()
					var entry := {"mesh": mi.mesh, "xform": mi.transform}
					if sz < 0.145:
						detail_entries.append(entry)
					else:
						major_entries.append(entry)
		if old_nodes.is_empty():
			continue

		for mi in old_nodes:
			ba.remove_child(mi)
			mi.queue_free()

		if not major_entries.is_empty():
			var ck_major := "npc_gear_major:%s:%s" % [archetype, ba.bone_name]
			var m_mesh := merge_mesh_entries(major_entries, ck_major, true)
			if m_mesh and m_mesh.get_surface_count() > 0:
				var m_mi := MeshInstance3D.new()
				m_mi.name = "GearMajor_" + ba.bone_name
				m_mi.mesh = m_mesh
				m_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m_mi.visibility_range_end = 52.0
				ba.add_child(m_mi)
				(result["major_gear"] as Array).append(m_mi)

		if not detail_entries.is_empty():
			var ck_det := "npc_gear_detail:%s:%s" % [archetype, ba.bone_name]
			var d_mesh := merge_mesh_entries(detail_entries, ck_det, true)
			if d_mesh and d_mesh.get_surface_count() > 0:
				var d_mi := MeshInstance3D.new()
				d_mi.name = "GearDetail_" + ba.bone_name
				d_mi.mesh = d_mesh
				d_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				d_mi.visibility_range_end = 24.0
				ba.add_child(d_mi)
				(result["detail_gear"] as Array).append(d_mi)

	return result
