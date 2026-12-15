extends StaticBody3D
class_name SabronisHideoutStation

## Interactable station collider for Base Hideout workstations.
## Layer 2 matches Player's InteractionRay.

@export var station_type: String = "trader" # "trader" | "stash" | "gunsmith" | "deploy" | "generator"
@export var prompt_text: String = "Interact"


func _ready() -> void:
	collision_layer = 3
	collision_mask = 0
	add_to_group("interactable")


func get_interact_prompt() -> String:
	return prompt_text


func get_interact_info() -> Dictionary:
	return {
		"kind": "station",
		"prompt": get_interact_prompt(),
		"display_name": prompt_text,
		"item_id": "",
		"quantity": 0,
		"node": self
	}


func interact(_player: Node) -> Dictionary:
	if station_type == "generator":
		return {"ok": true, "message": "Diesel Generator: Daya Hideout stabil (100% ONLINE)."}
	return {"ok": true, "open_ui": station_type}
