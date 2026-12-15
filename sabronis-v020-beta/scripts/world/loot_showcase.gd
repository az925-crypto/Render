extends Node3D
class_name SabronisLootShowcase

## Spawns all 26 Batch-2 loot items as real pickupable SabronisLootObject nodes
## on the firing range floor (y = 0.0) organized into 4 category rows.

const ITEM_SPACING_X: float = 0.60
const ROW_SPACING_Z: float = 1.35

const SHOWCASE_ROWS: Array = [
	{
		"header": "ROW 1: ELECTRONICS & MEDICAL",
		"items": [
			"loot_elec_battery_pack",
			"loot_elec_circuit_board",
			"loot_elec_mil_radio",
			"loot_elec_power_cell",
			"loot_med_bandage_roll",
			"loot_med_ifak_pouch",
			"loot_med_injector_stim",
			"loot_med_trauma_case"
		]
	},
	{
		"header": "ROW 2: FOOD & INDUSTRIAL",
		"items": [
			"loot_food_canned_ration",
			"loot_food_mre_pack",
			"loot_food_water_canteen",
			"loot_food_water_filter",
			"loot_ind_copper_coil",
			"loot_ind_fuel_canister",
			"loot_ind_hydraulic_valve",
			"loot_ind_toolset_box"
		]
	},
	{
		"header": "ROW 3: DOCUMENTS & VALUABLES",
		"items": [
			"loot_doc_classified_folder",
			"loot_doc_encrypted_usb",
			"loot_doc_tactical_map",
			"loot_val_antique_watch",
			"loot_val_gold_bullion",
			"loot_val_vintage_camera"
		]
	},
	{
		"header": "ROW 4: TACTICAL GEAR",
		"items": [
			"loot_gear_ammo_box",
			"loot_gear_ballistic_helmet",
			"loot_gear_plate_carrier",
			"loot_gear_tactical_backpack"
		]
	}
]


func _ready() -> void:
	_build_showcase()


func _build_showcase() -> void:
	for row_idx in range(SHOWCASE_ROWS.size()):
		var row_data: Dictionary = SHOWCASE_ROWS[row_idx]
		var z_pos: float = -float(row_idx) * ROW_SPACING_Z

		var header_lbl := Label3D.new()
		header_lbl.text = str(row_data["header"])
		header_lbl.position = Vector3(-0.75, 0.25, z_pos)
		header_lbl.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		header_lbl.pixel_size = 0.0045
		header_lbl.font_size = 28
		header_lbl.outline_size = 5
		header_lbl.modulate = Color(0.90, 0.84, 0.65)
		add_child(header_lbl)

		var items: Array = row_data["items"]
		for col_idx in range(items.size()):
			var item_id: String = str(items[col_idx])
			var x_pos: float = float(col_idx) * ITEM_SPACING_X

			var loot := SabronisLootObject.new()
			loot.name = item_id
			loot.item_id = item_id
			loot.quantity = 1
			loot.show_label = true
			loot.position = Vector3(x_pos, 0.0, z_pos)
			add_child(loot)
