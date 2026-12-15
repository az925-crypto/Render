extends StaticBody3D
class_name SabronisInteractProxy

## Lightweight reusable interaction proxy for NPCs (Trader & Lootable Corpse)
## and directly lootable dropped NPC weapons on the floor.

var target_npc: Node = null
var pickup_item_id: String = ""
var pickup_quantity: int = 1
var pickup_attachments: Dictionary = {}
var pickup_owner_body: Node = null


func get_interact_prompt() -> String:
	if not pickup_item_id.is_empty():
		var item: ItemData = ItemCatalog.get_item(pickup_item_id) if ItemCatalog else null
		var title: String = item.display_name if item else pickup_item_id
		return "Ambil %s" % title
	if target_npc and target_npc.has_method("get_interact_prompt"):
		return str(target_npc.call("get_interact_prompt"))
	return "Interact"


func get_interact_info() -> Dictionary:
	if not pickup_item_id.is_empty():
		var item: ItemData = ItemCatalog.get_item(pickup_item_id) if ItemCatalog else null
		var title: String = item.display_name if item else pickup_item_id
		return {
			"kind": "loot",
			"prompt": get_interact_prompt(),
			"display_name": title,
			"item_id": pickup_item_id,
			"quantity": pickup_quantity,
			"node": self
		}
	var prompt: String = get_interact_prompt()
	return {
		"kind": "npc",
		"prompt": prompt,
		"display_name": prompt,
		"item_id": "",
		"quantity": 0,
		"node": self
	}


func _try_equip_empty_weapon_slot(item_id: String) -> bool:
	if not GameState or not ItemCatalog or not InventoryManager:
		return false
	var item: ItemData = ItemCatalog.get_item(item_id)
	if not item or item.item_type != "weapon":
		return false
	var max_kg: float = float(InventoryManager.get("MAX_LOADOUT_WEIGHT_KG")) if InventoryManager.get("MAX_LOADOUT_WEIGHT_KG") != null else 70.0
	if GameState.get_total_gear_weight() + item.weight_kg > max_kg + 0.001:
		return false
	var compat: Array[String] = GameState.get_compatible_equip_slots(item_id)
	for sl in compat:
		var existing: Variant = GameState.equipment.get(sl, {})
		if not (existing is Dictionary) or (existing as Dictionary).is_empty():
			var new_uid: String = InventoryManager._next_uid() if InventoryManager.has_method("_next_uid") else ("wpn_%d" % Time.get_ticks_usec())
			var resolved_atts: Dictionary = pickup_attachments.duplicate(true)
			if resolved_atts.is_empty() and WeaponCatalog and WeaponCatalog.has_method("get_default_attachments"):
				resolved_atts = WeaponCatalog.get_default_attachments(item_id)
			GameState.equipment[sl] = {
				"uid": new_uid,
				"item_id": item_id,
				"attachments": resolved_atts
			}
			if GameState.active_weapon_id.is_empty():
				GameState.active_weapon_slot = sl
			GameState._sync_active_weapon_mirrors()
			GameState.loadout_changed.emit()
			return true
	return false


func interact(player: Node) -> Dictionary:
	if not pickup_item_id.is_empty():
		var item: ItemData = ItemCatalog.get_item(pickup_item_id) if ItemCatalog else null
		var title: String = item.display_name if item else pickup_item_id
		var added: int = 0
		var equipped_direct: bool = false
		# For dropped weapons, equip directly into an empty weapon slot first, else store in carry grid
		if item and item.item_type == "weapon" and pickup_quantity == 1:
			equipped_direct = _try_equip_empty_weapon_slot(pickup_item_id)
		if not equipped_direct:
			var resolved_atts: Dictionary = pickup_attachments.duplicate(true)
			if resolved_atts.is_empty() and item and item.item_type == "weapon" and WeaponCatalog and WeaponCatalog.has_method("get_default_attachments"):
				resolved_atts = WeaponCatalog.get_default_attachments(pickup_item_id)
			added = InventoryManager.add_loot_to_player(pickup_item_id, pickup_quantity, resolved_atts) if InventoryManager else 0
		if not equipped_direct and added <= 0 and pickup_quantity == 1:
			equipped_direct = _try_equip_empty_weapon_slot(pickup_item_id)
		if added >= pickup_quantity or equipped_direct:
			if SabronisAudio:
				SabronisAudio.play_sfx("sfx_loot_pickup", -2.0, 0.95, 1.05)
			if is_instance_valid(pickup_owner_body):
				pickup_owner_body.queue_free()
			queue_free()
			var verb: String = "Slot Senjata" if equipped_direct else "Tas"
			return {"ok": true, "message": "+1 %s (%s)" % [title, verb]}
		return {"ok": false, "message": "Tas / Slot senjata penuh atau terlalu berat!"}
	if target_npc and target_npc.has_method("interact"):
		return target_npc.call("interact", player)
	return {"ok": false}
