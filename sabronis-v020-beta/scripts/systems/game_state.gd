extends Node

## Manages persistent player progression (Dedicated 6 Equipment Slots, Active Loadout,
## 8 Contracts, Trader Tier, Anti-Bankruptcy Scav Kit) and Base <-> Raid <-> Extraction / KIA loop.
## Autoloaded as GameState.

signal loadout_changed
signal contracts_changed
signal raid_state_changed

const BASE_SCENE_PATH := "res://scenes/base_hideout.tscn"
const RAID_SCENE_PATH := "res://scenes/novigrad_map.tscn"
const FIRING_RANGE_SCENE_PATH := "res://scenes/world/test_firing_range.tscn"

const EQUIP_SLOTS: Array[String] = [
	"slot_primary",
	"slot_secondary",
	"slot_pistol",
	"slot_helmet",
	"slot_armor",
	"slot_backpack"
]
const WEAPON_SLOTS: Array[String] = ["slot_primary", "slot_secondary", "slot_pistol"]

# Dedicated Equipment Slots: slot_name -> {} or {"uid": String, "item_id": String, "attachments": Dictionary}
var equipment: Dictionary = {}
var active_weapon_slot: String = "slot_primary"

# Mirrored from equipment[active_weapon_slot]
var active_weapon_id: String = "wpn_sbr74m_base"
var active_attachments: Dictionary = {
	"mag": "att_mag_74_30rd",
	"stock": "att_stock_skeleton_fold"
}

# Contracts: id -> {"status": "NOT_STARTED"|"IN_PROGRESS"|"COMPLETED", "progress": int, "completions": int}
var contracts_state: Dictionary = {}

# Current session mode ("base" | "raid" | "firing_range")
var session_mode: String = "base"
var deployed_explicitly: bool = false
var raid_duration_sec: float = 1200.0
var extraction_countdown_sec: float = 8.0
var raid_time_remaining: float = 1200.0
var raid_ended: bool = false
var raid_kills: Dictionary = {}
var raid_extracted_summary: Dictionary = {}
var _raid_initial_uids: Dictionary = {}


func _ready() -> void:
	if DataManager:
		DataManager.ensure_loaded()
	raid_duration_sec = float(DataManager.get_rule("raid_duration_sec", 1200))
	extraction_countdown_sec = float(DataManager.get_rule("extraction_countdown_sec", 8.0))
	_reset_equipment_dict()
	_ensure_contracts_initialized()


func _reset_equipment_dict() -> void:
	for s in EQUIP_SLOTS:
		equipment[s] = {}


func _sync_active_weapon_mirrors() -> void:
	if not (active_weapon_slot in WEAPON_SLOTS):
		active_weapon_slot = "slot_primary"

	var slot_data: Variant = equipment.get(active_weapon_slot, {})
	if slot_data is Dictionary and not (slot_data as Dictionary).is_empty():
		var sd: Dictionary = slot_data as Dictionary
		active_weapon_id = str(sd.get("item_id", ""))
		active_attachments = (sd.get("attachments", {}) as Dictionary).duplicate(true)
	else:
		active_weapon_id = ""
		active_attachments = {}

	_sync_backpack_capacity()


func _sync_backpack_capacity() -> void:
	if not InventoryManager:
		return
	var bp_slot: Variant = equipment.get("slot_backpack", {})
	var bp_id: String = str((bp_slot as Dictionary).get("item_id", "")) if bp_slot is Dictionary else ""
	var allow_stash: bool = (session_mode != "raid")
	if bp_id == "loot_gear_tactical_backpack":
		InventoryManager.resize_backpack_grid(InventoryManager.LARGE_BP_COLS, InventoryManager.LARGE_BP_ROWS, allow_stash)
	else:
		InventoryManager.resize_backpack_grid(InventoryManager.DEFAULT_BP_COLS, InventoryManager.DEFAULT_BP_ROWS, allow_stash)


func seed_new_profile() -> void:
	InventoryManager.money = int(DataManager.get_rule("starting_money", 35000))
	InventoryManager.reputation = int(DataManager.get_rule("starting_reputation", 0))
	InventoryManager.clear_grid(InventoryManager.pocket_grid)
	InventoryManager.clear_grid(InventoryManager.rig_grid)
	InventoryManager.clear_grid(InventoryManager.backpack_grid)
	InventoryManager.clear_grid(InventoryManager.stash_grid)
	_reset_equipment_dict()

	# Pre-equip slot_primary with SBR-74M + 30rd mag + skeleton stock
	equipment["slot_primary"] = {
		"uid": InventoryManager._next_uid(),
		"item_id": "wpn_sbr74m_base",
		"attachments": {
			"mag": "att_mag_74_30rd",
			"stock": "att_stock_skeleton_fold"
		}
	}
	active_weapon_slot = "slot_primary"
	_sync_active_weapon_mirrors()

	# Starter permanent Stash gear & multi-cell showcase items (8x12)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "wpn_m92_base", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "wpn_k9_smg_base", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_gear_ballistic_helmet", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_gear_plate_carrier", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_gear_tactical_backpack", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "att_mag_pistol_15rd", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "att_optic_reddot_compact", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "att_muzzle_flashhider", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "att_grip_angled", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_med_ifak_pouch", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_med_bandage_roll", 2, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_food_canned_ration", 2, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_val_antique_watch", 1, false)
	InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "loot_val_gold_bullion", 1, false)

	# Starter field supplies in Pocket (4x1) & Rig (4x3)
	InventoryManager.add_item_to_grid(InventoryManager.pocket_grid, "loot_med_bandage_roll", 1, true)
	InventoryManager.add_item_to_grid(InventoryManager.rig_grid, "loot_med_ifak_pouch", 1, true)

	_ensure_contracts_initialized()
	loadout_changed.emit()
	contracts_changed.emit()
	InventoryManager.economy_changed.emit(InventoryManager.money, InventoryManager.reputation)


func _ensure_contracts_initialized() -> void:
	for c in DataManager.get_all_contracts():
		if c is Dictionary and c.has("id"):
			var cid: String = str(c["id"])
			if not contracts_state.has(cid):
				contracts_state[cid] = {
					"status": "NOT_STARTED",
					"progress": 0,
					"completions": 0
				}


func get_trader_tier_info() -> Dictionary:
	return DataManager.get_trader_tier_info(InventoryManager.reputation)


# ---------------------------------------------------------------------------
# ECONOMY: BUY / SELL / CONTRACTS / ANTI-BANKRUPTCY KIT
# ---------------------------------------------------------------------------

func buy_item(item_id: String, qty: int = 1) -> Dictionary:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or qty <= 0:
		return {"ok": false, "message": "Item tidak valid."}
	if item.buy_price <= 0:
		return {"ok": false, "message": "Item ini hanya bisa ditemukan di Raid (tidak dijual)."}

	# V22: All weapon & equipment tiers unlocked by default (contracts reward Roubles + Red items)

	var total_cost: int = item.buy_price * qty
	if InventoryManager.money < total_cost:
		return {"ok": false, "message": "Saldo ₽ tidak cukup (%d ₽)." % total_cost}

	# Pre-check stash capacity before deducting currency (atomic)
	var added: int = InventoryManager.add_item_to_grid(InventoryManager.stash_grid, item_id, qty, false)
	if added <= 0:
		return {"ok": false, "message": "Stash penuh! Kosongkan atau jual barang dulu."}

	var actual_cost: int = item.buy_price * added
	InventoryManager.money -= actual_cost
	InventoryManager.economy_changed.emit(InventoryManager.money, InventoryManager.reputation)
	SaveManager.save_game()
	return {"ok": true, "message": "Dibeli: %s x%d (-%d ₽)" % [item.display_name, added, actual_cost]}


func sell_item_by_uid(uid: String, qty: int = 1) -> Dictionary:
	var entry: Dictionary = InventoryManager.get_item_by_uid(InventoryManager.stash_grid, uid)
	if entry.is_empty():
		return {"ok": false, "message": "Item tidak ditemukan di Stash."}

	var item_id: String = str(entry.get("item_id", ""))
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item:
		return {"ok": false, "message": "Item tidak dikenal."}

	var atts: Dictionary = entry.get("attachments", {}) as Dictionary
	var removed: Dictionary = InventoryManager.remove_item_from_grid(InventoryManager.stash_grid, uid, qty)
	if removed.is_empty():
		return {"ok": false, "message": "Gagal menjual item."}

	var count: int = int(removed.get("quantity", 1))
	var unit_sell: int = item.sell_price if item.sell_price > 0 else int(round(float(item.buy_price) * float(DataManager.get_rule("default_sell_ratio", 0.6))))
	unit_sell = maxi(1, unit_sell)
	var mods_val: int = 0
	for att_id_var in atts.values():
		var att_item: ItemData = ItemCatalog.get_item(str(att_id_var))
		if att_item:
			var av: int = att_item.sell_price if att_item.sell_price > 0 else int(round(float(att_item.buy_price) * 0.6))
			mods_val += maxi(0, av)
	var earned: int = unit_sell * count + mods_val

	InventoryManager.money += earned
	InventoryManager.economy_changed.emit(InventoryManager.money, InventoryManager.reputation)
	SaveManager.save_game()
	return {"ok": true, "message": "Terjual: %s x%d (+%d ₽)" % [item.display_name, count, earned]}


func sell_item_from_stash(slot_idx: int, qty: int = 1) -> Dictionary:
	if slot_idx < 0 or slot_idx >= InventoryManager.stash_slots.size():
		return {"ok": false, "message": "Slot Stash tidak valid."}
	var slot: Dictionary = InventoryManager.stash_slots[slot_idx]
	if slot.is_empty():
		return {"ok": false, "message": "Slot kosong."}
	var uid: String = str(slot.get("_uid", ""))
	if not uid.is_empty():
		return sell_item_by_uid(uid, qty)
	return {"ok": false, "message": "Slot tidak valid."}


func get_contract_state(contract_id: String) -> Dictionary:
	_ensure_contracts_initialized()
	return contracts_state.get(contract_id, {"status": "NOT_STARTED", "progress": 0, "completions": 0})


func get_contract_progress(contract_id: String) -> Dictionary:
	var cfg: Dictionary = DataManager.get_contract(contract_id)
	var st: Dictionary = get_contract_state(contract_id)
	var min_rep: int = 0
	var unlocked: bool = true
	var required: int = maxi(1, int(cfg.get("required_quantity", 1)))
	var obj_type: String = str(cfg.get("objective_type", "SUPPLY")).to_upper()
	var status: String = str(st.get("status", "NOT_STARTED"))

	var current: int = 0
	if status == "COMPLETED":
		current = required
	elif obj_type == "ELIMINATION":
		current = mini(required, int(st.get("progress", 0)))
	else:
		current = mini(required, _count_contract_items_owned(cfg))

	var ready_to_claim: bool = (status == "IN_PROGRESS" and current >= required)
	return {
		"status": status,
		"current": current,
		"required": required,
		"unlocked": unlocked,
		"min_reputation": min_rep,
		"ready_to_claim": ready_to_claim,
		"completions": int(st.get("completions", 0))
	}


func _all_player_grids() -> Array[Dictionary]:
	return [
		InventoryManager.stash_grid,
		InventoryManager.pocket_grid,
		InventoryManager.rig_grid,
		InventoryManager.backpack_grid
	]


func _count_contract_items_owned(cfg: Dictionary) -> int:
	if cfg.has("target_ids") and cfg["target_ids"] is Array:
		var matched_ids: int = 0
		for tid in cfg["target_ids"]:
			var item_id: String = str(tid)
			if _count_total_owned(item_id) >= 1:
				matched_ids += 1
		return matched_ids
	elif cfg.has("target_id"):
		return _count_total_owned(str(cfg["target_id"]))
	elif cfg.has("target_category"):
		var target_cat: String = str(cfg["target_category"]).to_upper()
		var total: int = 0
		for g in _all_player_grids():
			for entry_var in g.get("items", []):
				if entry_var is Dictionary:
					total += _match_slot_category(entry_var as Dictionary, target_cat)
		return total
	return 0


func _match_slot_category(slot: Dictionary, target_cat: String) -> int:
	if slot.is_empty():
		return 0
	var item: ItemData = ItemCatalog.get_item(str(slot.get("item_id", "")))
	if item and item.category == target_cat:
		return int(slot.get("quantity", 0))
	return 0


func _count_total_owned(item_id: String) -> int:
	var total: int = 0
	for g in _all_player_grids():
		total += InventoryManager.count_item_in_grid(item_id, g)
	return total


func accept_contract(contract_id: String) -> Dictionary:
	var cfg: Dictionary = DataManager.get_contract(contract_id)
	if cfg.is_empty():
		return {"ok": false, "message": "Kontrak tidak ditemukan."}
	# V22: All contracts unlocked immediately without reputation gating

	var st: Dictionary = get_contract_state(contract_id)
	var status: String = str(st.get("status", "NOT_STARTED"))
	if status == "IN_PROGRESS":
		return {"ok": false, "message": "Kontrak sudah aktif."}
	if status == "COMPLETED" and not bool(cfg.get("is_repeatable", false)):
		return {"ok": false, "message": "Kontrak sudah selesai permanen."}

	contracts_state[contract_id] = {
		"status": "IN_PROGRESS",
		"progress": 0,
		"completions": int(st.get("completions", 0))
	}
	contracts_changed.emit()
	SaveManager.save_game()
	return {"ok": true, "message": "Kontrak diterima: %s" % str(cfg.get("title", contract_id))}


func claim_contract(contract_id: String) -> Dictionary:
	var cfg: Dictionary = DataManager.get_contract(contract_id)
	if cfg.is_empty():
		return {"ok": false, "message": "Kontrak tidak ditemukan."}
	var prog: Dictionary = get_contract_progress(contract_id)
	if not bool(prog.get("ready_to_claim", false)):
		return {"ok": false, "message": "Syarat kontrak belum lengkap (%d/%d)." % [int(prog["current"]), int(prog["required"])]}

	var reward_rub: int = int(cfg.get("reward_currency", 0))
	var reward_item_id: String = str(cfg.get("reward_item_id", ""))
	var reward_item_qty: int = maxi(1, int(cfg.get("reward_item_qty", 1)))

	# Pre-check stash space for Red reward item before consuming contract items
	if not reward_item_id.is_empty():
		var dims: Vector2i = InventoryManager.get_item_dims(reward_item_id, false)
		var chk: Dictionary = InventoryManager.find_free_spot(InventoryManager.stash_grid, dims.x, dims.y)
		if not bool(chk.get("ok", false)):
			return {"ok": false, "message": "Stash penuh! Kosongkan ruang untuk hadiah item merah."}

	var obj_type: String = str(cfg.get("objective_type", "SUPPLY")).to_upper()
	if obj_type != "ELIMINATION":
		_consume_contract_items(cfg)

	var st: Dictionary = get_contract_state(contract_id)
	var new_comp: int = int(st.get("completions", 0)) + 1

	contracts_state[contract_id] = {
		"status": "COMPLETED",
		"progress": int(prog["required"]),
		"completions": new_comp
	}
	InventoryManager.money += reward_rub
	var reward_item_msg: String = ""
	if not reward_item_id.is_empty():
		var added_rew: int = InventoryManager.add_item_to_grid(InventoryManager.stash_grid, reward_item_id, reward_item_qty, false)
		if added_rew <= 0:
			added_rew = InventoryManager.add_loot_to_player(reward_item_id, reward_item_qty)
		var rew_it: ItemData = ItemCatalog.get_item(reward_item_id) if ItemCatalog else null
		var rew_name: String = rew_it.display_name if rew_it else reward_item_id
		if added_rew > 0:
			reward_item_msg = " + %dx %s" % [added_rew, rew_name]
	InventoryManager.economy_changed.emit(InventoryManager.money, InventoryManager.reputation)
	contracts_changed.emit()
	SaveManager.save_game()
	return {"ok": true, "message": "Kontrak Selesai! +%d ₽%s" % [reward_rub, reward_item_msg]}


func _consume_contract_items(cfg: Dictionary) -> void:
	if cfg.has("target_ids") and cfg["target_ids"] is Array:
		for tid in cfg["target_ids"]:
			_consume_from_stash_then_carry(str(tid), 1)
	elif cfg.has("target_id"):
		_consume_from_stash_then_carry(str(cfg["target_id"]), int(cfg.get("required_quantity", 1)))
	elif cfg.has("target_category"):
		var target_cat: String = str(cfg["target_category"]).to_upper()
		var rem: int = int(cfg.get("required_quantity", 1))
		for g in _all_player_grids():
			var items: Array = (g.get("items", []) as Array).duplicate()
			for entry_var in items:
				if rem <= 0:
					break
				if entry_var is Dictionary:
					var e: Dictionary = entry_var as Dictionary
					if _match_slot_category(e, target_cat) > 0:
						var take: int = mini(rem, int(e.get("quantity", 0)))
						InventoryManager.remove_item_from_grid(g, str(e.get("uid", "")), take)
						rem -= take


func _consume_from_stash_then_carry(item_id: String, qty: int) -> void:
	var rem: int = qty
	for g in _all_player_grids():
		if rem <= 0:
			break
		rem -= InventoryManager.remove_by_id_in_grid(item_id, rem, g)


func has_any_weapon() -> bool:
	for s in WEAPON_SLOTS:
		var slot_d: Variant = equipment.get(s, {})
		if slot_d is Dictionary and not (slot_d as Dictionary).is_empty():
			return true
	for g in _all_player_grids():
		for entry_var in g.get("items", []):
			if entry_var is Dictionary:
				var item: ItemData = ItemCatalog.get_item(str((entry_var as Dictionary).get("item_id", "")))
				if item and item.item_type == "weapon":
					return true
	return false


func can_claim_emergency_kit() -> bool:
	if has_any_weapon():
		return false
	var thresh: int = int(DataManager.get_rule("bankruptcy_threshold", 2000))
	if InventoryManager.money <= thresh:
		return true
	var liquid_value: int = InventoryManager.money + InventoryManager.get_grid_value(InventoryManager.stash_grid) + get_total_gear_value()
	return liquid_value < 4500


func claim_emergency_scav_kit() -> Dictionary:
	if not can_claim_emergency_kit():
		return {"ok": false, "message": "Kit Darurat hanya untuk operator yang kehabisan senjata & saldo rendah."}

	var kit: Array = DataManager.get_rule("bankruptcy_free_kit", ["wpn_m92_base", "att_mag_pistol_15rd", "loot_med_bandage_roll"])
	for raw_id in kit:
		var item_id: String = str(raw_id)
		var item: ItemData = ItemCatalog.get_item(item_id)
		if not item:
			continue
		if item.item_type == "weapon" and (equipment.get("slot_pistol", {}) as Dictionary).is_empty():
			equipment["slot_pistol"] = {
				"uid": InventoryManager._next_uid(),
				"item_id": item_id,
				"attachments": {}
			}
			if active_weapon_id.is_empty():
				active_weapon_slot = "slot_pistol"
			_sync_active_weapon_mirrors()
		elif item.item_type == "attachment" and str((equipment.get("slot_pistol", {}) as Dictionary).get("item_id", "")) == "wpn_m92_base":
			var att := WeaponCatalog.get_attachment(item_id)
			var p_atts: Dictionary = (equipment["slot_pistol"] as Dictionary).get("attachments", {})
			if att and not p_atts.has(att.slot):
				p_atts[att.slot] = item_id
				(equipment["slot_pistol"] as Dictionary)["attachments"] = p_atts
				_sync_active_weapon_mirrors()
			else:
				InventoryManager.add_item_to_grid(InventoryManager.stash_grid, item_id, 1, false)
		else:
			if InventoryManager.add_loot_to_player(item_id, 1) <= 0:
				InventoryManager.add_item_to_grid(InventoryManager.stash_grid, item_id, 1, false)

	loadout_changed.emit()
	SaveManager.save_game()
	return {"ok": true, "message": "Emergency Scav Kit diterima: M92 + 15rd Mag + Bandage!"}


# ---------------------------------------------------------------------------
# DEDICATED EQUIPMENT SLOTS, LOADOUT <-> GRID & GUNSMITH API
# ---------------------------------------------------------------------------

func get_compatible_equip_slots(item_id: String) -> Array[String]:
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item:
		return []
	if item.item_type == "weapon":
		if item.subtype == "pistol":
			return ["slot_pistol"]
		return ["slot_primary", "slot_secondary"]
	if item.armor_slot == "helmet":
		return ["slot_helmet"]
	if item.armor_slot == "armor":
		return ["slot_armor"]
	match item_id:
		"loot_gear_ballistic_helmet":
			return ["slot_helmet"]
		"loot_gear_plate_carrier":
			return ["slot_armor"]
		"loot_gear_tactical_backpack":
			return ["slot_backpack"]
	return []


func equip_item(source_grid_name: String, uid: String, target_slot: String = "", source_grid_override: Dictionary = {}) -> Dictionary:
	var src_grid: Dictionary = source_grid_override if not source_grid_override.is_empty() else InventoryManager.get_grid_by_name(source_grid_name)
	if src_grid.is_empty():
		return {"ok": false, "message": "Grid sumber tidak valid.", "slot": ""}

	var entry: Dictionary = InventoryManager.get_item_by_uid(src_grid, uid)
	if entry.is_empty():
		return {"ok": false, "message": "Item tidak ditemukan.", "slot": ""}

	var item_id: String = str(entry.get("item_id", ""))
	var item: ItemData = ItemCatalog.get_item(item_id)
	var compat: Array[String] = get_compatible_equip_slots(item_id)
	if compat.is_empty():
		return {"ok": false, "message": "Item tidak dapat dipasang ke slot Equipment.", "slot": ""}

	var chosen_slot: String = ""
	if not target_slot.is_empty():
		if not (target_slot in compat):
			return {"ok": false, "message": "Slot %s tidak cocok untuk item ini." % target_slot, "slot": ""}
		chosen_slot = target_slot
	else:
		for s in compat:
			if (equipment.get(s, {}) as Dictionary).is_empty():
				chosen_slot = s
				break
		if chosen_slot.is_empty():
			chosen_slot = compat[0]

	var prev_entry: Dictionary = (equipment.get(chosen_slot, {}) as Dictionary).duplicate(true)
	var old_x: int = int(entry.get("x", 0))
	var old_y: int = int(entry.get("y", 0))
	var old_rot: bool = bool(entry.get("rotated", false))
	var new_atts: Dictionary = (entry.get("attachments", {}) as Dictionary).duplicate(true)

	# Validate MAX_LOADOUT_WEIGHT_KG before equipping from non-carry grids (Stash / Container)
	var src_is_carry: bool = InventoryManager.is_player_carry_grid(src_grid)
	var new_weight: float = InventoryManager.get_entry_weight(item_id, 1, new_atts)
	var cur_total_kg: float = get_total_gear_weight()

	var removed: Dictionary = InventoryManager.remove_item_from_grid(src_grid, uid, 1)
	if removed.is_empty():
		return {"ok": false, "message": "Gagal mengambil item.", "slot": ""}

	# If target slot already occupied, return previous item cleanly (atomic swap)
	var prev_dst_grid: Dictionary = {}
	var prev_uid_placed: String = ""
	var prev_weight: float = 0.0
	if not prev_entry.is_empty():
		var prev_id: String = str(prev_entry.get("item_id", ""))
		var prev_atts: Dictionary = prev_entry.get("attachments", {}) as Dictionary
		var prev_uid: String = str(prev_entry.get("uid", ""))
		prev_weight = InventoryManager.get_entry_weight(prev_id, 1, prev_atts)
		var placed_prev: bool = false

		# Try source grid first, then stash (if in base), then backpack
		var candidates: Array[Dictionary] = [src_grid]
		if session_mode != "raid" and not is_same(src_grid, InventoryManager.stash_grid):
			candidates.append(InventoryManager.stash_grid)
		if not is_same(src_grid, InventoryManager.backpack_grid):
			candidates.append(InventoryManager.backpack_grid)

		for dst in candidates:
			var dims: Vector2i = InventoryManager.get_item_dims(prev_id, false)
			var spot: Dictionary = InventoryManager.find_free_spot(dst, dims.x, dims.y, true)
			if bool(spot.get("ok", false)):
				var p := InventoryManager.place_item(dst, prev_id, 1, int(spot["x"]), int(spot["y"]), bool(spot["rotated"]), prev_atts, prev_uid)
				if not p.is_empty():
					InventoryManager._copy_durability_fields(prev_entry, p)
					placed_prev = true
					prev_dst_grid = dst
					prev_uid_placed = str(p.get("uid", prev_uid))
					break

		if not placed_prev:
			# Rollback removed item
			InventoryManager.place_item(src_grid, item_id, 1, old_x, old_y, old_rot, removed.get("attachments", {}) as Dictionary, uid)
			return {"ok": false, "message": "Ruang penuh untuk menukar %s!" % chosen_slot, "slot": ""}

	var prev_dst_is_carry: bool = (not prev_dst_grid.is_empty()) and InventoryManager.is_player_carry_grid(prev_dst_grid)
	var weight_delta: float = (0.0 if src_is_carry else new_weight) - (0.0 if prev_dst_is_carry else prev_weight)
	if weight_delta > 0.0 and cur_total_kg + weight_delta > InventoryManager.MAX_LOADOUT_WEIGHT_KG + 0.001:
		if not prev_dst_grid.is_empty() and not prev_uid_placed.is_empty():
			InventoryManager.remove_item_from_grid(prev_dst_grid, prev_uid_placed, 1)
		InventoryManager.place_item(src_grid, item_id, 1, old_x, old_y, old_rot, removed.get("attachments", {}) as Dictionary, uid)
		return {"ok": false, "message": "Terlalu berat! Maksimal %.0f kg." % InventoryManager.MAX_LOADOUT_WEIGHT_KG, "slot": ""}

	var new_eq_entry: Dictionary = {
		"uid": str(removed.get("uid", uid)),
		"item_id": item_id,
		"attachments": (removed.get("attachments", {}) as Dictionary).duplicate(true)
	}
	InventoryManager._copy_durability_fields(removed, new_eq_entry)
	InventoryManager.ensure_entry_durability(new_eq_entry)
	equipment[chosen_slot] = new_eq_entry

	if chosen_slot in WEAPON_SLOTS:
		var cur_active: Dictionary = equipment.get(active_weapon_slot, {}) as Dictionary
		if cur_active.is_empty() or chosen_slot == active_weapon_slot:
			active_weapon_slot = chosen_slot

	_sync_active_weapon_mirrors()
	loadout_changed.emit()
	SaveManager.save_game()
	return {"ok": true, "message": "Terpasang: %s" % (item.display_name if item else item_id), "slot": chosen_slot}


func unequip_item(slot_name: String, target_grid_name: String = "stash") -> Dictionary:
	if not equipment.has(slot_name):
		return {"ok": false, "message": "Slot tidak dikenal."}
	if target_grid_name == "stash" and session_mode == "raid":
		return {"ok": false, "message": "Tidak bisa melepas item ke Stash saat sedang Raid!"}
	var cur: Dictionary = equipment.get(slot_name, {}) as Dictionary
	if cur.is_empty():
		return {"ok": false, "message": "Slot sudah kosong."}

	var target_grid: Dictionary = InventoryManager.get_grid_by_name(target_grid_name)
	if target_grid.is_empty():
		return {"ok": false, "message": "Grid tujuan tidak valid."}

	var item_id: String = str(cur.get("item_id", ""))
	var atts: Dictionary = cur.get("attachments", {}) as Dictionary
	var uid: String = str(cur.get("uid", ""))

	# Verify backpack items still fit in 4x5 before unequipping tactical backpack
	if slot_name == "slot_backpack":
		var check_items: Array = (InventoryManager.backpack_grid.get("items", []) as Array).duplicate(true)
		if target_grid_name == "backpack":
			var d := InventoryManager.get_item_dims(item_id, false)
			check_items.append({"uid": uid, "item_id": item_id, "quantity": 1, "w": d.x, "h": d.y})
		if not InventoryManager.can_items_fit_in_dims(check_items, InventoryManager.DEFAULT_BP_COLS, InventoryManager.DEFAULT_BP_ROWS):
			return {"ok": false, "message": "Isi Backpack terlalu penuh untuk melepas Tas Besar (harus muat 4x5)!"}

	var base_dims: Vector2i = InventoryManager.get_item_dims(item_id, false)
	var spot: Dictionary = InventoryManager.find_free_spot(target_grid, base_dims.x, base_dims.y, true)
	if not bool(spot.get("ok", false)):
		return {"ok": false, "message": "%s penuh!" % target_grid_name.capitalize()}

	var placed: Dictionary = InventoryManager.place_item(
		target_grid,
		item_id,
		1,
		int(spot["x"]),
		int(spot["y"]),
		bool(spot["rotated"]),
		atts,
		uid
	)
	if placed.is_empty():
		return {"ok": false, "message": "Gagal menyimpan item ke %s." % target_grid_name.capitalize()}
	InventoryManager._copy_durability_fields(cur, placed)

	equipment[slot_name] = {}
	_sync_active_weapon_mirrors()
	loadout_changed.emit()
	SaveManager.save_game()
	return {"ok": true, "message": "Dilepas ke %s." % target_grid_name.capitalize()}


func switch_active_weapon_slot(slot_name: String) -> bool:
	if not (slot_name in WEAPON_SLOTS):
		return false
	active_weapon_slot = slot_name
	_sync_active_weapon_mirrors()
	loadout_changed.emit()
	return true


func get_all_owned_weapons() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var slot_tags := {
		"slot_primary": "PRIMARY",
		"slot_secondary": "SECONDARY",
		"slot_pistol": "PISTOL"
	}
	for s in WEAPON_SLOTS:
		var sd: Variant = equipment.get(s, {})
		if sd is Dictionary and not (sd as Dictionary).is_empty():
			var d: Dictionary = sd as Dictionary
			var wid: String = str(d.get("item_id", ""))
			var w: WeaponBaseData = WeaponCatalog.get_weapon(wid)
			var nm: String = w.display_name if w else wid
			result.append({
				"location": s,
				"uid": str(d.get("uid", "")),
				"item_id": wid,
				"attachments": (d.get("attachments", {}) as Dictionary).duplicate(true),
				"label": "[%s] %s" % [slot_tags[s], nm]
			})

	for g_pair in [
		["stash", InventoryManager.stash_grid, "STASH"],
		["backpack", InventoryManager.backpack_grid, "BACKPACK"],
		["rig", InventoryManager.rig_grid, "RIG"],
		["pocket", InventoryManager.pocket_grid, "POCKET"]
	]:
		var loc: String = g_pair[0]
		var grid: Dictionary = g_pair[1]
		var tag: String = g_pair[2]
		for entry_var in grid.get("items", []):
			if not (entry_var is Dictionary):
				continue
			var e: Dictionary = entry_var as Dictionary
			var iid: String = str(e.get("item_id", ""))
			var item: ItemData = ItemCatalog.get_item(iid)
			if item and item.item_type == "weapon":
				var w: WeaponBaseData = WeaponCatalog.get_weapon(iid)
				var nm: String = w.display_name if w else item.display_name
				result.append({
					"location": loc,
					"uid": str(e.get("uid", "")),
					"item_id": iid,
					"attachments": (e.get("attachments", {}) as Dictionary).duplicate(true),
					"label": "[%s] %s" % [tag, nm]
				})
	return result


func attach_mod_to_weapon(location: String, uid: String, mod_slot: String, att_id: String) -> Dictionary:
	var target_entry: Dictionary = {}
	var is_equipped_slot: bool = (location in WEAPON_SLOTS)
	var target_grid: Dictionary = {}

	if is_equipped_slot:
		target_entry = equipment.get(location, {}) as Dictionary
	else:
		target_grid = InventoryManager.get_grid_by_name(location)
		if not target_grid.is_empty():
			target_entry = InventoryManager.get_item_by_uid(target_grid, uid)

	if target_entry.is_empty():
		return {"ok": false, "message": "Senjata tidak ditemukan!"}

	var wid: String = str(target_entry.get("item_id", ""))
	var w_data: WeaponBaseData = WeaponCatalog.get_weapon(wid)
	if not w_data or not w_data.available_slots.has(mod_slot):
		return {"ok": false, "message": "Slot attachment tidak tersedia pada senjata ini."}

	var atts: Dictionary = (target_entry.get("attachments", {}) as Dictionary)
	var prev_att: String = str(atts.get(mod_slot, ""))
	var return_grid: Dictionary = InventoryManager.stash_grid if session_mode != "raid" else InventoryManager.backpack_grid

	if att_id.is_empty():
		if prev_att.is_empty():
			return {"ok": true, "message": "Slot sudah kosong."}
		if InventoryManager.add_item_to_grid(return_grid, prev_att, 1, false) <= 0:
			return {"ok": false, "message": "Stash/Tas penuh! Tidak bisa melepas attachment."}
		atts.erase(mod_slot)
		target_entry["attachments"] = atts
		if is_equipped_slot:
			_sync_active_weapon_mirrors()
		else:
			InventoryManager._emit_grid_changed(target_grid)
		loadout_changed.emit()
		SaveManager.save_game()
		return {"ok": true, "message": "Attachment dilepas."}

	if att_id == prev_att:
		return {"ok": true, "message": "Attachment sudah terpasang."}

	var att_data: WeaponAttachmentData = WeaponCatalog.get_attachment(att_id)
	if not att_data or att_data.slot != mod_slot or not (att_data.compatible_weapons.has(wid) or att_data.compatible_weapons.has("*")):
		return {"ok": false, "message": "Attachment tidak cocok untuk senjata ini."}

	var search_grids: Array[Dictionary] = []
	if session_mode != "raid":
		search_grids = _all_player_grids()
	else:
		search_grids.append(InventoryManager.backpack_grid)
		search_grids.append(InventoryManager.rig_grid)
		search_grids.append(InventoryManager.pocket_grid)
	var src_att_grid: Dictionary = {}
	var src_att_entry: Dictionary = {}
	for g in search_grids:
		for ev in g.get("items", []):
			if ev is Dictionary and str((ev as Dictionary).get("item_id", "")) == att_id:
				src_att_grid = g
				src_att_entry = (ev as Dictionary).duplicate(true)
				break
		if not src_att_entry.is_empty():
			break
	if src_att_entry.is_empty():
		return {"ok": false, "message": "Attachment tidak ada di Stash/Tas! Beli dulu dari Viktor."}

	var src_uid: String = str(src_att_entry.get("uid", ""))
	var src_x: int = int(src_att_entry.get("x", 0))
	var src_y: int = int(src_att_entry.get("y", 0))
	var src_rot: bool = bool(src_att_entry.get("rotated", false))
	var src_qty: int = int(src_att_entry.get("quantity", 1))
	var removed_att: Dictionary = InventoryManager.remove_item_from_grid(src_att_grid, src_uid, 1)
	if removed_att.is_empty():
		return {"ok": false, "message": "Gagal mengambil attachment dari inventaris."}

	if not prev_att.is_empty():
		var ret_candidates: Array[Dictionary] = [return_grid]
		if not is_same(src_att_grid, return_grid):
			ret_candidates.append(src_att_grid)
		for fg in search_grids:
			if not is_same(fg, return_grid) and not is_same(fg, src_att_grid):
				ret_candidates.append(fg)
		var returned_ok: bool = false
		for rg in ret_candidates:
			if InventoryManager.add_item_to_grid(rg, prev_att, 1, false) > 0:
				returned_ok = true
				break
		if not returned_ok:
			# Atomic rollback: restore removed attachment so prev_att is never deleted
			if src_qty > 1:
				InventoryManager.add_item_to_grid(src_att_grid, att_id, 1, true)
			else:
				InventoryManager.place_item(src_att_grid, att_id, 1, src_x, src_y, src_rot, {}, src_uid)
			return {"ok": false, "message": "Ruang penuh! Tidak bisa menukar attachment."}

	atts[mod_slot] = att_id
	target_entry["attachments"] = atts
	if is_equipped_slot:
		_sync_active_weapon_mirrors()
	else:
		InventoryManager._emit_grid_changed(target_grid)
	loadout_changed.emit()
	SaveManager.save_game()
	return {"ok": true, "message": "Terpasang: %s" % att_data.display_name}


func get_total_gear_value() -> int:
	var total: int = InventoryManager.get_player_carry_value()
	for s in EQUIP_SLOTS:
		var sd: Variant = equipment.get(s, {})
		if sd is Dictionary and not (sd as Dictionary).is_empty():
			var d: Dictionary = sd as Dictionary
			total += InventoryManager.get_entry_value(str(d.get("item_id", "")), 1, d.get("attachments", {}) as Dictionary)
	return total


func get_total_gear_weight() -> float:
	var total: float = InventoryManager.get_player_carry_weight()
	for s in EQUIP_SLOTS:
		var sd: Variant = equipment.get(s, {})
		if sd is Dictionary and not (sd as Dictionary).is_empty():
			var d: Dictionary = sd as Dictionary
			total += InventoryManager.get_entry_weight(str(d.get("item_id", "")), 1, d.get("attachments", {}) as Dictionary)
	return total


# Legacy wrappers kept compatible
func equip_weapon_from_stash(slot_idx: int) -> Dictionary:
	if slot_idx < 0 or slot_idx >= InventoryManager.stash_slots.size():
		return {"ok": false, "message": "Slot Stash tidak valid."}
	var slot: Dictionary = InventoryManager.stash_slots[slot_idx]
	var uid: String = str(slot.get("_uid", ""))
	if uid.is_empty():
		return {"ok": false, "message": "Slot kosong."}
	return equip_item("stash", uid)


func unequip_active_weapon_to_stash() -> Dictionary:
	return unequip_item(active_weapon_slot, "stash")


func attach_mod_from_stash(slot: String, att_id: String) -> Dictionary:
	var cur: Dictionary = equipment.get(active_weapon_slot, {}) as Dictionary
	return attach_mod_to_weapon(active_weapon_slot, str(cur.get("uid", "")), slot, att_id)


func get_owned_attachment_counts() -> Dictionary:
	var counts: Dictionary = {}
	for g in _all_player_grids():
		for entry_var in g.get("items", []):
			if not (entry_var is Dictionary):
				continue
			var e: Dictionary = entry_var as Dictionary
			var iid: String = str(e.get("item_id", ""))
			var item: ItemData = ItemCatalog.get_item(iid)
			if item and item.item_type == "attachment":
				counts[iid] = int(counts.get(iid, 0)) + int(e.get("quantity", 1))
	return counts


# ---------------------------------------------------------------------------
# EXTRACTION LOOP (BASE -> DEPLOY -> RAID -> EXTRACT / KIA -> BASE)
# ---------------------------------------------------------------------------

func deploy_to_mission(mode: String = "raid", target_scene: String = RAID_SCENE_PATH) -> void:
	session_mode = mode
	deployed_explicitly = true
	raid_duration_sec = float(DataManager.get_rule("raid_duration_sec", 1200))
	extraction_countdown_sec = float(DataManager.get_rule("extraction_countdown_sec", 8.0))
	raid_time_remaining = raid_duration_sec
	raid_ended = false
	raid_kills.clear()
	raid_extracted_summary.clear()
	_raid_initial_uids.clear()
	if InventoryManager:
		for g in [InventoryManager.pocket_grid, InventoryManager.rig_grid, InventoryManager.backpack_grid]:
			for ev in g.get("items", []):
				if ev is Dictionary:
					var u: String = str((ev as Dictionary).get("uid", ""))
					if not u.is_empty():
						_raid_initial_uids[u] = int((ev as Dictionary).get("quantity", 1))
	SaveManager.save_game()
	raid_state_changed.emit()
	var status_txt: String = "DEPLOY KE NOVIGRAD..." if mode == "raid" else "MEMUAT FIRING RANGE..."
	transition_to_scene(target_scene, status_txt)


func enter_base_hideout() -> void:
	session_mode = "base"
	deployed_explicitly = true
	raid_ended = false
	raid_kills.clear()
	SaveManager.save_game()
	raid_state_changed.emit()
	transition_to_scene(BASE_SCENE_PATH, "KEMBALI KE BASE HIDEOUT...")


var _transition_layer: CanvasLayer = null
var _transition_bg: ColorRect = null
var _transition_lbl: Label = null
var _is_transitioning: bool = false


func _ensure_transition_overlay() -> void:
	if _transition_layer != null and is_instance_valid(_transition_layer):
		return
	_transition_layer = CanvasLayer.new()
	_transition_layer.name = "SceneTransitionLayer"
	_transition_layer.layer = 120
	add_child(_transition_layer)

	_transition_bg = ColorRect.new()
	_transition_bg.name = "TransitionFadeRect"
	_transition_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_bg.color = Color(0.02, 0.025, 0.032, 1.0)
	_transition_bg.modulate.a = 0.0
	_transition_bg.visible = false
	_transition_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_layer.add_child(_transition_bg)

	_transition_lbl = Label.new()
	_transition_lbl.name = "TransitionStatusLabel"
	_transition_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_transition_lbl.offset_left = -320.0
	_transition_lbl.offset_right = 320.0
	_transition_lbl.offset_top = -32.0
	_transition_lbl.offset_bottom = 32.0
	_transition_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_transition_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_transition_lbl.text = "MEMUAT..."
	_transition_lbl.add_theme_font_size_override("font_size", 24)
	_transition_lbl.add_theme_color_override("font_color", Color("#DCE2E8"))
	_transition_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_bg.add_child(_transition_lbl)


func transition_to_scene(scene_path: String, status_text: String = "MEMUAT...") -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	_ensure_transition_overlay()

	if SabronisAudio and SabronisAudio.has_method("set_death_muffle"):
		SabronisAudio.set_death_muffle(false)

	_transition_lbl.text = status_text
	_transition_bg.visible = true
	_transition_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_transition_bg.modulate.a = 0.0

	var tw_out := create_tween()
	tw_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw_out.tween_property(_transition_bg, "modulate:a", 1.0, 0.45)
	await tw_out.finished

	await get_tree().create_timer(0.25).timeout

	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_warning("GameState.transition_to_scene failed (%d) for %s" % [err, scene_path])

	await get_tree().process_frame
	await get_tree().process_frame

	var tw_in := create_tween()
	tw_in.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw_in.tween_property(_transition_bg, "modulate:a", 0.0, 0.45)
	await tw_in.finished

	_transition_bg.visible = false
	_transition_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false


func record_npc_killed(archetype: String) -> void:
	if session_mode != "raid" or raid_ended:
		return
	raid_kills[archetype] = int(raid_kills.get(archetype, 0)) + 1

	var updated_any: bool = false
	for c in DataManager.get_all_contracts():
		if not (c is Dictionary):
			continue
		var cid: String = str(c.get("id", ""))
		if str(c.get("objective_type", "")).to_upper() == "ELIMINATION" and str(c.get("target_id", "")) == archetype:
			var st: Dictionary = get_contract_state(cid)
			if str(st.get("status", "")) == "IN_PROGRESS":
				var req: int = int(c.get("required_quantity", 1))
				st["progress"] = mini(req, int(st.get("progress", 0)) + 1)
				contracts_state[cid] = st
				updated_any = true
	if updated_any:
		contracts_changed.emit()


func complete_extraction() -> Dictionary:
	if raid_ended:
		return raid_extracted_summary
	raid_ended = true

	var secured_list: Array = []
	var total_loot_value: int = 0
	var moved_count: int = 0

	# Move extracted backpack items to permanent Stash; also tally pocket/rig raid loot & unmoved backpack items
	var stash_overflow_count: int = 0
	var bp_items: Array = (InventoryManager.backpack_grid.get("items", []) as Array).duplicate(true)
	for entry_var in bp_items:
		if not (entry_var is Dictionary):
			continue
		var e: Dictionary = entry_var as Dictionary
		var item_id: String = str(e.get("item_id", ""))
		var qty: int = int(e.get("quantity", 1))
		var atts: Dictionary = e.get("attachments", {}) as Dictionary
		var item: ItemData = ItemCatalog.get_item(item_id)
		var val: int = InventoryManager.get_entry_value(item_id, qty, atts)
		var disp: String = item.display_name if item else item_id

		var xfer: Dictionary = InventoryManager.auto_transfer(str(e.get("uid", "")), InventoryManager.backpack_grid, InventoryManager.stash_grid, false)
		var moved_to_stash: bool = bool(xfer.get("ok", false))
		if not moved_to_stash:
			stash_overflow_count += qty
		secured_list.append({
			"item_id": item_id,
			"display_name": disp,
			"quantity": qty,
			"value": val,
			"location": "stash" if moved_to_stash else "backpack"
		})
		total_loot_value += val
		moved_count += qty

	# Include loot carried out in Pocket & Rig (new raid pickups, or all if direct-launched without deploy snapshot)
	for grid_pair in [["pocket", InventoryManager.pocket_grid], ["rig", InventoryManager.rig_grid]]:
		var gname: String = str(grid_pair[0])
		var g: Dictionary = grid_pair[1] as Dictionary
		for entry_var in g.get("items", []):
			if not (entry_var is Dictionary):
				continue
			var e: Dictionary = entry_var as Dictionary
			var uid: String = str(e.get("uid", ""))
			var qty: int = int(e.get("quantity", 1))
			var gained_qty: int = qty
			if not _raid_initial_uids.is_empty() and _raid_initial_uids.has(uid):
				gained_qty = maxi(0, qty - int(_raid_initial_uids[uid]))
			if gained_qty <= 0:
				continue
			var item_id: String = str(e.get("item_id", ""))
			var atts: Dictionary = e.get("attachments", {}) as Dictionary
			var item: ItemData = ItemCatalog.get_item(item_id)
			var val: int = InventoryManager.get_entry_value(item_id, gained_qty, atts)
			var disp: String = item.display_name if item else item_id
			secured_list.append({
				"item_id": item_id,
				"display_name": disp,
				"quantity": gained_qty,
				"value": val,
				"location": gname
			})
			total_loot_value += val
			moved_count += gained_qty

	var ready_contracts: Array = []
	for c in DataManager.get_all_contracts():
		if c is Dictionary:
			var cid: String = str(c.get("id", ""))
			var prog: Dictionary = get_contract_progress(cid)
			if bool(prog.get("ready_to_claim", false)):
				ready_contracts.append(str(c.get("title", cid)))

	raid_extracted_summary = {
		"status": "EXTRACTED",
		"secured_items": secured_list,
		"total_loot_value": total_loot_value,
		"total_items_count": moved_count,
		"stash_overflow_count": stash_overflow_count,
		"kills": raid_kills.duplicate(),
		"weapon_survived": active_weapon_id,
		"ready_contracts": ready_contracts,
		"elapsed_sec": raid_duration_sec - raid_time_remaining
	}

	SaveManager.save_game()
	contracts_changed.emit()
	raid_state_changed.emit()
	return raid_extracted_summary


func trigger_kia(reason: String = "OPERATOR KILLED IN ACTION (KIA)") -> Dictionary:
	if raid_ended:
		return raid_extracted_summary
	raid_ended = true

	var lost_items: Array = []
	if bool(DataManager.get_rule("on_death_lose_raid_loadout", true)):
		for s in EQUIP_SLOTS:
			var sd: Variant = equipment.get(s, {})
			if sd is Dictionary and not (sd as Dictionary).is_empty():
				var iid: String = str((sd as Dictionary).get("item_id", ""))
				var it_eq: ItemData = ItemCatalog.get_item(iid)
				lost_items.append(it_eq.display_name if it_eq else iid)
		for g in [InventoryManager.pocket_grid, InventoryManager.rig_grid, InventoryManager.backpack_grid]:
			for entry_var in g.get("items", []):
				if entry_var is Dictionary:
					var e: Dictionary = entry_var as Dictionary
					var it: ItemData = ItemCatalog.get_item(str(e.get("item_id", "")))
					var nm: String = it.display_name if it else str(e.get("item_id", ""))
					lost_items.append("%s x%d" % [nm, int(e.get("quantity", 1))])

		InventoryManager.clear_grid(InventoryManager.pocket_grid)
		InventoryManager.clear_grid(InventoryManager.rig_grid)
		InventoryManager.clear_grid(InventoryManager.backpack_grid)
		_reset_equipment_dict()
		active_weapon_slot = "slot_primary"
		_sync_active_weapon_mirrors()
		loadout_changed.emit()

	raid_extracted_summary = {
		"status": "KIA",
		"reason": reason,
		"lost_items": lost_items,
		"stash_safe_value": InventoryManager.get_grid_value(InventoryManager.stash_grid),
		"kills": raid_kills.duplicate()
	}

	SaveManager.save_game()
	raid_state_changed.emit()
	return raid_extracted_summary
