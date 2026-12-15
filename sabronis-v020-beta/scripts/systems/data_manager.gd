extends Node

## Central JSON loader for res://data/ (economy_items, trader_catalog, loot_tables, npc_archetypes).
## Autoloaded as DataManager.

const ECONOMY_PATH := "res://data/economy_items.json"
const TRADER_PATH := "res://data/trader_catalog.json"
const LOOT_TABLES_PATH := "res://data/loot_tables.json"
const NPC_ARCHETYPES_PATH := "res://data/npc_archetypes.json"
const GLB_INDEX_PATH := "res://data/glb_path_index.json"
const NOVIGRAD_MAP_PATH := "res://data/novigrad_warzone_420x180_map.json"

var currency_symbol: String = "₽"
var rules: Dictionary = {
	"starting_money": 35000,
	"starting_reputation": 0,
	"default_sell_ratio": 0.6,
	"raid_duration_sec": 1200,
	"extraction_countdown_sec": 8.0,
	"on_death_lose_raid_loadout": true,
	"on_death_keep_stash": true,
	"bankruptcy_threshold": 2000,
	"bankruptcy_free_kit": ["wpn_m92_base", "att_mag_pistol_15rd", "loot_med_bandage_roll"]
}

var economy_items_raw: Array = []
var economy_items_by_id: Dictionary = {}
var trader_info: Dictionary = {}
var trader_tiers: Array = []
var contracts: Array = []
var contracts_by_id: Dictionary = {}
var container_loot_tables: Dictionary = {}
var loot_zones: Dictionary = {}
var npc_archetypes: Dictionary = {}
var glb_path_index: Dictionary = {}
var _novigrad_map_cache: Dictionary = {}
var _loaded: bool = false
var _loot_rng := RandomNumberGenerator.new()


func _ready() -> void:
	_loot_rng.randomize()
	ensure_loaded()


func reset_raid_rng() -> void:
	_loot_rng.randomize()


func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_load_economy()
	_load_trader_catalog()
	_load_loot_tables()
	_load_npc_archetypes()
	_load_glb_index()


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_warning("DataManager: Missing JSON %s" % path)
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("DataManager: Cannot open %s" % path)
		return null
	var raw: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if parsed == null:
		push_warning("DataManager: Invalid JSON in %s" % path)
	return parsed


func _load_economy() -> void:
	var data: Variant = _read_json(ECONOMY_PATH)
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	if d.has("currency") and d["currency"] is Dictionary:
		currency_symbol = str((d["currency"] as Dictionary).get("symbol", "₽"))
	if d.has("rules") and d["rules"] is Dictionary:
		for k in (d["rules"] as Dictionary).keys():
			rules[k] = d["rules"][k]
	if d.has("items") and d["items"] is Array:
		economy_items_raw = d["items"]
		economy_items_by_id.clear()
		for entry in economy_items_raw:
			if entry is Dictionary and entry.has("id"):
				economy_items_by_id[str(entry["id"])] = entry


func _load_trader_catalog() -> void:
	var data: Variant = _read_json(TRADER_PATH)
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	if d.has("trader") and d["trader"] is Dictionary:
		trader_info = d["trader"]
		if trader_info.has("tiers") and trader_info["tiers"] is Array:
			trader_tiers = trader_info["tiers"]
	if d.has("contracts") and d["contracts"] is Array:
		contracts = d["contracts"]
		contracts_by_id.clear()
		for c in contracts:
			if c is Dictionary and c.has("id"):
				contracts_by_id[str(c["id"])] = c


func _load_loot_tables() -> void:
	var data: Variant = _read_json(LOOT_TABLES_PATH)
	if data is Dictionary:
		if (data as Dictionary).has("containers"):
			container_loot_tables = data["containers"]
		if (data as Dictionary).has("zones"):
			loot_zones = data["zones"]


func _load_glb_index() -> void:
	var data: Variant = _read_json(GLB_INDEX_PATH)
	if data is Dictionary:
		glb_path_index = data


func get_glb_path(glb_filename: String) -> String:
	ensure_loaded()
	return str(glb_path_index.get(glb_filename, ""))


func load_novigrad_map() -> Dictionary:
	if not _novigrad_map_cache.is_empty():
		return _novigrad_map_cache
	var data: Variant = _read_json(NOVIGRAD_MAP_PATH)
	if data is Dictionary:
		_novigrad_map_cache = data
	return _novigrad_map_cache


func roll_container_loot(container_id: String, zone_id: String = "") -> Array:
	ensure_loaded()
	var cfg: Dictionary = container_loot_tables.get(container_id, {})
	if cfg.is_empty():
		return [["loot_med_bandage_roll", 1]]
	var pool: Array = cfg.get("pool", [])
	if pool.is_empty():
		return []

	var min_n: int = int(cfg.get("min_items", 1))
	var max_n: int = int(cfg.get("max_items", 3))
	var allow_dupes: bool = bool(cfg.get("allow_duplicates", container_id != "cont_steel_safe"))
	var density: float = 1.0
	if not zone_id.is_empty() and loot_zones.has(zone_id):
		density = float((loot_zones[zone_id] as Dictionary).get("loot_density", 1.0))

	var count: int = _loot_rng.randi_range(min_n, max_n)
	if count > 0 and density >= 1.2 and _loot_rng.randf() < (density - 1.0):
		count += 1
	count = clampi(count, min_n, 5)
	if count <= 0:
		return []

	var candidates: Array = []
	for entry in pool:
		if entry is Dictionary:
			candidates.append(entry)

	var results: Array = []
	for _i in range(count):
		if candidates.is_empty():
			break
		var total_w: float = 0.0
		for entry in candidates:
			total_w += maxf(0.1, float((entry as Dictionary).get("weight", 1.0)))
		var pick: float = _loot_rng.randf() * total_w
		var acc: float = 0.0
		var chosen_idx: int = 0
		for j in range(candidates.size()):
			var entry: Dictionary = candidates[j]
			acc += maxf(0.1, float(entry.get("weight", 1.0)))
			if pick <= acc:
				chosen_idx = j
				break
		var chosen: Dictionary = candidates[chosen_idx]
		var chosen_id: String = str(chosen.get("item_id", ""))
		if not chosen_id.is_empty():
			results.append([chosen_id, 1])
		if not allow_dupes:
			candidates.remove_at(chosen_idx)
	return results


func _load_npc_archetypes() -> void:
	var data: Variant = _read_json(NPC_ARCHETYPES_PATH)
	if data is Dictionary and (data as Dictionary).has("archetypes"):
		npc_archetypes = data["archetypes"]


func get_rule(key: String, default_val: Variant = null) -> Variant:
	return rules.get(key, default_val)


func get_economy_entry(item_id: String) -> Dictionary:
	return economy_items_by_id.get(item_id, {})


func get_trader_tier_info(rep: int) -> Dictionary:
	var best_tier: int = 1
	var best_label: String = "Tier 1 — Recruit"
	var next_rep: int = -1
	for t in trader_tiers:
		if not (t is Dictionary):
			continue
		var min_rep: int = int(t.get("min_reputation", 0))
		var tier_num: int = int(t.get("tier", 1))
		if rep >= min_rep:
			if tier_num >= best_tier:
				best_tier = tier_num
				best_label = str(t.get("label", "Tier %d" % tier_num))
		elif next_rep == -1 or min_rep < next_rep:
			next_rep = min_rep
	return {
		"tier": best_tier,
		"label": best_label,
		"next_tier_rep": next_rep
	}


func get_contract(contract_id: String) -> Dictionary:
	return contracts_by_id.get(contract_id, {})


func get_all_contracts() -> Array:
	return contracts
