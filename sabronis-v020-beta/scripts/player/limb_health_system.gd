extends Node
class_name LimbHealthSystem

## Arena Breakout-style 7-Limb Health System (Total 440 HP):
## head (35), chest (85), stomach (70), left_arm (60), right_arm (60), left_leg (65), right_leg (65).
## Tracks bleeding, fractures, blacked limbs, overflow damage, and painkiller duration.

signal limbs_changed(limbs: Dictionary, total_hp: float, total_max_hp: float)
signal status_changed(status_flags: Dictionary)
signal vital_limb_destroyed(limb_name: String)

const LIMB_ORDER: Array[String] = [
	"head",
	"chest",
	"stomach",
	"left_arm",
	"right_arm",
	"left_leg",
	"right_leg"
]

const LIMB_MAX_HP: Dictionary = {
	"head": 35.0,
	"chest": 85.0,
	"stomach": 70.0,
	"left_arm": 60.0,
	"right_arm": 60.0,
	"left_leg": 65.0,
	"right_leg": 65.0
}

const TOTAL_MAX_HP := 440.0
const BLEED_DPS := 1.8
const BLACKED_BLEED_CHEST_DPS := 1.2
const OVERFLOW_RATIO := 0.70

var limbs: Dictionary = {}
var painkiller_timer: float = 0.0
var armor_broken: bool = false
var _vital_emitted: bool = false
var _last_status_sig: String = ""


func _ready() -> void:
	reset_full_health()


func reset_full_health() -> void:
	limbs.clear()
	for lname in LIMB_ORDER:
		var mhp: float = float(LIMB_MAX_HP[lname])
		limbs[lname] = {
			"hp": mhp,
			"max_hp": mhp,
			"bleeding": false,
			"fractured": false,
			"blacked": false
		}
	painkiller_timer = 0.0
	armor_broken = false
	_vital_emitted = false
	_emit_all_changes(true)


func get_total_hp() -> float:
	var total: float = 0.0
	for lname in LIMB_ORDER:
		if limbs.has(lname):
			total += maxf(0.0, float((limbs[lname] as Dictionary).get("hp", 0.0)))
	return total


func get_total_max_hp() -> float:
	return TOTAL_MAX_HP


func get_limb(limb_name: String) -> Dictionary:
	if limbs.has(limb_name):
		return limbs[limb_name] as Dictionary
	return {}


func is_painkiller_active() -> bool:
	return painkiller_timer > 0.05


func get_broken_leg_count() -> int:
	var cnt: int = 0
	for leg in ["left_leg", "right_leg"]:
		var d: Dictionary = get_limb(leg)
		if bool(d.get("fractured", false)) or bool(d.get("blacked", false)):
			cnt += 1
	return cnt


func get_broken_arm_count() -> int:
	var cnt: int = 0
	for arm in ["left_arm", "right_arm"]:
		var d: Dictionary = get_limb(arm)
		if bool(d.get("fractured", false)) or bool(d.get("blacked", false)):
			cnt += 1
	return cnt


func has_bleeding() -> bool:
	for lname in LIMB_ORDER:
		var d: Dictionary = get_limb(lname)
		if bool(d.get("bleeding", false)):
			return true
	return false


func has_fracture() -> bool:
	for lname in LIMB_ORDER:
		var d: Dictionary = get_limb(lname)
		if bool(d.get("fractured", false)):
			return true
	return false


func has_blacked_limb() -> bool:
	for lname in LIMB_ORDER:
		var d: Dictionary = get_limb(lname)
		if bool(d.get("blacked", false)):
			return true
	return false


func set_armor_broken(is_broken: bool) -> void:
	if armor_broken == is_broken:
		return
	armor_broken = is_broken
	_emit_status_if_changed(true)


func get_status_flags() -> Dictionary:
	return {
		"bleeding": has_bleeding(),
		"fractured": has_fracture(),
		"painkiller_left": maxf(0.0, painkiller_timer),
		"armor_broken": armor_broken,
		"broken_legs": get_broken_leg_count(),
		"broken_arms": get_broken_arm_count()
	}


func resolve_limb_name(raw_zone: String) -> String:
	var z: String = raw_zone.to_lower().strip_edges()
	if limbs.has(z):
		return z
	match z:
		"torso", "body":
			return "chest" if randf() < 0.65 else "stomach"
		"limb", "extremity":
			var pool := ["left_arm", "right_arm", "left_leg", "right_leg"]
			return pool[randi() % pool.size()]
		"arm", "arms":
			return "left_arm" if randf() < 0.5 else "right_arm"
		"leg", "legs":
			return "left_leg" if randf() < 0.5 else "right_leg"
		"head":
			return "head"
		_:
			return "chest"


func apply_limb_damage(limb: String, raw_damage: float, can_bleed: bool = true, can_fracture: bool = true) -> Dictionary:
	if raw_damage <= 0.0:
		return {"limb": limb, "damage": 0.0, "vital_killed": false}
	if limbs.is_empty():
		reset_full_health()

	var target_limb: String = resolve_limb_name(limb)
	var d: Dictionary = limbs[target_limb] as Dictionary
	var was_blacked: bool = bool(d.get("blacked", false))
	var is_extremity: bool = target_limb in ["left_arm", "right_arm", "left_leg", "right_leg"]

	if was_blacked:
		_distribute_overflow_damage(raw_damage * OVERFLOW_RATIO, target_limb)
	else:
		var cur_hp: float = float(d.get("hp", 0.0))
		var new_hp: float = cur_hp - raw_damage
		if new_hp <= 0.0:
			var excess: float = -new_hp
			d["hp"] = 0.0
			d["blacked"] = true
			if is_extremity and can_fracture:
				d["fractured"] = true
			if target_limb == "head" or target_limb == "chest":
				_trigger_vital_destroyed(target_limb)
			elif excess > 0.0:
				_distribute_overflow_damage(excess * OVERFLOW_RATIO, target_limb)
		else:
			d["hp"] = new_hp

	# Status proc checks
	if can_bleed and raw_damage >= 12.0 and not bool(d.get("bleeding", false)):
		if randf() < 0.28:
			d["bleeding"] = true

	if can_fracture and is_extremity and raw_damage >= 18.0 and not bool(d.get("fractured", false)):
		if randf() < 0.25:
			d["fractured"] = true

	_emit_all_changes(false)
	return {
		"limb": target_limb,
		"damage": raw_damage,
		"vital_killed": _vital_emitted
	}


func _distribute_overflow_damage(overflow_dmg: float, exclude_limb: String) -> void:
	if overflow_dmg <= 0.01:
		return
	var alive: Array[String] = []
	for lname in LIMB_ORDER:
		if lname == exclude_limb:
			continue
		var ld: Dictionary = limbs[lname] as Dictionary
		if not bool(ld.get("blacked", false)) and float(ld.get("hp", 0.0)) > 0.0:
			alive.append(lname)
	if alive.is_empty():
		_trigger_vital_destroyed("chest")
		return
	var share: float = overflow_dmg / float(alive.size())
	for lname in alive:
		var ld: Dictionary = limbs[lname] as Dictionary
		var nhp: float = maxf(0.0, float(ld.get("hp", 0.0)) - share)
		ld["hp"] = nhp
		if nhp <= 0.0:
			ld["blacked"] = true
			if lname in ["left_arm", "right_arm", "left_leg", "right_leg"]:
				ld["fractured"] = true
			if lname == "head" or lname == "chest":
				_trigger_vital_destroyed(lname)


func _trigger_vital_destroyed(limb_name: String) -> void:
	if _vital_emitted:
		return
	_vital_emitted = true
	vital_limb_destroyed.emit(limb_name)


func _process(delta: float) -> void:
	if limbs.is_empty():
		return
	var dirty_hp: bool = false
	var dirty_status: bool = false

	if painkiller_timer > 0.0:
		var prev_sec: int = int(ceil(painkiller_timer))
		painkiller_timer = maxf(0.0, painkiller_timer - delta)
		if int(ceil(painkiller_timer)) != prev_sec or painkiller_timer <= 0.0:
			dirty_status = true

	if not _vital_emitted:
		for lname in LIMB_ORDER:
			var ld: Dictionary = limbs[lname] as Dictionary
			if not bool(ld.get("bleeding", false)):
				continue
			if bool(ld.get("blacked", false)):
				var ch: Dictionary = limbs["chest"] as Dictionary
				var ch_hp: float = maxf(0.0, float(ch.get("hp", 0.0)) - BLACKED_BLEED_CHEST_DPS * delta)
				ch["hp"] = ch_hp
				dirty_hp = true
				if ch_hp <= 0.0:
					ch["blacked"] = true
					_trigger_vital_destroyed("chest")
			else:
				var cur_hp: float = maxf(0.0, float(ld.get("hp", 0.0)) - BLEED_DPS * delta)
				ld["hp"] = cur_hp
				dirty_hp = true
				if cur_hp <= 0.0:
					ld["blacked"] = true
					if lname in ["left_arm", "right_arm", "left_leg", "right_leg"]:
						ld["fractured"] = true
					if lname == "head" or lname == "chest":
						_trigger_vital_destroyed(lname)
					dirty_status = true

	if dirty_hp:
		limbs_changed.emit(limbs.duplicate(true), get_total_hp(), TOTAL_MAX_HP)
	if dirty_status or dirty_hp:
		_emit_status_if_changed(dirty_status)


func apply_medical_effect(med_role: String, usable_effect: Dictionary = {}) -> Dictionary:
	if limbs.is_empty():
		reset_full_health()

	var role: String = med_role.to_lower().strip_edges()
	var hp_restore: float = float(usable_effect.get("hp_restore", 0.0))
	var stop_bleed: bool = bool(usable_effect.get("stop_bleed", role == "bandage"))
	var fix_fracture: bool = bool(usable_effect.get("fix_fracture", role == "splint"))
	var fix_blacked: bool = bool(usable_effect.get("fix_blacked_limb", role == "surgical"))
	var pk_sec: float = float(usable_effect.get("painkiller_sec", 0.0))
	if pk_sec <= 0.0 and role == "painkiller":
		pk_sec = 120.0

	var messages: Array[String] = []
	var did_anything: bool = false

	match role:
		"bandage":
			var stopped: int = _stop_all_bleeding()
			if stopped > 0:
				messages.append("Pendarahan dihentikan (%d)" % stopped)
				did_anything = true
			if hp_restore > 0.0:
				var healed: float = _distribute_heal(hp_restore)
				if healed > 0.1:
					messages.append("+%d HP" % int(round(healed)))
					did_anything = true
		"medkit":
			if hp_restore > 0.0:
				var healed2: float = _distribute_heal(hp_restore)
				if healed2 > 0.1:
					messages.append("+%d HP" % int(round(healed2)))
					did_anything = true
			if stop_bleed:
				var stopped2: int = _stop_all_bleeding()
				if stopped2 > 0:
					messages.append("Pendarahan dihentikan")
					did_anything = true
			if fix_fracture:
				var fixed_f: String = _fix_one_fracture()
				if not fixed_f.is_empty():
					messages.append("Tulang %s sembuh" % _limb_label(fixed_f))
					did_anything = true
		"splint":
			var fixed_limb: String = _fix_one_fracture()
			if not fixed_limb.is_empty():
				messages.append("Fraktur %s disembuhkan" % _limb_label(fixed_limb))
				did_anything = true
			else:
				return {"ok": false, "message": "Tidak ada tulang yang patah."}
		"surgical":
			var fixed_blk: String = _fix_one_blacked_limb()
			if not fixed_blk.is_empty():
				messages.append("Operasi %s berhasil (50%% HP)" % _limb_label(fixed_blk))
				did_anything = true
			elif fix_fracture:
				var fixed_f2: String = _fix_one_fracture()
				if not fixed_f2.is_empty():
					messages.append("Fraktur %s disembuhkan" % _limb_label(fixed_f2))
					did_anything = true
				else:
					return {"ok": false, "message": "Tidak ada limb rusak atau patah."}
			else:
				return {"ok": false, "message": "Tidak ada limb blacked."}
		"painkiller", "stim":
			if pk_sec > 0.0:
				painkiller_timer = maxf(painkiller_timer, pk_sec)
				messages.append("Painkiller aktif (%ds)" % int(round(painkiller_timer)))
				did_anything = true
			if hp_restore > 0.0:
				var healed3: float = _distribute_heal(hp_restore)
				if healed3 > 0.1:
					messages.append("+%d HP" % int(round(healed3)))
					did_anything = true
			if float(usable_effect.get("stamina_restore", 0.0)) > 0.0:
				did_anything = true
		_:
			if stop_bleed and _stop_all_bleeding() > 0:
				messages.append("Pendarahan dihentikan")
				did_anything = true
			if hp_restore > 0.0:
				var healed_def: float = _distribute_heal(hp_restore)
				if healed_def > 0.1:
					messages.append("+%d HP" % int(round(healed_def)))
					did_anything = true
			if pk_sec > 0.0:
				painkiller_timer = maxf(painkiller_timer, pk_sec)
				messages.append("Painkiller aktif (%ds)" % int(round(painkiller_timer)))
				did_anything = true

	if did_anything:
		_emit_all_changes(true)
		return {"ok": true, "message": ", ".join(messages) if not messages.is_empty() else "Efek medis aktif."}
	return {"ok": true, "message": "Kondisi sudah optimal."}


func _stop_all_bleeding() -> int:
	var count: int = 0
	for lname in LIMB_ORDER:
		var ld: Dictionary = limbs[lname] as Dictionary
		if bool(ld.get("bleeding", false)):
			ld["bleeding"] = false
			count += 1
	return count


func _fix_one_fracture() -> String:
	var priority := ["left_leg", "right_leg", "left_arm", "right_arm", "chest", "stomach", "head"]
	for lname in priority:
		var ld: Dictionary = limbs[lname] as Dictionary
		if bool(ld.get("fractured", false)) and not bool(ld.get("blacked", false)):
			ld["fractured"] = false
			return lname
	for lname in priority:
		var ld2: Dictionary = limbs[lname] as Dictionary
		if bool(ld2.get("fractured", false)):
			ld2["fractured"] = false
			return lname
	return ""


func _fix_one_blacked_limb() -> String:
	var priority := ["left_leg", "right_leg", "left_arm", "right_arm", "stomach", "chest", "head"]
	for lname in priority:
		var ld: Dictionary = limbs[lname] as Dictionary
		if bool(ld.get("blacked", false)):
			ld["blacked"] = false
			ld["fractured"] = false
			ld["bleeding"] = false
			ld["hp"] = float(ld.get("max_hp", 60.0)) * 0.5
			return lname
	return ""


func _distribute_heal(amount: float) -> float:
	var remaining: float = amount
	var total_healed: float = 0.0
	# Priority pass: chest & head first, then lowest ratio living limbs
	var priority_order: Array[String] = ["chest", "head"]
	var others: Array[String] = ["stomach", "left_arm", "right_arm", "left_leg", "right_leg"]
	others.sort_custom(func(a: String, b: String) -> bool:
		var da: Dictionary = limbs[a] as Dictionary
		var db: Dictionary = limbs[b] as Dictionary
		var ra: float = float(da["hp"]) / maxf(1.0, float(da["max_hp"]))
		var rb: float = float(db["hp"]) / maxf(1.0, float(db["max_hp"]))
		return ra < rb
	)
	for o in others:
		priority_order.append(o)

	for lname in priority_order:
		if remaining <= 0.01:
			break
		var ld: Dictionary = limbs[lname] as Dictionary
		if bool(ld.get("blacked", false)):
			continue
		var cur: float = float(ld.get("hp", 0.0))
		var mhp: float = float(ld.get("max_hp", 60.0))
		var missing: float = maxf(0.0, mhp - cur)
		if missing <= 0.01:
			continue
		var add: float = minf(missing, remaining)
		ld["hp"] = cur + add
		remaining -= add
		total_healed += add

	return total_healed


func _limb_label(lname: String) -> String:
	match lname:
		"head":
			return "Kepala"
		"chest":
			return "Dada"
		"stomach":
			return "Perut"
		"left_arm":
			return "Tangan Kiri"
		"right_arm":
			return "Tangan Kanan"
		"left_leg":
			return "Kaki Kiri"
		"right_leg":
			return "Kaki Kanan"
		_:
			return lname


func _emit_all_changes(force_status: bool) -> void:
	limbs_changed.emit(limbs.duplicate(true), get_total_hp(), TOTAL_MAX_HP)
	_emit_status_if_changed(force_status)


func _emit_status_if_changed(force: bool) -> void:
	var flags: Dictionary = get_status_flags()
	var sig: String = "%s|%s|%d|%s|%d|%d" % [
		str(flags["bleeding"]),
		str(flags["fractured"]),
		int(ceil(float(flags["painkiller_left"]))),
		str(flags["armor_broken"]),
		int(flags["broken_legs"]),
		int(flags["broken_arms"])
	]
	if force or sig != _last_status_sig:
		_last_status_sig = sig
		status_changed.emit(flags)
