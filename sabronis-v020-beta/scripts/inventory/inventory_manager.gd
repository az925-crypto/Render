extends Node

## Manages 2D Tetris Grids (Pocket 4x1, Rig 4x3, Backpack 4x5/5x6, Permanent Stash 8x12),
## economy currency (₽), reputation, weight limit (70 kg), and atomic transfers/consumption.
## Autoloaded as InventoryManager.

signal inventory_changed
signal stash_changed
signal item_picked_up(item_id: String, qty: int)
signal item_used(item_id: String, effects: Dictionary)
signal economy_changed(money: int, reputation: int)

const MAX_LOADOUT_WEIGHT_KG := 70.0
const POCKET_COLS := 4
const POCKET_ROWS := 1
const RIG_COLS := 4
const RIG_ROWS := 3
const DEFAULT_BP_COLS := 4
const DEFAULT_BP_ROWS := 5
const LARGE_BP_COLS := 5
const LARGE_BP_ROWS := 6
const STASH_COLS := 8
const STASH_ROWS := 12

# Legacy compatibility constants
const BACKPACK_MAX_SLOTS := 16
const BACKPACK_MAX_WEIGHT_KG := 70.0
const STASH_MAX_SLOTS := 40

var pocket_grid: Dictionary = {}
var rig_grid: Dictionary = {}
var backpack_grid: Dictionary = {}
var stash_grid: Dictionary = {}

# Legacy mirrors kept synced so existing callers never break
var backpack_slots: Array[Dictionary] = []
var stash_slots: Array[Dictionary] = []

var money: int = 35000
var reputation: int = 0

var _uid_counter: int = 0
var _syncing_mirrors: bool = false


func _ready() -> void:
	if DataManager:
		DataManager.ensure_loaded()
		money = int(DataManager.get_rule("starting_money", 35000))
		reputation = int(DataManager.get_rule("starting_reputation", 0))
	pocket_grid = make_grid("pocket", POCKET_COLS, POCKET_ROWS)
	rig_grid = make_grid("rig", RIG_COLS, RIG_ROWS)
	backpack_grid = make_grid("backpack", DEFAULT_BP_COLS, DEFAULT_BP_ROWS)
	stash_grid = make_grid("stash", STASH_COLS, STASH_ROWS)
	_init_empty_slots(backpack_slots, BACKPACK_MAX_SLOTS)
	_init_empty_slots(stash_slots, STASH_MAX_SLOTS)


func _next_uid() -> String:
	_uid_counter += 1
	return "uid_%d" % _uid_counter


func _track_uid(uid: String) -> void:
	if uid.begins_with("uid_"):
		var num_str: String = uid.substr(4)
		if num_str.is_valid_int():
			_uid_counter = maxi(_uid_counter, int(num_str))


func make_grid(grid_name: String, cols: int, rows: int) -> Dictionary:
	var typed_items: Array[Dictionary] = []
	return {
		"name": grid_name,
		"cols": maxi(1, cols),
		"rows": maxi(1, rows),
		"items": typed_items
	}


func get_grid_by_name(grid_name: String) -> Dictionary:
	match grid_name:
		"pocket":
			return pocket_grid
		"rig":
			return rig_grid
		"backpack":
			return backpack_grid
		"stash":
			return stash_grid
	return {}


func is_player_carry_grid(grid: Dictionary) -> bool:
	return is_same(grid, pocket_grid) or is_same(grid, rig_grid) or is_same(grid, backpack_grid)


func get_item_dims(item_id: String, rotated: bool = false) -> Vector2i:
	var item: ItemData = ItemCatalog.get_item(item_id)
	var w: int = maxi(1, item.grid_w) if item else 1
	var h: int = maxi(1, item.grid_h) if item else 1
	return Vector2i(h, w) if rotated else Vector2i(w, h)


func can_place_at(grid: Dictionary, x: int, y: int, w: int, h: int, ignore_uid: String = "") -> bool:
	if grid.is_empty():
		return false
	var cols: int = int(grid.get("cols", 0))
	var rows: int = int(grid.get("rows", 0))
	if x < 0 or y < 0 or w <= 0 or h <= 0 or x + w > cols or y + h > rows:
		return false

	var items: Array = grid.get("items", [])
	for entry_var in items:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var
		if not ignore_uid.is_empty() and str(entry.get("uid", "")) == ignore_uid:
			continue
		var ex: int = int(entry.get("x", 0))
		var ey: int = int(entry.get("y", 0))
		var ew: int = int(entry.get("w", 1))
		var eh: int = int(entry.get("h", 1))
		if x < ex + ew and x + w > ex and y < ey + eh and y + h > ey:
			return false
	return true


func find_free_spot(grid: Dictionary, w: int, h: int, allow_rotate: bool = true, ignore_uid: String = "") -> Dictionary:
	if grid.is_empty() or w <= 0 or h <= 0:
		return {"ok": false, "x": -1, "y": -1, "rotated": false}
	var cols: int = int(grid.get("cols", 0))
	var rows: int = int(grid.get("rows", 0))

	if w <= cols and h <= rows:
		for y in range(rows - h + 1):
			for x in range(cols - w + 1):
				if can_place_at(grid, x, y, w, h, ignore_uid):
					return {"ok": true, "x": x, "y": y, "rotated": false}

	if allow_rotate and w != h and h <= cols and w <= rows:
		for y in range(rows - w + 1):
			for x in range(cols - h + 1):
				if can_place_at(grid, x, y, h, w, ignore_uid):
					return {"ok": true, "x": x, "y": y, "rotated": true}

	return {"ok": false, "x": -1, "y": -1, "rotated": false}


func place_item(grid: Dictionary, item_id: String, qty: int, x: int, y: int, rotated: bool = false, attachments: Dictionary = {}, uid: String = "") -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or qty <= 0 or grid.is_empty():
		return {}
	var dims: Vector2i = get_item_dims(item_id, rotated)
	if not can_place_at(grid, x, y, dims.x, dims.y):
		return {}

	var final_atts: Dictionary = attachments.duplicate(true)
	if final_atts.is_empty() and item.item_type == "weapon" and WeaponCatalog and WeaponCatalog.has_method("get_default_attachments"):
		final_atts = WeaponCatalog.get_default_attachments(item_id)
	var final_uid: String = uid if not uid.is_empty() else _next_uid()
	_track_uid(final_uid)
	var entry: Dictionary = {
		"uid": final_uid,
		"item_id": item_id,
		"quantity": mini(qty, item.stack_limit),
		"x": x,
		"y": y,
		"w": dims.x,
		"h": dims.y,
		"rotated": rotated,
		"attachments": final_atts
	}
	ensure_entry_durability(entry)
	(grid["items"] as Array).append(entry)
	_emit_grid_changed(grid)
	return entry


func add_item_to_grid(grid: Dictionary, item_id: String, qty: int = 1, enforce_weight: bool = false, attachments: Dictionary = {}) -> int:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or qty <= 0 or grid.is_empty():
		return 0

	var remaining: int = qty
	if enforce_weight:
		var unit_w: float = get_entry_weight(item_id, 1, attachments)
		var cur_w: float = _get_weight_scope_for_grid(grid)
		var free_kg: float = maxf(0.0, MAX_LOADOUT_WEIGHT_KG - cur_w)
		if unit_w > 0.001:
			var max_by_w: int = int(floor((free_kg + 0.001) / unit_w))
			remaining = mini(remaining, max_by_w)
		if remaining <= 0:
			return 0

	var added: int = 0
	var stacked_any: bool = false

	# 1. Stack onto existing non-full stacks if unmodded and stackable
	if attachments.is_empty() and item.stack_limit > 1:
		var items: Array = grid.get("items", [])
		for entry_var in items:
			if remaining <= 0:
				break
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var
			var entry_atts: Dictionary = entry.get("attachments", {}) as Dictionary
			if str(entry.get("item_id", "")) == item_id and entry_atts.is_empty():
				var cur_qty: int = int(entry.get("quantity", 0))
				var space: int = maxi(0, item.stack_limit - cur_qty)
				if space > 0:
					var take: int = mini(space, remaining)
					entry["quantity"] = cur_qty + take
					remaining -= take
					added += take
					stacked_any = true

	# 2. Place remaining into free 2D spots (trying normal then 90° rotated)
	var base_dims: Vector2i = get_item_dims(item_id, false)
	var placed_new: bool = false
	while remaining > 0:
		var take: int = mini(item.stack_limit, remaining)
		var spot: Dictionary = find_free_spot(grid, base_dims.x, base_dims.y, true)
		if not bool(spot.get("ok", false)):
			break
		var placed: Dictionary = place_item(
			grid,
			item_id,
			take,
			int(spot["x"]),
			int(spot["y"]),
			bool(spot["rotated"]),
			attachments if item.stack_limit == 1 else {}
		)
		if placed.is_empty():
			break
		placed_new = true
		remaining -= take
		added += take

	if stacked_any and not placed_new:
		_emit_grid_changed(grid)

	return added


func remove_item_from_grid(grid: Dictionary, uid: String, qty: int = -1) -> Dictionary:
	if grid.is_empty() or uid.is_empty():
		return {}
	var items: Array = grid.get("items", [])
	for i in range(items.size()):
		var entry: Dictionary = items[i]
		if str(entry.get("uid", "")) == uid:
			var cur_qty: int = int(entry.get("quantity", 1))
			var take: int = cur_qty if (qty < 0 or qty >= cur_qty) else qty
			if take <= 0:
				return {}
			var removed_copy: Dictionary = entry.duplicate(true)
			removed_copy["quantity"] = take
			if take >= cur_qty:
				items.remove_at(i)
			else:
				entry["quantity"] = cur_qty - take
			_emit_grid_changed(grid)
			return removed_copy
	return {}


func move_item_in_grid(grid: Dictionary, uid: String, new_x: int, new_y: int, new_rotated: bool) -> bool:
	var entry: Dictionary = get_item_by_uid(grid, uid)
	if entry.is_empty():
		return false
	var dims: Vector2i = get_item_dims(str(entry.get("item_id", "")), new_rotated)
	if not can_place_at(grid, new_x, new_y, dims.x, dims.y, uid):
		return false
	entry["x"] = new_x
	entry["y"] = new_y
	entry["w"] = dims.x
	entry["h"] = dims.y
	entry["rotated"] = new_rotated
	_emit_grid_changed(grid)
	return true


func rotate_item(grid: Dictionary, uid: String) -> bool:
	var entry: Dictionary = get_item_by_uid(grid, uid)
	if entry.is_empty():
		return false
	var new_rot: bool = not bool(entry.get("rotated", false))
	var dims: Vector2i = get_item_dims(str(entry.get("item_id", "")), new_rot)
	var cur_x: int = int(entry.get("x", 0))
	var cur_y: int = int(entry.get("y", 0))
	if not can_place_at(grid, cur_x, cur_y, dims.x, dims.y, uid):
		return false
	entry["rotated"] = new_rot
	entry["w"] = dims.x
	entry["h"] = dims.y
	_emit_grid_changed(grid)
	return true


func get_item_by_uid(grid: Dictionary, uid: String) -> Dictionary:
	if grid.is_empty() or uid.is_empty():
		return {}
	for entry_var in grid.get("items", []):
		if entry_var is Dictionary and str((entry_var as Dictionary).get("uid", "")) == uid:
			return entry_var as Dictionary
	return {}


func auto_transfer(uid: String, from_grid: Dictionary, to_grid: Dictionary, enforce_weight: bool = false) -> Dictionary:
	if from_grid.is_empty() or to_grid.is_empty() or is_same(from_grid, to_grid):
		return {"ok": false, "message": "Grid tujuan tidak valid."}
	var entry: Dictionary = get_item_by_uid(from_grid, uid)
	if entry.is_empty():
		return {"ok": false, "message": "Item tidak ditemukan."}

	var item_id: String = str(entry.get("item_id", ""))
	var qty: int = int(entry.get("quantity", 1))
	var atts: Dictionary = (entry.get("attachments", {}) as Dictionary).duplicate(true)
	var item: ItemData = ItemCatalog.get_item(item_id)
	var disp: String = item.display_name if item else item_id

	# Moving between player carry grids (pocket <-> rig <-> backpack) doesn't increase total weight
	var actual_weight_check: bool = enforce_weight and not (is_player_carry_grid(from_grid) and is_player_carry_grid(to_grid))
	if actual_weight_check:
		var unit_w: float = get_entry_weight(item_id, 1, atts)
		var cur_w: float = _get_weight_scope_for_grid(to_grid)
		if cur_w + unit_w > MAX_LOADOUT_WEIGHT_KG + 0.001:
			return {"ok": false, "message": "Terlalu berat (maks %.0f kg)!" % MAX_LOADOUT_WEIGHT_KG}

	# Preserve uid when moving single non-stacked item cleanly
	var moved: int = 0
	if item and item.stack_limit == 1 and qty == 1:
		var base_dims: Vector2i = get_item_dims(item_id, false)
		var spot: Dictionary = find_free_spot(to_grid, base_dims.x, base_dims.y, true)
		if bool(spot.get("ok", false)):
			var removed: Dictionary = remove_item_from_grid(from_grid, uid, 1)
			if not removed.is_empty():
				var placed: Dictionary = place_item(
					to_grid,
					item_id,
					1,
					int(spot["x"]),
					int(spot["y"]),
					bool(spot["rotated"]),
					atts,
					uid
				)
				if placed.is_empty():
					# Rollback
					var rb := place_item(from_grid, item_id, 1, int(removed["x"]), int(removed["y"]), bool(removed["rotated"]), atts, uid)
					_copy_durability_fields(removed, rb)
					return {"ok": false, "message": "Grid tujuan penuh!"}
				_copy_durability_fields(removed, placed)
				moved = 1
	else:
		moved = add_item_to_grid(to_grid, item_id, qty, actual_weight_check, atts)
		if moved > 0:
			remove_item_from_grid(from_grid, uid, moved)

	if moved <= 0:
		return {"ok": false, "message": "Grid tujuan penuh!"}
	return {"ok": true, "message": "Dipindahkan: %s x%d" % [disp, moved]}


func add_loot_to_player(item_id: String, qty: int = 1, attachments: Dictionary = {}) -> int:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or qty <= 0:
		return 0

	var remaining: int = qty
	var added_total: int = 0
	var dims: Vector2i = get_item_dims(item_id, false)

	# 1. Pocket (4x1): 1x1 non-weapon items first
	if item.item_type != "weapon" and dims.x == 1 and dims.y == 1 and attachments.is_empty():
		var took_p: int = add_item_to_grid(pocket_grid, item_id, remaining, true, attachments)
		remaining -= took_p
		added_total += took_p

	# 2. Rig (4x3): compact non-weapon items (consumables, mags, optics, small loot <= 4 cells)
	if remaining > 0 and item.item_type != "weapon" and (dims.x * dims.y <= 4):
		var took_r: int = add_item_to_grid(rig_grid, item_id, remaining, true, attachments)
		remaining -= took_r
		added_total += took_r

	# 3. Backpack (4x5 or 5x6)
	if remaining > 0:
		var took_b: int = add_item_to_grid(backpack_grid, item_id, remaining, true, attachments)
		remaining -= took_b
		added_total += took_b

	# 4. Fallback to Rig if backpack couldn't fit (e.g. pistol or compact SMG)
	if remaining > 0:
		var took_r2: int = add_item_to_grid(rig_grid, item_id, remaining, true, attachments)
		remaining -= took_r2
		added_total += took_r2

	if added_total > 0:
		item_picked_up.emit(item_id, added_total)
	return added_total


func use_grid_item(grid_name: String, uid: String) -> Dictionary:
	var grid: Dictionary = get_grid_by_name(grid_name)
	if grid.is_empty():
		return {}
	var entry: Dictionary = get_item_by_uid(grid, uid)
	if entry.is_empty():
		return {}
	var item_id: String = str(entry.get("item_id", ""))
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or not item.is_consumable:
		return {}

	var removed: Dictionary = remove_item_from_grid(grid, uid, 1)
	if removed.is_empty():
		return {}

	var effects := {
		"heal_hp": item.heal_hp,
		"reduce_stress": item.reduce_stress,
		"restore_stamina": item.restore_stamina,
		"refill_mags": item.refill_mags,
		"display_name": item.display_name
	}
	item_used.emit(item_id, effects)
	return effects


func use_first_medical_item() -> Dictionary:
	for grid_pair in [["pocket", pocket_grid], ["rig", rig_grid], ["backpack", backpack_grid]]:
		var gname: String = grid_pair[0]
		var g: Dictionary = grid_pair[1]
		for entry_var in g.get("items", []):
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var
			var item: ItemData = ItemCatalog.get_item(str(entry.get("item_id", "")))
			if item and item.is_consumable and item.category.to_upper() == "MEDICAL":
				return use_grid_item(gname, str(entry.get("uid", "")))
	return {}


func count_medical_items() -> int:
	var total: int = 0
	for g in [pocket_grid, rig_grid, backpack_grid]:
		for entry_var in g.get("items", []):
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var
			var item: ItemData = ItemCatalog.get_item(str(entry.get("item_id", "")))
			if item and item.is_consumable and item.category.to_upper() == "MEDICAL":
				total += int(entry.get("quantity", 1))
	return total


func get_entry_weight(item_id: String, qty: int = 1, attachments: Dictionary = {}) -> float:
	var item: ItemData = ItemCatalog.get_item(item_id)
	var w: float = (item.weight_kg * float(qty)) if item else 0.0
	for att_id_var in attachments.values():
		var att_id: String = str(att_id_var)
		if att_id.is_empty():
			continue
		var att_item: ItemData = ItemCatalog.get_item(att_id)
		if att_item:
			w += att_item.weight_kg
	return w


func get_entry_value(item_id: String, qty: int = 1, attachments: Dictionary = {}) -> int:
	var item: ItemData = ItemCatalog.get_item(item_id)
	var unit_val: int = (item.sell_price if item.sell_price > 0 else item.base_value) if item else 0
	var val: int = unit_val * qty
	for att_id_var in attachments.values():
		var att_id: String = str(att_id_var)
		if att_id.is_empty():
			continue
		var att_item: ItemData = ItemCatalog.get_item(att_id)
		if att_item:
			val += att_item.sell_price if att_item.sell_price > 0 else att_item.base_value
	return val


func get_grid_weight(grid: Dictionary) -> float:
	if grid.is_empty():
		return 0.0
	var total: float = 0.0
	for entry_var in grid.get("items", []):
		if entry_var is Dictionary:
			var e: Dictionary = entry_var
			total += get_entry_weight(str(e.get("item_id", "")), int(e.get("quantity", 1)), e.get("attachments", {}) as Dictionary)
	return total


func get_grid_value(grid: Dictionary) -> int:
	if grid.is_empty():
		return 0
	var total: int = 0
	for entry_var in grid.get("items", []):
		if entry_var is Dictionary:
			var e: Dictionary = entry_var
			total += get_entry_value(str(e.get("item_id", "")), int(e.get("quantity", 1)), e.get("attachments", {}) as Dictionary)
	return total


func get_player_carry_weight() -> float:
	return get_grid_weight(pocket_grid) + get_grid_weight(rig_grid) + get_grid_weight(backpack_grid)


func get_player_carry_value() -> int:
	return get_grid_value(pocket_grid) + get_grid_value(rig_grid) + get_grid_value(backpack_grid)


func _get_weight_scope_for_grid(grid: Dictionary) -> float:
	if is_player_carry_grid(grid):
		if GameState:
			return GameState.get_total_gear_weight()
		return get_player_carry_weight()
	return get_grid_weight(grid)


func can_items_fit_in_dims(entries: Array, cols: int, rows: int) -> bool:
	var test_grid: Dictionary = make_grid("test", cols, rows)
	var sorted: Array = entries.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var area_a: int = int(a.get("w", 1)) * int(a.get("h", 1))
		var area_b: int = int(b.get("w", 1)) * int(b.get("h", 1))
		return area_a > area_b
	)
	for entry_var in sorted:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var
		var dims: Vector2i = get_item_dims(str(entry.get("item_id", "")), false)
		var spot: Dictionary = find_free_spot(test_grid, dims.x, dims.y, true)
		if not bool(spot.get("ok", false)):
			return false
		var typed_arr: Array = test_grid["items"]
		var chosen_dims: Vector2i = get_item_dims(str(entry.get("item_id", "")), bool(spot["rotated"]))
		typed_arr.append({
			"uid": str(entry.get("uid", "")),
			"item_id": str(entry.get("item_id", "")),
			"quantity": int(entry.get("quantity", 1)),
			"x": int(spot["x"]),
			"y": int(spot["y"]),
			"w": chosen_dims.x,
			"h": chosen_dims.y,
			"rotated": bool(spot["rotated"]),
			"attachments": {}
		})
	return true


func resize_backpack_grid(cols: int, rows: int, allow_stash_fallback: bool = false) -> bool:
	if backpack_grid.is_empty():
		backpack_grid = make_grid("backpack", cols, rows)
		return true
	var new_cols: int = maxi(1, cols)
	var new_rows: int = maxi(1, rows)
	var cur_cols: int = int(backpack_grid.get("cols", DEFAULT_BP_COLS))
	var cur_rows: int = int(backpack_grid.get("rows", DEFAULT_BP_ROWS))
	if cur_cols == new_cols and cur_rows == new_rows:
		return true

	var items: Array = backpack_grid.get("items", [])
	var needs_repack: bool = false
	for entry_var in items:
		if entry_var is Dictionary:
			var e: Dictionary = entry_var
			if int(e.get("x", 0)) + int(e.get("w", 1)) > new_cols or int(e.get("y", 0)) + int(e.get("h", 1)) > new_rows:
				needs_repack = true
				break

	if not needs_repack:
		backpack_grid["cols"] = new_cols
		backpack_grid["rows"] = new_rows
		_emit_grid_changed(backpack_grid)
		return true

	# Atomic dry-run repack before mutating backpack_grid (never smuggle to Stash during raid or delete items)
	var old_items: Array = items.duplicate(true)
	old_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var area_a: int = int(a.get("w", 1)) * int(a.get("h", 1))
		var area_b: int = int(b.get("w", 1)) * int(b.get("h", 1))
		return area_a > area_b
	)
	var test_bp: Dictionary = make_grid("backpack", new_cols, new_rows)
	var overflow: Array[Dictionary] = []
	for entry_var in old_items:
		if not (entry_var is Dictionary):
			continue
		var e: Dictionary = entry_var
		var iid: String = str(e.get("item_id", ""))
		var qty: int = int(e.get("quantity", 1))
		var atts: Dictionary = e.get("attachments", {}) as Dictionary
		var uid: String = str(e.get("uid", ""))
		var base_dims: Vector2i = get_item_dims(iid, false)
		var spot: Dictionary = find_free_spot(test_bp, base_dims.x, base_dims.y, true)
		if bool(spot.get("ok", false)):
			var rot: bool = bool(spot["rotated"])
			var d: Vector2i = get_item_dims(iid, rot)
			(test_bp["items"] as Array).append({
				"uid": uid if not uid.is_empty() else _next_uid(),
				"item_id": iid,
				"quantity": qty,
				"x": int(spot["x"]),
				"y": int(spot["y"]),
				"w": d.x,
				"h": d.y,
				"rotated": rot,
				"attachments": atts.duplicate(true)
			})
		else:
			overflow.append(e)

	if not overflow.is_empty():
		var in_raid: bool = (GameState != null and GameState.session_mode == "raid")
		if not allow_stash_fallback or in_raid:
			return false
		# Verify all overflow items actually fit in stash_grid before committing
		var test_stash: Dictionary = {
			"name": str(stash_grid.get("name", "stash")),
			"cols": int(stash_grid.get("cols", STASH_COLS)),
			"rows": int(stash_grid.get("rows", STASH_ROWS)),
			"items": (stash_grid.get("items", []) as Array).duplicate(true)
		}
		for ov in overflow:
			var ov_iid: String = str(ov.get("item_id", ""))
			var ov_dims: Vector2i = get_item_dims(ov_iid, false)
			var ov_spot: Dictionary = find_free_spot(test_stash, ov_dims.x, ov_dims.y, true)
			if not bool(ov_spot.get("ok", false)):
				return false
			var ov_rot: bool = bool(ov_spot["rotated"])
			var ov_d: Vector2i = get_item_dims(ov_iid, ov_rot)
			var ov_uid: String = str(ov.get("uid", ""))
			(test_stash["items"] as Array).append({
				"uid": ov_uid if not ov_uid.is_empty() else _next_uid(),
				"item_id": ov_iid,
				"quantity": int(ov.get("quantity", 1)),
				"x": int(ov_spot["x"]),
				"y": int(ov_spot["y"]),
				"w": ov_d.x,
				"h": ov_d.y,
				"rotated": ov_rot,
				"attachments": (ov.get("attachments", {}) as Dictionary).duplicate(true)
			})
		for ov in overflow:
			add_item_to_grid(stash_grid, str(ov.get("item_id", "")), int(ov.get("quantity", 1)), false, ov.get("attachments", {}) as Dictionary)

	backpack_grid["cols"] = new_cols
	backpack_grid["rows"] = new_rows
	items.clear()
	for packed in test_bp["items"]:
		items.append(packed)
	_emit_grid_changed(backpack_grid)
	return true


func clear_grid(grid: Dictionary) -> void:
	if grid.is_empty():
		return
	(grid["items"] as Array).clear()
	_emit_grid_changed(grid)


func count_item_in_grid(item_id: String, grid: Dictionary) -> int:
	if grid.is_empty() or item_id.is_empty():
		return 0
	var total: int = 0
	for entry_var in grid.get("items", []):
		if entry_var is Dictionary and str((entry_var as Dictionary).get("item_id", "")) == item_id:
			total += int((entry_var as Dictionary).get("quantity", 0))
	return total


func remove_by_id_in_grid(item_id: String, qty: int, grid: Dictionary) -> int:
	if grid.is_empty() or item_id.is_empty() or qty <= 0:
		return 0
	var remaining: int = qty
	var removed_total: int = 0
	var items: Array = grid.get("items", [])
	for i in range(items.size() - 1, -1, -1):
		if remaining <= 0:
			break
		var entry: Dictionary = items[i]
		if str(entry.get("item_id", "")) == item_id:
			var cur_qty: int = int(entry.get("quantity", 0))
			var take: int = mini(cur_qty, remaining)
			if take >= cur_qty:
				items.remove_at(i)
			else:
				entry["quantity"] = cur_qty - take
			remaining -= take
			removed_total += take
	if removed_total > 0:
		_emit_grid_changed(grid)
	return removed_total


func serialize_grid(grid: Dictionary) -> Dictionary:
	var out_items: Array = []
	for entry_var in grid.get("items", []):
		if entry_var is Dictionary:
			var e: Dictionary = entry_var
			var row_out: Dictionary = {
				"uid": str(e.get("uid", "")),
				"item_id": str(e.get("item_id", "")),
				"quantity": int(e.get("quantity", 1)),
				"x": int(e.get("x", 0)),
				"y": int(e.get("y", 0)),
				"rotated": bool(e.get("rotated", false)),
				"attachments": (e.get("attachments", {}) as Dictionary).duplicate(true)
			}
			if e.has("durability"):
				row_out["durability"] = float(e.get("durability", 0.0))
			if e.has("max_durability"):
				row_out["max_durability"] = float(e.get("max_durability", 0.0))
			out_items.append(row_out)
	return {
		"name": str(grid.get("name", "")),
		"cols": int(grid.get("cols", 1)),
		"rows": int(grid.get("rows", 1)),
		"items": out_items
	}


func deserialize_grid(raw: Dictionary, target_grid: Dictionary) -> void:
	if target_grid.is_empty():
		return
	var items: Array = target_grid.get("items", [])
	items.clear()
	if raw.has("cols"):
		target_grid["cols"] = maxi(1, int(raw["cols"]))
	if raw.has("rows"):
		target_grid["rows"] = maxi(1, int(raw["rows"]))

	var raw_items: Variant = raw.get("items", [])
	if not (raw_items is Array):
		_emit_grid_changed(target_grid)
		return

	for entry_var in raw_items:
		if not (entry_var is Dictionary):
			continue
		var e: Dictionary = entry_var
		var item_id: String = str(e.get("item_id", ""))
		var item: ItemData = ItemCatalog.get_item(item_id)
		var qty: int = int(e.get("quantity", 0))
		if not item or qty <= 0:
			continue
		var uid: String = str(e.get("uid", ""))
		if uid.is_empty():
			uid = _next_uid()
		_track_uid(uid)
		var rot: bool = bool(e.get("rotated", false))
		var x: int = int(e.get("x", 0))
		var y: int = int(e.get("y", 0))
		var atts: Dictionary = e.get("attachments", {}) as Dictionary
		var dims: Vector2i = get_item_dims(item_id, rot)
		if not can_place_at(target_grid, x, y, dims.x, dims.y):
			var base_dims: Vector2i = get_item_dims(item_id, false)
			var spot: Dictionary = find_free_spot(target_grid, base_dims.x, base_dims.y, true)
			if not bool(spot.get("ok", false)):
				continue
			x = int(spot["x"])
			y = int(spot["y"])
			rot = bool(spot["rotated"])
			dims = get_item_dims(item_id, rot)
		var restored_entry: Dictionary = {
			"uid": uid,
			"item_id": item_id,
			"quantity": mini(qty, item.stack_limit),
			"x": x,
			"y": y,
			"w": dims.x,
			"h": dims.y,
			"rotated": rot,
			"attachments": atts.duplicate(true)
		}
		if e.has("max_durability"):
			restored_entry["max_durability"] = float(e.get("max_durability", item.max_durability))
		if e.has("durability"):
			restored_entry["durability"] = float(e.get("durability", item.max_durability))
		ensure_entry_durability(restored_entry)
		items.append(restored_entry)
	_emit_grid_changed(target_grid)


func _emit_grid_changed(grid: Dictionary) -> void:
	if is_player_carry_grid(grid):
		_sync_legacy_mirrors()
		inventory_changed.emit()
	elif is_same(grid, stash_grid):
		_sync_legacy_mirrors()
		stash_changed.emit()


func _sync_legacy_mirrors() -> void:
	if _syncing_mirrors:
		return
	_syncing_mirrors = true

	_init_empty_slots(backpack_slots, BACKPACK_MAX_SLOTS)
	var bp_idx: int = 0
	for g_pair in [["pocket", pocket_grid], ["rig", rig_grid], ["backpack", backpack_grid]]:
		var gname: String = g_pair[0]
		var g: Dictionary = g_pair[1]
		for entry_var in g.get("items", []):
			if bp_idx >= backpack_slots.size():
				break
			if entry_var is Dictionary:
				var e: Dictionary = entry_var
				backpack_slots[bp_idx] = {
					"item_id": str(e.get("item_id", "")),
					"quantity": int(e.get("quantity", 1)),
					"_uid": str(e.get("uid", "")),
					"_grid": gname
				}
				bp_idx += 1

	_init_empty_slots(stash_slots, STASH_MAX_SLOTS)
	var st_idx: int = 0
	for entry_var in stash_grid.get("items", []):
		if st_idx >= stash_slots.size():
			break
		if entry_var is Dictionary:
			var e: Dictionary = entry_var
			stash_slots[st_idx] = {
				"item_id": str(e.get("item_id", "")),
				"quantity": int(e.get("quantity", 1)),
				"_uid": str(e.get("uid", "")),
				"_grid": "stash"
			}
			st_idx += 1

	_syncing_mirrors = false


# ---------------------------------------------------------------------------
# LEGACY COMPATIBILITY API (mirrors backed by 2D grids)
# ---------------------------------------------------------------------------

func _init_empty_slots(list: Array[Dictionary], count: int) -> void:
	list.clear()
	for _i in range(count):
		list.append({})


func can_fit_in_backpack(item_id: String, qty: int = 1) -> bool:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or qty <= 0:
		return false
	if _get_weight_scope_for_grid(backpack_grid) + item.weight_kg * float(qty) > MAX_LOADOUT_WEIGHT_KG + 0.001:
		return false
	var dims: Vector2i = get_item_dims(item_id, false)
	return bool(find_free_spot(backpack_grid, dims.x, dims.y, true).get("ok", false))


func add_item(item_id: String, qty: int, target_list: Array[Dictionary] = backpack_slots, enforce_weight: bool = true) -> int:
	if not _syncing_mirrors:
		if is_same(target_list, backpack_slots):
			return add_loot_to_player(item_id, qty)
		if is_same(target_list, stash_slots):
			return add_item_to_grid(stash_grid, item_id, qty, false)

	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or qty <= 0:
		return 0

	var remaining: int = qty
	if enforce_weight:
		var free_kg: float = maxf(0.0, MAX_LOADOUT_WEIGHT_KG - get_total_weight(target_list))
		if item.weight_kg > 0.001:
			var max_by_weight: int = int(floor((free_kg + 0.001) / item.weight_kg))
			remaining = mini(remaining, max_by_weight)
		if remaining <= 0:
			return 0

	var added: int = 0
	for i in range(target_list.size()):
		if remaining <= 0:
			break
		var slot: Dictionary = target_list[i]
		if not slot.is_empty() and str(slot.get("item_id", "")) == item_id:
			var cur_qty: int = int(slot.get("quantity", 0))
			var space: int = maxi(0, item.stack_limit - cur_qty)
			if space > 0:
				var take: int = mini(space, remaining)
				slot["quantity"] = cur_qty + take
				remaining -= take
				added += take

	for i in range(target_list.size()):
		if remaining <= 0:
			break
		if target_list[i].is_empty():
			var take: int = mini(item.stack_limit, remaining)
			target_list[i] = {"item_id": item_id, "quantity": take}
			remaining -= take
			added += take

	return added


func remove_item(slot_idx: int, qty: int = 1, target_list: Array[Dictionary] = backpack_slots) -> Dictionary:
	if slot_idx < 0 or slot_idx >= target_list.size() or qty <= 0:
		return {}
	var slot: Dictionary = target_list[slot_idx]
	if slot.is_empty():
		return {}

	if not _syncing_mirrors and (is_same(target_list, backpack_slots) or is_same(target_list, stash_slots)):
		var uid: String = str(slot.get("_uid", ""))
		var gname: String = str(slot.get("_grid", "stash" if is_same(target_list, stash_slots) else "backpack"))
		var g: Dictionary = get_grid_by_name(gname)
		if not uid.is_empty() and not g.is_empty():
			return remove_item_from_grid(g, uid, qty)

	var item_id: String = str(slot.get("item_id", ""))
	var cur_qty: int = int(slot.get("quantity", 0))
	var removed: int = mini(qty, cur_qty)
	if removed <= 0:
		return {}

	var left: int = cur_qty - removed
	if left <= 0:
		target_list[slot_idx] = {}
	else:
		slot["quantity"] = left
	return {"item_id": item_id, "quantity": removed}


func remove_by_id(item_id: String, qty: int, target_list: Array[Dictionary]) -> int:
	if not _syncing_mirrors:
		if is_same(target_list, stash_slots):
			return remove_by_id_in_grid(item_id, qty, stash_grid)
		if is_same(target_list, backpack_slots):
			var rem: int = qty
			var took: int = 0
			for g in [pocket_grid, rig_grid, backpack_grid]:
				if rem <= 0:
					break
				var r: int = remove_by_id_in_grid(item_id, rem, g)
				rem -= r
				took += r
			return took

	if item_id.is_empty() or qty <= 0:
		return 0
	var remaining: int = qty
	var removed_total: int = 0
	for i in range(target_list.size()):
		if remaining <= 0:
			break
		var slot: Dictionary = target_list[i]
		if not slot.is_empty() and str(slot.get("item_id", "")) == item_id:
			var cur_qty: int = int(slot.get("quantity", 0))
			var take: int = mini(cur_qty, remaining)
			var left: int = cur_qty - take
			if left <= 0:
				target_list[i] = {}
			else:
				slot["quantity"] = left
			remaining -= take
			removed_total += take
	return removed_total


func count_item(item_id: String, target_list: Array[Dictionary]) -> int:
	if is_same(target_list, stash_slots):
		return count_item_in_grid(item_id, stash_grid)
	if is_same(target_list, backpack_slots):
		return count_item_in_grid(item_id, pocket_grid) + count_item_in_grid(item_id, rig_grid) + count_item_in_grid(item_id, backpack_grid)
	var total: int = 0
	for slot in target_list:
		if not slot.is_empty() and str(slot.get("item_id", "")) == item_id:
			total += int(slot.get("quantity", 0))
	return total


func clear_list(target_list: Array[Dictionary]) -> void:
	if not _syncing_mirrors:
		if is_same(target_list, backpack_slots):
			clear_grid(pocket_grid)
			clear_grid(rig_grid)
			clear_grid(backpack_grid)
			return
		if is_same(target_list, stash_slots):
			clear_grid(stash_grid)
			return
	for i in range(target_list.size()):
		target_list[i] = {}


func transfer_between(from_list: Array[Dictionary], to_list: Array[Dictionary], slot_idx: int, enforce_weight_on_to: bool = false) -> bool:
	if is_same(from_list, to_list) or slot_idx < 0 or slot_idx >= from_list.size():
		return false
	var src: Dictionary = from_list[slot_idx]
	if src.is_empty():
		return false

	if not _syncing_mirrors and (is_same(from_list, backpack_slots) or is_same(from_list, stash_slots)) and (is_same(to_list, backpack_slots) or is_same(to_list, stash_slots)):
		var uid: String = str(src.get("_uid", ""))
		var fg: Dictionary = get_grid_by_name(str(src.get("_grid", "stash" if is_same(from_list, stash_slots) else "backpack")))
		var tg: Dictionary = stash_grid if is_same(to_list, stash_slots) else backpack_grid
		if not uid.is_empty() and not fg.is_empty():
			return bool(auto_transfer(uid, fg, tg, enforce_weight_on_to).get("ok", false))

	var item_id: String = str(src.get("item_id", ""))
	var qty: int = int(src.get("quantity", 0))
	if qty <= 0:
		return false

	var moved: int = add_item(item_id, qty, to_list, enforce_weight_on_to)
	if moved <= 0:
		return false

	var left: int = qty - moved
	if left <= 0:
		from_list[slot_idx] = {}
	else:
		src["quantity"] = left
	return true


func use_item(slot_idx: int) -> Dictionary:
	if slot_idx < 0 or slot_idx >= backpack_slots.size():
		return {}
	var slot: Dictionary = backpack_slots[slot_idx]
	if slot.is_empty():
		return {}
	var uid: String = str(slot.get("_uid", ""))
	var gname: String = str(slot.get("_grid", "backpack"))
	if not uid.is_empty():
		return use_grid_item(gname, uid)
	return {}


func get_total_value(list: Array[Dictionary] = backpack_slots) -> int:
	if is_same(list, stash_slots):
		return get_grid_value(stash_grid)
	if is_same(list, backpack_slots):
		return get_player_carry_value()
	var total: int = 0
	for slot in list:
		if slot.is_empty():
			continue
		var item: ItemData = ItemCatalog.get_item(str(slot.get("item_id", "")))
		if item:
			var unit_val: int = item.sell_price if item.sell_price > 0 else item.base_value
			total += unit_val * int(slot.get("quantity", 0))
	return total


func get_total_weight(list: Array[Dictionary] = backpack_slots) -> float:
	if is_same(list, stash_slots):
		return get_grid_weight(stash_grid)
	if is_same(list, backpack_slots):
		return get_player_carry_weight()
	var total: float = 0.0
	for slot in list:
		if slot.is_empty():
			continue
		var item: ItemData = ItemCatalog.get_item(str(slot.get("item_id", "")))
		if item:
			total += item.weight_kg * float(slot.get("quantity", 0))
	return total


func serialize_slots(list: Array[Dictionary]) -> Array:
	var out: Array = []
	for slot in list:
		if slot.is_empty():
			out.append(null)
		else:
			out.append({
				"item_id": str(slot.get("item_id", "")),
				"quantity": int(slot.get("quantity", 0))
			})
	return out


func deserialize_slots(raw: Array, target_list: Array[Dictionary], max_slots: int) -> void:
	_init_empty_slots(target_list, max_slots)
	var limit: int = mini(raw.size(), max_slots)
	for i in range(limit):
		var entry = raw[i]
		if entry is Dictionary:
			var item_id: String = str(entry.get("item_id", ""))
			var qty: int = int(entry.get("quantity", 0))
			var item: ItemData = ItemCatalog.get_item(item_id)
			if item and qty > 0:
				target_list[i] = {"item_id": item_id, "quantity": mini(qty, item.stack_limit)}


# ---------------------------------------------------------------------------
# PHASE 12: ARMOR & HELMET DURABILITY + REPAIR API & SMART MED LOOKUP
# ---------------------------------------------------------------------------

func ensure_entry_durability(entry: Dictionary) -> Dictionary:
	if entry.is_empty():
		return entry
	var item_id: String = str(entry.get("item_id", ""))
	var item: ItemData = ItemCatalog.get_item(item_id) if ItemCatalog else null
	if item and item.max_durability > 0.0:
		var max_d: float = float(entry.get("max_durability", item.max_durability))
		if max_d <= 0.0:
			max_d = item.max_durability
		var cur_d: float = float(entry.get("durability", max_d)) if entry.has("durability") else max_d
		entry["max_durability"] = max_d
		entry["durability"] = clampf(cur_d, 0.0, max_d)
	return entry


func _copy_durability_fields(src: Dictionary, dst: Dictionary) -> void:
	if src.is_empty() or dst.is_empty():
		return
	if src.has("max_durability"):
		dst["max_durability"] = float(src.get("max_durability", 0.0))
	if src.has("durability"):
		dst["durability"] = float(src.get("durability", 0.0))
	ensure_entry_durability(dst)


func _normalize_armor_slot(slot_name: String) -> String:
	var s: String = slot_name.to_lower().strip_edges()
	if s == "armor" or s == "slot_armor":
		return "slot_armor"
	if s == "helmet" or s == "slot_helmet":
		return "slot_helmet"
	return slot_name


func get_equipped_armor_state(slot_name: String) -> Dictionary:
	var norm_slot: String = _normalize_armor_slot(slot_name)
	var empty_state := {
		"item_id": "",
		"protection": 0.0,
		"durability": 0.0,
		"max_durability": 0.0,
		"tier": 0
	}
	if not GameState or not ItemCatalog:
		return empty_state
	var eq_var: Variant = GameState.equipment.get(norm_slot, {})
	if not (eq_var is Dictionary) or (eq_var as Dictionary).is_empty():
		return empty_state
	var eq: Dictionary = eq_var as Dictionary
	ensure_entry_durability(eq)
	var iid: String = str(eq.get("item_id", ""))
	var item: ItemData = ItemCatalog.get_item(iid)
	if not item:
		return empty_state
	var eff_key: String = "head_armor" if norm_slot == "slot_helmet" else "torso_armor"
	var base_prot: float = clampf(float(item.usable_effect.get(eff_key, 0.0)), 0.0, 0.85)
	var cur_d: float = float(eq.get("durability", item.max_durability))
	var max_d: float = float(eq.get("max_durability", item.max_durability))
	var eff_prot: float = base_prot if cur_d > 0.0 else 0.0
	return {
		"item_id": iid,
		"protection": eff_prot,
		"durability": cur_d,
		"max_durability": max_d,
		"tier": item.armor_tier
	}


func damage_equipped_armor(slot_name: String, wear_amount: float) -> Dictionary:
	var norm_slot: String = _normalize_armor_slot(slot_name)
	if not GameState or wear_amount <= 0.0:
		return {"durability": 0.0, "max_durability": 0.0, "broken": true}
	var eq_var: Variant = GameState.equipment.get(norm_slot, {})
	if not (eq_var is Dictionary) or (eq_var as Dictionary).is_empty():
		return {"durability": 0.0, "max_durability": 0.0, "broken": true}
	var eq: Dictionary = eq_var as Dictionary
	ensure_entry_durability(eq)
	var max_d: float = float(eq.get("max_durability", 0.0))
	var cur_d: float = maxf(0.0, float(eq.get("durability", max_d)) - wear_amount)
	eq["durability"] = cur_d
	inventory_changed.emit()
	if GameState:
		GameState.loadout_changed.emit()
	return {
		"durability": cur_d,
		"max_durability": max_d,
		"broken": cur_d <= 0.0
	}


func list_repairable_items() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not ItemCatalog:
		return result

	# 1. Equipped armor & helmet
	if GameState:
		for eq_slot in ["slot_armor", "slot_helmet"]:
			var eq_var: Variant = GameState.equipment.get(eq_slot, {})
			if eq_var is Dictionary and not (eq_var as Dictionary).is_empty():
				var eq: Dictionary = eq_var as Dictionary
				ensure_entry_durability(eq)
				var item: ItemData = ItemCatalog.get_item(str(eq.get("item_id", "")))
				if item and item.max_durability > 0.0:
					var cur_d: float = float(eq.get("durability", item.max_durability))
					var max_d: float = float(eq.get("max_durability", item.max_durability))
					if cur_d < max_d - 0.01:
						var cost: int = maxi(1, int(ceil((max_d - cur_d) * float(item.repair_cost_per_point))))
						result.append({
							"location": eq_slot,
							"location_label": "DIPAKAI (%s)" % ("HELM" if eq_slot == "slot_helmet" else "ARMOR"),
							"uid": str(eq.get("uid", "")),
							"item_id": item.id,
							"display_name": item.display_name,
							"durability": cur_d,
							"max_durability": max_d,
							"repair_cost": cost,
							"armor_tier": item.armor_tier
						})

	# 2. Carry grids (pocket, rig, backpack) & Stash
	var grid_defs := [
		["pocket", pocket_grid, "SAKU"],
		["rig", rig_grid, "RIG"],
		["backpack", backpack_grid, "RANSEL"],
		["stash", stash_grid, "STASH"]
	]
	for gd in grid_defs:
		var gname: String = gd[0]
		var gdict: Dictionary = gd[1]
		var glabel: String = gd[2]
		for entry_var in gdict.get("items", []):
			if not (entry_var is Dictionary):
				continue
			var e: Dictionary = entry_var as Dictionary
			ensure_entry_durability(e)
			var item2: ItemData = ItemCatalog.get_item(str(e.get("item_id", "")))
			if item2 and item2.max_durability > 0.0:
				var cur_d2: float = float(e.get("durability", item2.max_durability))
				var max_d2: float = float(e.get("max_durability", item2.max_durability))
				if cur_d2 < max_d2 - 0.01:
					var cost2: int = maxi(1, int(ceil((max_d2 - cur_d2) * float(item2.repair_cost_per_point))))
					result.append({
						"location": gname,
						"location_label": glabel,
						"uid": str(e.get("uid", "")),
						"item_id": item2.id,
						"display_name": item2.display_name,
						"durability": cur_d2,
						"max_durability": max_d2,
						"repair_cost": cost2,
						"armor_tier": item2.armor_tier
					})

	return result


func repair_item(location: String, uid: String) -> Dictionary:
	var target_entry: Dictionary = {}
	var is_equipped: bool = false
	var target_grid: Dictionary = {}

	var norm_slot: String = _normalize_armor_slot(location)
	if norm_slot in ["slot_armor", "slot_helmet"] and GameState:
		var eq_var: Variant = GameState.equipment.get(norm_slot, {})
		if eq_var is Dictionary and not (eq_var as Dictionary).is_empty():
			var eq_d: Dictionary = eq_var as Dictionary
			if uid.is_empty() or str(eq_d.get("uid", "")) == uid:
				target_entry = eq_d
				is_equipped = true
	else:
		target_grid = get_grid_by_name(location)
		if not target_grid.is_empty():
			target_entry = get_item_by_uid(target_grid, uid)

	if target_entry.is_empty():
		return {"ok": false, "message": "Item armor/helm tidak ditemukan."}

	ensure_entry_durability(target_entry)
	var item_id: String = str(target_entry.get("item_id", ""))
	var item: ItemData = ItemCatalog.get_item(item_id) if ItemCatalog else null
	if not item or item.max_durability <= 0.0:
		return {"ok": false, "message": "Item ini tidak dapat diperbaiki."}

	var cur_d: float = float(target_entry.get("durability", item.max_durability))
	var max_d: float = float(target_entry.get("max_durability", item.max_durability))
	var missing: float = maxf(0.0, max_d - cur_d)
	if missing <= 0.01:
		return {"ok": false, "message": "Durabilitas sudah penuh."}

	var cost: int = maxi(1, int(ceil(missing * float(item.repair_cost_per_point))))
	if money < cost:
		return {"ok": false, "message": "Saldo ₽ tidak cukup (%d ₽)." % cost}

	money -= cost
	var min_max_d: float = maxf(1.0, item.max_durability * 0.20)
	var new_max_d: float = maxf(min_max_d, snappedf(max_d * 0.95, 0.1))
	target_entry["max_durability"] = new_max_d
	target_entry["durability"] = new_max_d

	if is_equipped:
		if GameState:
			GameState.loadout_changed.emit()
		inventory_changed.emit()
	elif not target_grid.is_empty():
		_emit_grid_changed(target_grid)

	economy_changed.emit(money, reputation)
	if SaveManager:
		SaveManager.save_game()
	return {
		"ok": true,
		"cost": cost,
		"durability": new_max_d,
		"max_durability": new_max_d,
		"message": "Diperbaiki: %s (%.0f/%.0f) -%d ₽" % [item.display_name, new_max_d, new_max_d, cost]
	}


func find_carry_medical_by_roles(preferred_roles: Array[String]) -> Dictionary:
	var carry_grids := [["pocket", pocket_grid], ["rig", rig_grid], ["backpack", backpack_grid]]
	for role in preferred_roles:
		var r_low: String = role.to_lower()
		for gp in carry_grids:
			var gname: String = gp[0]
			var g: Dictionary = gp[1]
			for entry_var in g.get("items", []):
				if not (entry_var is Dictionary):
					continue
				var e: Dictionary = entry_var as Dictionary
				var iid: String = str(e.get("item_id", ""))
				var item: ItemData = ItemCatalog.get_item(iid) if ItemCatalog else null
				if item and item.is_consumable and item.med_role == r_low:
					return {"grid_name": gname, "uid": str(e.get("uid", "")), "item_id": iid}
	# Fallback: any medical item
	for gp2 in carry_grids:
		var gname2: String = gp2[0]
		var g2: Dictionary = gp2[1]
		for entry_var2 in g2.get("items", []):
			if not (entry_var2 is Dictionary):
				continue
			var e2: Dictionary = entry_var2 as Dictionary
			var iid2: String = str(e2.get("item_id", ""))
			var item2: ItemData = ItemCatalog.get_item(iid2) if ItemCatalog else null
			if item2 and item2.is_consumable and (item2.category == "MEDICAL" or not item2.med_role.is_empty()):
				return {"grid_name": gname2, "uid": str(e2.get("uid", "")), "item_id": iid2}
	return {}
