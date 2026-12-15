extends StaticBody3D
class_name FiringRangeTarget

## Industrial steel/cardboard firing range target with hit flash and damage/distance readout.

@export var range_meters: float = 15.0

@onready var plate_mesh: MeshInstance3D = $PlateMesh
@onready var info_label: Label3D = $InfoLabel

var _flash_timer: float = 0.0
var _base_material: StandardMaterial3D
var _hit_material: StandardMaterial3D


func _ready() -> void:
	add_to_group("shootable_target")
	_base_material = StandardMaterial3D.new()
	_base_material.albedo_color = Color(0.51, 0.49, 0.43) # Dust beige #827D6E
	_base_material.roughness = 0.75
	_hit_material = StandardMaterial3D.new()
	_hit_material.albedo_color = Color(0.88, 0.35, 0.25)
	_hit_material.emission_enabled = true
	_hit_material.emission = Color(0.9, 0.3, 0.2)
	_hit_material.emission_energy_multiplier = 0.8

	if plate_mesh:
		plate_mesh.material_override = _base_material
	if info_label:
		info_label.text = "%dm TARGET" % int(range_meters)


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and plate_mesh:
			plate_mesh.material_override = _base_material


func on_bullet_hit(damage: float, _hit_pos: Vector3, distance: float) -> void:
	_flash_timer = 0.14
	if plate_mesh:
		plate_mesh.material_override = _hit_material
	if info_label:
		info_label.text = "%dm | -%d HP (%.1fm)" % [int(range_meters), int(round(damage)), distance]
