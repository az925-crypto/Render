extends Resource
class_name ItemData

## Data-driven definition for weapons, attachments, loot, medical, food, intel, valuables, and gear.

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: String = "INDUSTRIAL" # WEAPON, ATTACHMENT, ELECTRONICS, MEDICAL, FOOD, INDUSTRIAL, DOCUMENTS, VALUABLES, GEAR
@export var subtype: String = ""
@export var item_type: String = "loot" # weapon, attachment, loot
@export var base_value: int = 100
@export var buy_price: int = 0
@export var sell_price: int = 60
@export var trader_tier: int = 0
@export var stack_limit: int = 1
@export var weight_kg: float = 0.5
@export var grid_w: int = 1
@export var grid_h: int = 1
@export var caliber: String = ""
@export var model_path: String = ""
@export var rarity: String = "white"
@export var rarity_color: Color = Color("#8D98A5")
@export var icon_path: String = ""

@export_group("Consumable Effects")
@export var is_consumable: bool = false
@export var heal_hp: float = 0.0
@export var reduce_stress: float = 0.0
@export var restore_stamina: float = 0.0
@export var refill_mags: int = 0
@export var usable_effect: Dictionary = {}

@export_group("Armor & Medical v2")
@export var armor_slot: String = "" # "armor" | "helmet" | ""
@export var armor_tier: int = 0
@export var max_durability: float = 0.0
@export var repair_cost_per_point: int = 120
@export var med_role: String = "" # "bandage" | "medkit" | "splint" | "surgical" | "painkiller" | "stim" | ""
@export var use_time_sec: float = 3.0
@export var inspect_cinematic: bool = false
