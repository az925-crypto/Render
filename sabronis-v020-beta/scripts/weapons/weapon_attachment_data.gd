extends Resource
class_name WeaponAttachmentData

## Data-driven definition for a modular weapon attachment in Project Sabronis.

@export var id: String = ""
@export var display_name: String = ""
@export var slot: String = "optic" # "optic", "muzzle", "mag", "stock", "underbarrel", "tactical"
@export var compatible_weapons: Array[String] = []
@export var scene_path: String = ""

@export_group("Stat Modifiers")
@export var recoil_v_mod: float = 0.0
@export var recoil_h_mod: float = 0.0
@export var ergo_mod: float = 0.0
@export var reload_speed_mod: float = 0.0
@export var noise_mod: float = 0.0
@export var zoom_fov_override: float = 0.0 # > 0 overrides ADS FOV
@export var ads_zoom_factor: float = 1.0 # >= 2.0 triggers 2D tactical scope overlay
@export var optic_sight_height: float = 0.0 # Height from Socket_Optic to optical centerline (m)
@export var mag_capacity_override: int = 0 # > 0 overrides mag capacity
@export var weight_mod: float = 0.0
@export var ads_y_adjust: float = 0.0 # Optional optic height tweak for ADS alignment
