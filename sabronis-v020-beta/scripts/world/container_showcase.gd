extends Node3D
class_name SabronisContainerShowcase

## Spawns all 7 animated LootContainers on the right side of the Firing Range,
## each pre-populated with themed loot items for live looting & animation testing.

const CONTAINER_SPACING_Z: float = 1.9

const CONTAINER_SPECS: Array = [
	{
		"id": "cont_medbox_wall",
		"name": "Wall Medbox",
		"y": 0.85,
		"items": [["loot_med_ifak_pouch", 1], ["loot_med_injector_stim", 2], ["loot_med_bandage_roll", 2]]
	},
	{
		"id": "cont_steel_safe",
		"name": "Steel Safe",
		"y": 0.0,
		"items": [["loot_val_gold_bullion", 1], ["loot_val_antique_watch", 1], ["loot_doc_encrypted_usb", 1]]
	},
	{
		"id": "cont_filing_cabinet",
		"name": "Filing Cabinet",
		"y": 0.0,
		"items": [["loot_doc_classified_folder", 1], ["loot_doc_tactical_map", 1], ["loot_doc_encrypted_usb", 2]]
	},
	{
		"id": "cont_weapon_crate",
		"name": "Weapon Crate",
		"y": 0.0,
		"items": [["loot_gear_ammo_box", 2], ["loot_gear_ballistic_helmet", 1], ["loot_gear_plate_carrier", 1]]
	},
	{
		"id": "cont_supply_crate",
		"name": "Supply Crate",
		"y": 0.0,
		"items": [["loot_food_mre_pack", 2], ["loot_food_water_canteen", 1], ["loot_elec_battery_pack", 2]]
	},
	{
		"id": "cont_industrial_locker",
		"name": "Industrial Locker",
		"y": 0.0,
		"items": [["loot_ind_toolset_box", 1], ["loot_ind_copper_coil", 2], ["loot_ind_hydraulic_valve", 1]]
	},
	{
		"id": "cont_duffel_bag",
		"name": "Tactical Duffel",
		"y": 0.0,
		"items": [["loot_elec_mil_radio", 1], ["loot_val_vintage_camera", 1], ["loot_med_trauma_case", 1]]
	}
]


func _ready() -> void:
	_spawn_containers()


func _spawn_containers() -> void:
	for i in range(CONTAINER_SPECS.size()):
		var spec: Dictionary = CONTAINER_SPECS[i]
		var cont := SabronisLootContainer.new()
		cont.name = str(spec["id"])
		cont.container_id = str(spec["id"])
		cont.display_name = str(spec["name"])
		cont.initial_items = spec["items"]
		cont.position = Vector3(0.0, float(spec["y"]), -float(i) * CONTAINER_SPACING_Z)
		cont.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		add_child(cont)

		if str(spec["id"]) == "cont_medbox_wall":
			var stand := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.18, 1.35, 0.55)
			stand.mesh = box
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.18, 0.20, 0.22)
			mat.roughness = 0.85
			stand.material_override = mat
			stand.position = Vector3(0.18, 0.675, -float(i) * CONTAINER_SPACING_Z)
			add_child(stand)
