extends Node

## Global registry for all Project Sabronis items (v2.0.0: 92 items)
## driven by res://data/economy_items.json via DataManager.
## Autoloaded as ItemCatalog.

var items: Dictionary = {} # id -> ItemData
var item_order: Array[String] = []
var _icon_cache: Dictionary = {} # item_id -> Texture2D

const RARITY_COLORS := {
	"red": Color("#D9383A"),
	"gold": Color("#E5A93C"),
	"purple": Color("#9B59B6"),
	"white": Color("#8D98A5")
}

const DESCRIPTIONS := {
	"loot_elec_circuit_board": "High-density industrial PCB salvaged from control terminals.",
	"loot_elec_mil_radio": "Encrypted tactical VHF field transceiver.",
	"loot_elec_battery_pack": "Rechargeable lithium pack for tactical optics and comms.",
	"loot_elec_power_cell": "Sealed industrial auxiliary power module.",
	"loot_med_ifak_pouch": "Individual First Aid Kit. Restores HP and stops bleeding.",
	"loot_med_bandage_roll": "Sterile compression gauze. Stops bleeding and restores +10 HP.",
	"loot_med_injector_stim": "Combat stabilizer auto-injector. +35 HP, +50 Stamina, 90s Painkiller.",
	"loot_med_trauma_case": "Comprehensive trauma field kit. Restores +140 HP, stops bleed, fixes fracture.",
	"med_field_splint": "Foldable aluminum tactical splint. Fixes 1 fractured limb.",
	"med_cms_surgical_kit": "Compact field surgical kit. Restores 1 blacked-out limb to 50% HP.",
	"med_painkiller_bottle": "Military-grade analgesics. Suppresses limb fracture penalties for 120s.",
	"med_military_medkit": "High-capacity tactical medkit. Restores +160 HP and stops bleeding.",
	"loot_food_mre_pack": "Military field ration meal. +75 Stamina, +15 HP.",
	"loot_food_canned_ration": "Preserved protein ration tin. +35 Stamina, +5 HP.",
	"loot_food_water_canteen": "Purified field hydration canteen. +50 Stamina, -10 Stress.",
	"loot_food_water_filter": "Portable carbon filter cartridge.",
	"loot_ind_hydraulic_valve": "Heavy-duty pressure valve from refinery piping.",
	"loot_ind_copper_coil": "Spool of high-grade industrial copper wiring.",
	"loot_ind_fuel_canister": "Pressurized diesel canister for hideout generators.",
	"loot_ind_toolset_box": "Precision steel wrench & driver kit for gunsmithing.",
	"loot_doc_classified_folder": "Restricted sector deployment dossier.",
	"loot_doc_encrypted_usb": "Hardened military drive containing telemetry logs.",
	"loot_doc_tactical_map": "Marked industrial zone extraction chart.",
	"loot_val_antique_watch": "Mechanical gold-plated pocket chronograph.",
	"loot_val_gold_bullion": "Stamped 1kg bullion bar recovered from vault storage.",
	"loot_val_vintage_camera": "Collectible rangefinder camera with intact optics.",
	"loot_gear_tactical_backpack": "Modular Cordura assault pack with MOLLE webbing.",
	"loot_gear_plate_carrier": "Heavy ballistic chest rig.",
	"loot_gear_ballistic_helmet": "Composite kevlar tactical helmet.",
	"loot_gear_ammo_box": "Sealed military ammunition tin. Refills active weapon magazines."
}


func _ready() -> void:
	_register_items_from_data()


func get_item(id: String) -> ItemData:
	return items.get(id, null)


func get_icon(id: String) -> Texture2D:
	if _icon_cache.has(id):
		return _icon_cache[id] as Texture2D
	var item: ItemData = get_item(id)
	var path: String = item.icon_path if item else "res://assets/ui/thumbnails/%s.png" % id
	if not path.is_empty() and ResourceLoader.exists(path):
		var tex: Texture2D = load(path) as Texture2D
		if tex:
			_icon_cache[id] = tex
			return tex
	return null


func get_rarity_color(id: String) -> Color:
	var item: ItemData = get_item(id)
	if item:
		return item.rarity_color
	return RARITY_COLORS["white"]


func get_all_items() -> Array[ItemData]:
	var result: Array[ItemData] = []
	for id in item_order:
		result.append(items[id])
	return result


func get_loot_items() -> Array[ItemData]:
	var result: Array[ItemData] = []
	for id in item_order:
		var item: ItemData = items[id]
		if item.item_type == "loot":
			result.append(item)
	return result


func get_items_by_category(cat: String) -> Array[ItemData]:
	var result: Array[ItemData] = []
	var upper: String = cat.to_upper()
	for id in item_order:
		var item: ItemData = items[id]
		if item.category == upper:
			result.append(item)
	return result


func _register_items_from_data() -> void:
	items.clear()
	item_order.clear()
	if DataManager:
		DataManager.ensure_loaded()
	if DataManager and not DataManager.economy_items_raw.is_empty():
		for entry in DataManager.economy_items_raw:
			if entry is Dictionary:
				_add_from_dict(entry)
	else:
		push_warning("ItemCatalog: DataManager has no economy items; check res://data/economy_items.json")


func _add_from_dict(entry: Dictionary) -> void:
	var id: String = str(entry.get("id", ""))
	if id.is_empty():
		return
	var raw_cat: String = str(entry.get("category", "industrial")).to_lower()
	var item := ItemData.new()
	item.id = id
	item.display_name = str(entry.get("display_name", id))
	item.category = raw_cat.to_upper()
	item.subtype = str(entry.get("subtype", ""))
	if raw_cat == "weapon":
		item.item_type = "weapon"
	elif raw_cat == "attachment":
		item.item_type = "attachment"
	else:
		item.item_type = "loot"

	item.buy_price = int(entry.get("buy_price", 0))
	item.sell_price = int(entry.get("sell_price", 0))
	item.base_value = item.sell_price if item.sell_price > 0 else item.buy_price
	item.trader_tier = int(entry.get("trader_tier", 0))
	item.stack_limit = maxi(1, int(entry.get("stack_limit", 1)))
	item.weight_kg = float(entry.get("weight_kg", 0.5))
	item.grid_w = int(entry.get("grid_w", 1))
	item.grid_h = int(entry.get("grid_h", 1))
	item.caliber = str(entry.get("caliber", ""))
	item.model_path = str(entry.get("glb_path", "res://assets/props/loot/%s.glb" % id))
	item.rarity = str(entry.get("rarity", "white")).to_lower()
	var hex: String = str(entry.get("rarity_color", ""))
	if not hex.is_empty() and Color.html_is_valid(hex):
		item.rarity_color = Color.html(hex)
	else:
		item.rarity_color = RARITY_COLORS.get(item.rarity, RARITY_COLORS["white"])
	item.icon_path = str(entry.get("icon_path", "res://assets/ui/thumbnails/%s.png" % id))

	# Phase 11 & 12 v2.0.0 fields
	item.armor_slot = str(entry.get("armor_slot", "")).to_lower()
	item.armor_tier = int(entry.get("armor_tier", 0))
	item.max_durability = float(entry.get("max_durability", 0.0))
	item.repair_cost_per_point = int(entry.get("repair_cost_per_point", 120))
	item.med_role = str(entry.get("med_role", "")).to_lower()
	item.use_time_sec = float(entry.get("use_time_sec", 3.0))
	item.inspect_cinematic = bool(entry.get("inspect_cinematic", false))

	var desc: String = str(DESCRIPTIONS.get(id, ""))
	if desc.is_empty():
		if item.item_type == "weapon":
			desc = "%s (%s) — Modular combat firearm." % [item.subtype.replace("_", " ").capitalize(), item.caliber]
		elif item.item_type == "attachment":
			desc = "Modular weapon %s attachment." % item.subtype.replace("_", " ")
		elif not item.armor_slot.is_empty():
			desc = "Tier %d %s (Durability %d)." % [item.armor_tier, item.armor_slot.capitalize(), int(item.max_durability)]
		else:
			desc = "%s item (%s)." % [item.display_name, item.category.capitalize()]
	item.description = desc

	if entry.has("usable_effect") and entry["usable_effect"] is Dictionary:
		var eff: Dictionary = entry["usable_effect"]
		item.usable_effect = eff.duplicate(true)
		if raw_cat in ["medical", "food"] or not item.med_role.is_empty() or eff.has("refill_mags"):
			item.is_consumable = true
			item.heal_hp = float(eff.get("hp_restore", 0.0))
			item.restore_stamina = float(eff.get("stamina_restore", 0.0))
			item.refill_mags = int(eff.get("refill_mags", 0))
			if eff.has("tremor_suppress_sec") or eff.has("painkiller_sec"):
				item.reduce_stress = 50.0
			elif eff.has("stamina_regen_sec"):
				item.reduce_stress = 10.0

	items[id] = item
	item_order.append(id)
