extends StaticBody3D
class_name SabronisBoneHitbox

## Per-bone hitbox attached via BoneAttachment3D, forwarding directional bullet
## hits with anatomical damage multipliers to the owning SabronisNPCAgent.

var owner_npc: Node = null
var bone_name: String = "Chest"
var damage_multiplier: float = 1.0


func on_bullet_hit(damage: float, hit_pos: Vector3, distance: float) -> void:
	if owner_npc and owner_npc.has_method("take_bullet_hit"):
		var dir: Vector3 = -global_transform.basis.z
		owner_npc.call("take_bullet_hit", damage * damage_multiplier, hit_pos, dir, bone_name, 1.0, distance)


func on_bullet_hit_ballistic(damage: float, hit_pos: Vector3, hit_dir: Vector3, caliber_scale: float, distance: float) -> Dictionary:
	if owner_npc and owner_npc.has_method("take_bullet_hit"):
		var res: Variant = owner_npc.call("take_bullet_hit", damage * damage_multiplier, hit_pos, hit_dir, bone_name, caliber_scale, distance)
		if res is Dictionary:
			return res as Dictionary
	return {"bone": bone_name, "damage": damage * damage_multiplier, "is_headshot": bone_name == "Head"}
