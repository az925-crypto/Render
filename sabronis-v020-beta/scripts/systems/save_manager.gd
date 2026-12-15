extends Node

## Serializes & restores player money, reputation, 2D Tetris Grids (Pocket, Rig, Backpack, Stash),
## 6 Dedicated Equipment Slots, Active Weapon Slot, and 8 Contracts progress to JSON (v3).
## Migrates v1/v2 saves cleanly to v3. Autoloaded as SaveManager.

signal save_completed(success: bool)

const SAVE_PATH := "user://sabronis_save.json"
const SAVE_TMP_PATH := "user://sabronis_save.tmp"
const SAVE_VERSION := 3


func _ready() -> void:
	call_deferred("_boot_load")


func _boot_load() -> void:
	if not load_game():
		if GameState:
			GameState.seed_new_profile()
		save_game()


func save_game() -> bool:
	var payload := {
		"save_version": SAVE_VERSION,
		"money": InventoryManager.money,
		"reputation": InventoryManager.reputation,
		"pocket_grid": InventoryManager.serialize_grid(InventoryManager.pocket_grid),
		"rig_grid": InventoryManager.serialize_grid(InventoryManager.rig_grid),
		"backpack_grid": InventoryManager.serialize_grid(InventoryManager.backpack_grid),
		"stash_grid": InventoryManager.serialize_grid(InventoryManager.stash_grid),
		"equipment": GameState.equipment.duplicate(true) if GameState else {},
		"active_weapon_slot": GameState.active_weapon_slot if GameState else "slot_primary",
		"active_weapon_id": GameState.active_weapon_id if GameState else "",
		"active_attachments": GameState.active_attachments.duplicate() if GameState else {},
		"contracts_state": GameState.contracts_state.duplicate(true) if GameState else {}
	}
	var json_str: String = JSON.stringify(payload, "\t")
	var f := FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("SaveManager: Could not open %s for writing." % SAVE_TMP_PATH)
		save_completed.emit(false)
		return false
	f.store_string(json_str)
	f.close()

	var abs_tmp: String = ProjectSettings.globalize_path(SAVE_TMP_PATH)
	var abs_dst: String = ProjectSettings.globalize_path(SAVE_PATH)
	var err: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		var f2 := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f2 == null:
			save_completed.emit(false)
			return false
		f2.store_string(json_str)
		f2.close()

	save_completed.emit(true)
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var raw_text: String = f.get_as_text()
	f.close()
	if raw_text.strip_edges().is_empty():
		return false

	var parsed = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("SaveManager: Corrupt save file ignored.")
		return false

	var data: Dictionary = parsed
	var ver: int = int(data.get("save_version", 1))

	if data.has("money"):
		InventoryManager.money = maxi(0, int(data["money"]))
	if data.has("reputation"):
		InventoryManager.reputation = maxi(0, int(data["reputation"]))

	if ver >= 3:
		if data.has("stash_grid") and data["stash_grid"] is Dictionary:
			InventoryManager.deserialize_grid(data["stash_grid"], InventoryManager.stash_grid)
		if data.has("backpack_grid") and data["backpack_grid"] is Dictionary:
			InventoryManager.deserialize_grid(data["backpack_grid"], InventoryManager.backpack_grid)
		if data.has("rig_grid") and data["rig_grid"] is Dictionary:
			InventoryManager.deserialize_grid(data["rig_grid"], InventoryManager.rig_grid)
		if data.has("pocket_grid") and data["pocket_grid"] is Dictionary:
			InventoryManager.deserialize_grid(data["pocket_grid"], InventoryManager.pocket_grid)

		if GameState:
			GameState._reset_equipment_dict()
			if data.has("equipment") and data["equipment"] is Dictionary:
				var raw_eq: Dictionary = data["equipment"]
				for s in GameState.EQUIP_SLOTS:
					if raw_eq.has(s) and raw_eq[s] is Dictionary and not (raw_eq[s] as Dictionary).is_empty():
						var sd: Dictionary = (raw_eq[s] as Dictionary).duplicate(true)
						var uid: String = str(sd.get("uid", ""))
						if uid.is_empty():
							uid = InventoryManager._next_uid()
							sd["uid"] = uid
						InventoryManager._track_uid(uid)
						InventoryManager.ensure_entry_durability(sd)
						GameState.equipment[s] = sd
			if data.has("active_weapon_slot"):
				GameState.active_weapon_slot = str(data.get("active_weapon_slot", "slot_primary"))
			GameState._sync_active_weapon_mirrors()
	else:
		# Migrate v1 / v2 saves cleanly to v3 2D grids & 6 equipment slots
		InventoryManager.clear_grid(InventoryManager.pocket_grid)
		InventoryManager.clear_grid(InventoryManager.rig_grid)
		InventoryManager.clear_grid(InventoryManager.backpack_grid)
		InventoryManager.clear_grid(InventoryManager.stash_grid)

		if data.has("stash_items") and data["stash_items"] is Array:
			for entry in (data["stash_items"] as Array):
				if entry is Dictionary:
					var iid: String = str(entry.get("item_id", ""))
					var qty: int = int(entry.get("quantity", 0))
					if not iid.is_empty() and qty > 0:
						InventoryManager.add_item_to_grid(InventoryManager.stash_grid, iid, qty, false)

		if data.has("backpack_items") and data["backpack_items"] is Array:
			for entry in (data["backpack_items"] as Array):
				if entry is Dictionary:
					var iid: String = str(entry.get("item_id", ""))
					var qty: int = int(entry.get("quantity", 0))
					if not iid.is_empty() and qty > 0:
						InventoryManager.add_loot_to_player(iid, qty)

		if GameState:
			GameState._reset_equipment_dict()
			var legacy_wid: String = str(data.get("active_weapon_id", "")) if ver >= 2 else ""
			var legacy_atts: Dictionary = (data.get("active_attachments", {}) as Dictionary).duplicate(true) if (ver >= 2 and data.get("active_attachments") is Dictionary) else {}

			if ver < 2:
				var min_start_rub: int = int(DataManager.get_rule("starting_money", 35000)) if DataManager else 35000
				if InventoryManager.money < min_start_rub:
					InventoryManager.money = min_start_rub
				legacy_wid = "wpn_sbr74m_base"
				legacy_atts = {"mag": "att_mag_74_30rd", "stock": "att_stock_skeleton_fold"}

			if legacy_wid.is_empty():
				# Ensure migrating operator starts with primary equipped instead of confusing empty primary
				legacy_wid = "wpn_sbr74m_base"
				legacy_atts = {"mag": "att_mag_74_30rd", "stock": "att_stock_skeleton_fold"}

			var w_item: ItemData = ItemCatalog.get_item(legacy_wid)
			var target_slot: String = "slot_pistol" if (w_item and w_item.subtype == "pistol") else "slot_primary"
			GameState.equipment[target_slot] = {
				"uid": InventoryManager._next_uid(),
				"item_id": legacy_wid,
				"attachments": legacy_atts
			}
			GameState.active_weapon_slot = target_slot
			GameState._sync_active_weapon_mirrors()

			if InventoryManager.count_item_in_grid("wpn_m92_base", InventoryManager.stash_grid) == 0 and target_slot != "slot_pistol":
				InventoryManager.add_item_to_grid(InventoryManager.stash_grid, "wpn_m92_base", 1, false)
			if InventoryManager.count_item_in_grid("loot_med_ifak_pouch", InventoryManager.rig_grid) == 0:
				InventoryManager.add_item_to_grid(InventoryManager.rig_grid, "loot_med_ifak_pouch", 1, false)
			if InventoryManager.count_item_in_grid("loot_med_bandage_roll", InventoryManager.pocket_grid) == 0:
				InventoryManager.add_item_to_grid(InventoryManager.pocket_grid, "loot_med_bandage_roll", 1, false)

		call_deferred("save_game")

	if GameState:
		if data.has("contracts_state") and data["contracts_state"] is Dictionary:
			GameState.contracts_state = (data["contracts_state"] as Dictionary).duplicate(true)
			GameState._ensure_contracts_initialized()
		GameState.loadout_changed.emit()
		GameState.contracts_changed.emit()

	InventoryManager._sync_legacy_mirrors()
	InventoryManager.inventory_changed.emit()
	InventoryManager.stash_changed.emit()
	InventoryManager.economy_changed.emit(InventoryManager.money, InventoryManager.reputation)
	return true
