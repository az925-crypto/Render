extends Node
class_name SabronisOperatorStress

## Tracks operator combat stress (0..100) and tremor tier (0..3),
## tuned for trained-operator pacing (~1 full mag before Tier 1).

signal stress_changed(stress: float, tier: int)
signal tier_changed(new_tier: int, old_tier: int)

const RECOVERY_DELAY_SEC := 2.0
const RECOVERY_RATE_STAND := 4.5
const RECOVERY_RATE_CROUCH := 6.5

var stress: float = 0.0
var tremor_tier: int = 0
var is_crouching: bool = false

var _recovery_timer: float = 0.0
var _burst_heat: float = 0.0
var _time_since_last_shot: float = 10.0


func _process(delta: float) -> void:
	_time_since_last_shot += delta
	_burst_heat = maxf(0.0, _burst_heat - delta * 1.1)

	if _recovery_timer > 0.0:
		_recovery_timer -= delta
		return

	if stress > 0.0:
		var rate: float = RECOVERY_RATE_CROUCH if is_crouching else RECOVERY_RATE_STAND
		stress = maxf(0.0, stress - rate * delta)
		_update_tier_and_emit()


func register_shot(weapon_data: WeaponBaseData) -> void:
	if not weapon_data:
		return

	var base_gain: float = 1.1
	match weapon_data.id:
		"wpn_m92_base":
			base_gain = 0.8
		"wpn_k9_smg_base":
			base_gain = 0.6
		"wpn_sbr74m_base", "wpn_w416_base":
			base_gain = 1.1
		"wpn_dmr12_base":
			base_gain = 2.4
		"wpn_v870_shotgun_base":
			base_gain = 3.2

	if _time_since_last_shot < 0.35:
		_burst_heat = minf(1.0, _burst_heat + 0.08)
	else:
		_burst_heat = maxf(0.0, _burst_heat - 0.35)

	# Cap burst multiplier at 1.35x when firing rapidly without pause
	var burst_mult: float = 1.0 + _burst_heat * 0.35
	stress = clampf(stress + base_gain * burst_mult, 0.0, 100.0)
	_time_since_last_shot = 0.0
	_recovery_timer = RECOVERY_DELAY_SEC
	_update_tier_and_emit()


func add_stress(amount: float) -> void:
	if amount <= 0.0:
		return
	stress = clampf(stress + amount, 0.0, 100.0)
	_recovery_timer = RECOVERY_DELAY_SEC
	_update_tier_and_emit()


func reduce_stress(amount: float) -> void:
	if amount <= 0.0:
		return
	stress = maxf(0.0, stress - amount)
	_update_tier_and_emit()


func get_tier_label() -> String:
	match tremor_tier:
		1:
			return "TREMOR I"
		2:
			return "TREMOR II"
		3:
			return "TREMOR III"
		_:
			return "CALM"


func _compute_tier(value: float) -> int:
	if value >= 85.0:
		return 3
	elif value >= 65.0:
		return 2
	elif value >= 35.0:
		return 1
	return 0


func _update_tier_and_emit() -> void:
	var new_tier: int = _compute_tier(stress)
	var old_tier: int = tremor_tier
	tremor_tier = new_tier
	stress_changed.emit(stress, tremor_tier)
	if new_tier != old_tier:
		tier_changed.emit(new_tier, old_tier)
