extends Resource
class_name WeaponBaseData

## Data-driven definition for a modular base weapon in Project Sabronis.

@export var id: String = ""
@export var display_name: String = ""
@export var category: String = "Assault Rifle"
@export var caliber: String = "5.45x39mm"
@export var fire_mode: String = "auto" # "auto", "semi", "pump"
@export var supports_auto: bool = true
@export var rpm: float = 650.0
@export var base_damage: float = 38.0
@export var pellet_count: int = 1
@export var spread_deg: float = 0.25

@export_group("Base Handling Stats")
@export var base_recoil_v: float = 4.2
@export var base_recoil_h: float = 2.4
@export var base_ergo: float = 55.0
@export var base_reload_speed: float = 1.0
@export var base_noise: float = 100.0
@export var base_zoom_fov: float = 65.0
@export var base_mag_capacity: int = 30
@export var base_weight: float = 3.0

@export_group("Assets & Modularity")
@export var scene_path: String = ""
@export var available_slots: Array[String] = []
@export var default_attachments: Dictionary = {} # slot -> attachment_id
@export var hip_offset: Vector3 = Vector3(0.18, -0.16, -0.34)
@export var ads_offset: Vector3 = Vector3(0.0, -0.125, -0.26)
@export var ads_eye_relief: float = 0.28 # Distance from camera to Socket_Optic during ADS
