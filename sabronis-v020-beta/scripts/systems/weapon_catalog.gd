extends Node

## Global registry for all 6 modular Base Weapons and 26 Attachments.
## Autoloaded as WeaponCatalog.

var weapons: Dictionary = {} # id -> WeaponBaseData
var weapon_order: Array[String] = []
var attachments: Dictionary = {} # id -> WeaponAttachmentData
var attachment_order: Array[String] = []

const SLOT_ORDER: Array[String] = ["optic", "muzzle", "mag", "stock", "underbarrel", "tactical"]
const SLOT_LABELS: Dictionary = {
	"optic": "Optic",
	"muzzle": "Muzzle",
	"mag": "Magazine",
	"stock": "Stock",
	"underbarrel": "Underbarrel",
	"tactical": "Tactical"
}


func _ready() -> void:
	_register_weapons()
	_register_attachments()


func get_weapon(id: String) -> WeaponBaseData:
	return weapons.get(id, null)


func get_all_weapons() -> Array[WeaponBaseData]:
	var result: Array[WeaponBaseData] = []
	for id in weapon_order:
		result.append(weapons[id])
	return result


func get_attachment(id: String) -> WeaponAttachmentData:
	return attachments.get(id, null)


func get_compatible_attachments(weapon_id: String, slot: String) -> Array[WeaponAttachmentData]:
	var result: Array[WeaponAttachmentData] = []
	for id in attachment_order:
		var att: WeaponAttachmentData = attachments[id]
		if att.slot == slot and (att.compatible_weapons.has(weapon_id) or att.compatible_weapons.has("*")):
			result.append(att)
	return result


func _add_weapon(
	id: String,
	display_name: String,
	category: String,
	caliber: String,
	fire_mode: String,
	rpm: float,
	dmg: float,
	rec_v: float,
	rec_h: float,
	ergo: float,
	noise: float,
	mag_cap: int,
	weight: float,
	slots: Array,
	defaults: Dictionary,
	pellets: int = 1,
	spread: float = 0.25
) -> void:
	var w := WeaponBaseData.new()
	w.id = id
	w.display_name = display_name
	w.category = category
	w.caliber = caliber
	w.fire_mode = fire_mode
	w.supports_auto = (fire_mode == "auto")
	w.rpm = rpm
	w.base_damage = dmg
	w.pellet_count = pellets
	w.spread_deg = spread
	w.base_recoil_v = rec_v
	w.base_recoil_h = rec_h
	w.base_ergo = ergo
	w.base_reload_speed = 1.0
	w.base_noise = noise
	w.base_zoom_fov = 65.0
	w.base_mag_capacity = mag_cap
	w.base_weight = weight
	w.scene_path = "res://assets/props/weapons/bases/%s.glb" % id
	w.available_slots.assign(slots)
	w.default_attachments = defaults
	w.ads_eye_relief = 0.24 if id == "wpn_m92_base" else (0.26 if id == "wpn_k9_smg_base" else (0.30 if id == "wpn_dmr12_base" else 0.28))
	weapons[id] = w
	weapon_order.append(id)


func _add_att(
	id: String,
	display_name: String,
	slot: String,
	compat: Array,
	rec_v: float = 0.0,
	rec_h: float = 0.0,
	ergo: float = 0.0,
	reload: float = 0.0,
	noise: float = 0.0,
	fov: float = 0.0,
	mag_cap: int = 0,
	weight: float = 0.15,
	zoom_factor: float = 1.0,
	sight_height: float = 0.0
) -> void:
	var a := WeaponAttachmentData.new()
	a.id = id
	a.display_name = display_name
	a.slot = slot
	a.compatible_weapons.assign(compat)
	a.scene_path = "res://assets/props/weapons/attachments/%s.glb" % id
	a.recoil_v_mod = rec_v
	a.recoil_h_mod = rec_h
	a.ergo_mod = ergo
	a.reload_speed_mod = reload
	a.noise_mod = noise
	a.zoom_fov_override = fov
	a.ads_zoom_factor = zoom_factor
	a.optic_sight_height = sight_height
	a.mag_capacity_override = mag_cap
	a.weight_mod = weight
	attachments[id] = a
	attachment_order.append(id)


func _register_weapons() -> void:
	var full_slots: Array[String] = ["optic", "muzzle", "mag", "stock", "underbarrel", "tactical"]
	var shotgun_slots: Array[String] = ["optic", "muzzle", "stock", "underbarrel", "tactical"]
	var pistol_slots: Array[String] = ["optic", "muzzle", "mag", "underbarrel"]

	_add_weapon(
		"wpn_sbr74m_base", "SBR-74M", "Assault Carbine", "5.45x39mm",
		"auto", 650.0, 38.0, 4.2, 2.4, 58.0, 100.0, 30, 3.0, full_slots,
		{"mag": "att_mag_74_30rd", "stock": "att_stock_skeleton_fold", "underbarrel": "att_grip_angled", "muzzle": "att_muzzle_flashhider", "optic": "att_optic_reddot_compact"}
	)
	_add_weapon(
		"wpn_w416_base", "W416", "Assault Rifle", "5.56x45mm",
		"auto", 800.0, 36.0, 3.8, 2.2, 62.0, 100.0, 30, 3.2, full_slots,
		{"mag": "att_mag_stanag_30rd", "stock": "att_stock_tactical_carbine", "underbarrel": "att_grip_vertical", "muzzle": "att_muzzle_flashhider", "optic": "att_optic_irons_backup"}
	)
	_add_weapon(
		"wpn_k9_smg_base", "K9 SMG", "Submachine Gun", "9x19mm",
		"auto", 850.0, 26.0, 2.6, 1.8, 74.0, 85.0, 30, 2.3, full_slots,
		{"mag": "att_mag_smg_30rd", "stock": "att_stock_wire_smg", "underbarrel": "att_grip_stubby_cqb", "optic": "att_optic_reddot_compact"}
	)
	_add_weapon(
		"wpn_dmr12_base", "DMR-12", "Marksman Rifle", "7.62x51mm",
		"semi", 320.0, 68.0, 7.5, 3.5, 42.0, 120.0, 20, 4.2, full_slots,
		{"mag": "att_mag_dmr_20rd", "stock": "att_stock_heavy_marksman", "underbarrel": "att_grip_angled", "muzzle": "att_muzzle_compensator", "optic": "att_optic_acog_4x"}
	)
	_add_weapon(
		"wpn_v870_shotgun_base", "V870 Tactical", "Pump Shotgun", "12 Gauge",
		"pump", 75.0, 22.0, 9.0, 4.0, 50.0, 130.0, 6, 3.5, shotgun_slots,
		{"stock": "att_stock_tactical_carbine", "underbarrel": "att_grip_stubby_cqb", "optic": "att_optic_irons_backup"},
		8, 3.6
	)
	_add_weapon(
		"wpn_m92_base", "M92 Tactical", "Sidearm", "9x19mm",
		"semi", 420.0, 28.0, 3.0, 1.5, 82.0, 80.0, 15, 0.95, pistol_slots,
		{"mag": "att_mag_pistol_15rd", "optic": "att_optic_irons_backup"}
	)


func _register_attachments() -> void:
	var all_wpns: Array[String] = ["wpn_sbr74m_base", "wpn_w416_base", "wpn_k9_smg_base", "wpn_dmr12_base", "wpn_v870_shotgun_base", "wpn_m92_base"]
	var long_guns: Array[String] = ["wpn_sbr74m_base", "wpn_w416_base", "wpn_k9_smg_base", "wpn_dmr12_base", "wpn_v870_shotgun_base"]
	var rifles: Array[String] = ["wpn_sbr74m_base", "wpn_w416_base", "wpn_dmr12_base"]
	var auto_muzzle: Array[String] = ["wpn_sbr74m_base", "wpn_w416_base", "wpn_k9_smg_base", "wpn_dmr12_base"]

	# Optics (5)
	_add_att("att_optic_irons_backup", "Backup Iron Sights", "optic", all_wpns, 0.0, 0.0, 2.0, 0.0, 0.0, 62.0, 0, 0.08, 1.2, 0.028)
	_add_att("att_optic_reddot_compact", "Compact Red Dot", "optic", all_wpns, 0.0, 0.0, 1.0, 0.0, 0.0, 56.0, 0, 0.12, 1.3, 0.024)
	_add_att("att_optic_holo_eotech", "Holo Sight", "optic", long_guns, 0.0, 0.0, -1.0, 0.0, 0.0, 52.0, 0, 0.24, 1.4, 0.032)
	_add_att("att_optic_acog_4x", "4x ACOG Optic", "optic", long_guns, 0.0, 0.0, -6.0, 0.0, 0.0, 18.75, 0, 0.38, 4.0, 0.038)
	_add_att("att_optic_sniper_8x", "8x Precision Scope", "optic", rifles, 0.0, 0.0, -12.0, 0.0, 0.0, 12.5, 0, 0.65, 8.0, 0.040)

	# Muzzles (4)
	_add_att("att_muzzle_flashhider", "3-Prong Flash Hider", "muzzle", auto_muzzle, -0.3, -0.2, -1.0, 0.0, -5.0, 0.0, 0, 0.10)
	_add_att("att_muzzle_compensator", "Tactical Compensator", "muzzle", long_guns, -1.1, -0.6, -3.0, 0.0, 15.0, 0.0, 0, 0.18)
	_add_att("att_muzzle_suppressor_rifle", "Rifle Suppressor", "muzzle", rifles, -0.6, -0.4, -8.0, 0.0, -45.0, 0.0, 0, 0.48)
	_add_att("att_muzzle_suppressor_pistol", "9mm Suppressor", "muzzle", ["wpn_k9_smg_base", "wpn_m92_base"], -0.4, -0.3, -5.0, 0.0, -40.0, 0.0, 0, 0.32)

	# Magazines (8)
	_add_att("att_mag_74_30rd", "5.45 30rd Mag", "mag", ["wpn_sbr74m_base"], 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 30, 0.22)
	_add_att("att_mag_74_45rd_ext", "5.45 45rd Extended", "mag", ["wpn_sbr74m_base"], 0.0, 0.0, -5.0, -0.12, 0.0, 0.0, 45, 0.38)
	_add_att("att_mag_stanag_30rd", "STANAG 30rd Mag", "mag", ["wpn_w416_base"], 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 30, 0.20)
	_add_att("att_mag_stanag_60rd_drum", "STANAG 60rd Drum", "mag", ["wpn_w416_base"], 0.0, 0.0, -12.0, -0.25, 0.0, 0.0, 60, 0.85)
	_add_att("att_mag_smg_30rd", "9mm 30rd Stick", "mag", ["wpn_k9_smg_base"], 0.0, 0.0, 2.0, 0.05, 0.0, 0.0, 30, 0.18)
	_add_att("att_mag_dmr_20rd", "7.62 20rd Mag", "mag", ["wpn_dmr12_base"], 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 20, 0.28)
	_add_att("att_mag_pistol_15rd", "9mm 15rd Mag", "mag", ["wpn_m92_base"], 0.0, 0.0, 2.0, 0.10, 0.0, 0.0, 15, 0.10)
	_add_att("att_mag_pistol_24rd_ext", "9mm 24rd Extended", "mag", ["wpn_m92_base"], 0.0, 0.0, -3.0, -0.08, 0.0, 0.0, 24, 0.18)

	# Stocks (4)
	_add_att("att_stock_skeleton_fold", "Skeleton Folding Stock", "stock", ["wpn_sbr74m_base", "wpn_k9_smg_base"], -0.4, -0.2, 4.0, 0.0, 0.0, 0.0, 0, 0.30)
	_add_att("att_stock_tactical_carbine", "Tactical Carbine Stock", "stock", ["wpn_w416_base", "wpn_sbr74m_base", "wpn_v870_shotgun_base", "wpn_dmr12_base"], -0.8, -0.5, 2.0, 0.0, 0.0, 0.0, 0, 0.42)
	_add_att("att_stock_heavy_marksman", "Heavy Marksman Stock", "stock", ["wpn_dmr12_base", "wpn_w416_base"], -1.4, -0.8, -6.0, 0.0, 0.0, 0.0, 0, 0.75)
	_add_att("att_stock_wire_smg", "Collapsible Wire Stock", "stock", ["wpn_k9_smg_base"], -0.2, -0.1, 8.0, 0.0, 0.0, 0.0, 0, 0.22)

	# Underbarrel Grips (3)
	_add_att("att_grip_vertical", "Vertical Foregrip", "underbarrel", long_guns, -0.9, -0.3, 3.0, 0.0, 0.0, 0.0, 0, 0.16)
	_add_att("att_grip_angled", "Angled Foregrip", "underbarrel", long_guns, -0.4, -0.5, 7.0, 0.0, 0.0, 0.0, 0, 0.12)
	_add_att("att_grip_stubby_cqb", "Stubby CQB Grip", "underbarrel", ["wpn_sbr74m_base", "wpn_w416_base", "wpn_k9_smg_base", "wpn_v870_shotgun_base", "wpn_m92_base"], -0.6, -0.4, 5.0, 0.0, 0.0, 0.0, 0, 0.11)

	# Tactical (2)
	_add_att("att_tac_laser_peq", "PEQ Laser Module", "tactical", long_guns, 0.0, -0.1, 6.0, 0.0, 0.0, 0.0, 0, 0.18)
	_add_att("att_tac_flashlight", "Tactical Flashlight", "tactical", long_guns, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 0, 0.15)


func get_default_attachments(weapon_id: String) -> Dictionary:
	var w: WeaponBaseData = get_weapon(weapon_id)
	if not w:
		return {}
	return w.default_attachments.duplicate(true)


func build_bot_weapon_attachments(weapon_id: String, is_high_tier: bool = false) -> Dictionary:
	var w: WeaponBaseData = get_weapon(weapon_id)
	if not w:
		return {}
	var atts: Dictionary = w.default_attachments.duplicate(true)
	# Always guarantee compatible mag, stock, and underbarrel grip so bot weapons are never bare
	var required_slots: Array[String] = ["mag", "stock", "underbarrel"]
	for slot in required_slots:
		if not w.available_slots.has(slot):
			continue
		var compat: Array[WeaponAttachmentData] = get_compatible_attachments(weapon_id, slot)
		if compat.is_empty():
			continue
		if slot == "mag":
			# High-tier bots (PMC / Patrol) have a 45% chance of extended/drum mags
			if is_high_tier and compat.size() > 1 and randf() < 0.45:
				atts["mag"] = compat[randi() % compat.size()].id
			elif not atts.has("mag"):
				atts["mag"] = compat[0].id
		else:
			atts[slot] = compat[randi() % compat.size()].id
	# Varied optics (all bots get a sight; PMC/Patrol favor holo/ACOG/reddot)
	if w.available_slots.has("optic"):
		var optics: Array[WeaponAttachmentData] = get_compatible_attachments(weapon_id, "optic")
		if not optics.is_empty():
			if is_high_tier and optics.size() > 1:
				var hi_idx: int = randi_range(1, mini(optics.size() - 1, 3))
				atts["optic"] = optics[hi_idx].id
			else:
				atts["optic"] = optics[randi() % mini(optics.size(), 3)].id
	# Varied muzzle (flashhider/comp/suppressor)
	if w.available_slots.has("muzzle"):
		var muzzles: Array[WeaponAttachmentData] = get_compatible_attachments(weapon_id, "muzzle")
		if not muzzles.is_empty() and (is_high_tier or randf() < 0.65):
			atts["muzzle"] = muzzles[randi() % muzzles.size()].id
	# Tactical laser/flashlight on high-tier bots
	if is_high_tier and w.available_slots.has("tactical") and randf() < 0.55:
		var tacs: Array[WeaponAttachmentData] = get_compatible_attachments(weapon_id, "tactical")
		if not tacs.is_empty():
			atts["tactical"] = tacs[randi() % tacs.size()].id
	return atts
