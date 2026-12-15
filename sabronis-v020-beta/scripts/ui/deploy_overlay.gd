extends Control
class_name SabronisDeployOverlay

## Arena Breakout-inspired Deploy Map Screen (#04):
## Edge-to-edge #16191D dark tactical Novigrad map backdrop, #111418 header bar,
## Active Contracts (left), Loadout Value & Weight summary + sharp #D95A2B DEPLOY CTA.

signal closed
signal toast_requested(message: String, ok: bool)

@onready var close_btn: Button = $Panel/Margin/VBox/Header/CloseButton
@onready var btn_scav_kit: Button = $Panel/Margin/VBox/Header/BtnScavKit
@onready var loadout_label: Label = $Panel/Margin/VBox/Body/LeftCol/LoadoutPanel/Margin/VBox/LoadoutLabel
@onready var backpack_label: Label = $Panel/Margin/VBox/Body/LeftCol/LoadoutPanel/Margin/VBox/BackpackLabel
@onready var warning_label: Label = $Panel/Margin/VBox/Body/LeftCol/LoadoutPanel/Margin/VBox/WarningLabel
@onready var contracts_list: Label = $Panel/Margin/VBox/Body/LeftCol/ContractsPanel/Margin/VBox/ContractsList

@onready var btn_mode_raid: Button = $Panel/Margin/VBox/Body/RightCol/ModeRaid
@onready var btn_mode_range: Button = $Panel/Margin/VBox/Body/RightCol/ModeRange
@onready var mode_desc: Label = $Panel/Margin/VBox/Body/RightCol/ModeDesc
@onready var btn_deploy: Button = $Panel/Margin/VBox/Body/RightCol/BtnDeploy

var _player: PlayerController = null
var _selected_mode: String = "raid"
var _theme_applied: bool = false
var _map_data: Dictionary = {}
var _map_canvas: Control
var _wpn_thumb: TextureRect
var _loadout_val_lbl: Label
var _loadout_kg_lbl: Label
var _contracts_box: VBoxContainer


func _ready() -> void:
	_apply_arena_style()
	if close_btn:
		close_btn.pressed.connect(close_overlay)
	if btn_mode_raid:
		btn_mode_raid.pressed.connect(_select_mode.bind("raid"))
	if btn_mode_range:
		btn_mode_range.pressed.connect(_select_mode.bind("firing_range"))
	if btn_deploy:
		btn_deploy.pressed.connect(_on_deploy_pressed)
	if btn_scav_kit:
		btn_scav_kit.pressed.connect(_on_claim_scav_kit)


func setup(player: PlayerController) -> void:
	_player = player


func _apply_arena_style() -> void:
	if _theme_applied:
		return
	_theme_applied = true
	SabronisUITheme.apply_theme(self)
	_map_data = DataManager.load_novigrad_map() if DataManager else {}

	var dimmer := get_node_or_null("Dimmer") as ColorRect
	if dimmer:
		dimmer.color = Color(0.04, 0.05, 0.06, 0.88)

	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.offset_left = 0.0
		panel.offset_top = 0.0
		panel.offset_right = 0.0
		panel.offset_bottom = 0.0
		panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_BG, Color.TRANSPARENT, 0, 0))

		_map_canvas = Control.new()
		_map_canvas.name = "NovigradMapBackdrop"
		_map_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
		_map_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_map_canvas.draw.connect(_on_map_backdrop_draw)
		panel.add_child(_map_canvas)
		panel.move_child(_map_canvas, 0)

	var margin := get_node_or_null("Panel/Margin") as MarginContainer
	if margin:
		margin.add_theme_constant_override("margin_left", 0)
		margin.add_theme_constant_override("margin_top", 0)
		margin.add_theme_constant_override("margin_right", 0)
		margin.add_theme_constant_override("margin_bottom", 0)

	var main_vbox := get_node_or_null("Panel/Margin/VBox") as VBoxContainer
	if main_vbox:
		main_vbox.add_theme_constant_override("separation", 0)

	var fb := SabronisUITheme.font_bold()

	var header := get_node_or_null("Panel/Margin/VBox/Header") as HBoxContainer
	if header and main_vbox:
		var hbar := PanelContainer.new()
		hbar.name = "TopHeaderBar"
		hbar.custom_minimum_size = Vector2(0, 48)
		hbar.add_theme_stylebox_override("panel", SabronisUITheme.make_header_bar_style())
		main_vbox.add_child(hbar)
		main_vbox.move_child(hbar, 0)
		header.reparent(hbar)

	var title_lbl := get_node_or_null("Panel/Margin/VBox/TopHeaderBar/Header/TitleLabel") as Label
	if not title_lbl:
		title_lbl = get_node_or_null("Panel/Margin/VBox/Header/TitleLabel") as Label
	if title_lbl:
		title_lbl.text = "ZONA OPERASI — NOVIGRAD SECTOR"
		title_lbl.add_theme_font_size_override("font_size", 20)
		title_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		if fb:
			title_lbl.add_theme_font_override("font", fb)

	if close_btn:
		SabronisUITheme.apply_close_icon(close_btn)
	if btn_scav_kit:
		SabronisUITheme.style_button(btn_scav_kit, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SAFE, Color(0.14, 0.22, 0.18), 1)
		btn_scav_kit.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)

	var body := get_node_or_null("Panel/Margin/VBox/Body") as HBoxContainer
	if body and main_vbox:
		var b_margin := MarginContainer.new()
		b_margin.name = "BodyMargin"
		b_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b_margin.add_theme_constant_override("margin_left", 16)
		b_margin.add_theme_constant_override("margin_top", 12)
		b_margin.add_theme_constant_override("margin_right", 16)
		b_margin.add_theme_constant_override("margin_bottom", 14)
		main_vbox.add_child(b_margin)
		body.reparent(b_margin)

	var left_col := get_node_or_null("Panel/Margin/VBox/BodyMargin/Body/LeftCol") as VBoxContainer
	if not left_col:
		left_col = get_node_or_null("Panel/Margin/VBox/Body/LeftCol") as VBoxContainer
	var loadout_panel := left_col.get_node_or_null("LoadoutPanel") as PanelContainer if left_col else null
	var contracts_panel := left_col.get_node_or_null("ContractsPanel") as PanelContainer if left_col else null
	if left_col and contracts_panel and loadout_panel:
		left_col.move_child(contracts_panel, 0)
		contracts_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(SabronisUITheme.COL_CARD, 0.90), SabronisUITheme.COL_SLOT_BORDER, 0, 1))
		loadout_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(SabronisUITheme.COL_CARD, 0.92), SabronisUITheme.COL_SLOT_BORDER, 0, 1))

		var c_hdr := contracts_panel.get_node_or_null("Margin/VBox/Hdr") as Label
		var c_vbox := contracts_panel.get_node_or_null("Margin/VBox") as VBoxContainer
		if c_hdr and c_vbox:
			c_hdr.visible = false
			var hdr_row := HBoxContainer.new()
			hdr_row.add_theme_constant_override("separation", 8)
			hdr_row.add_child(SabronisUITheme.make_icon_rect("ic_contract", Vector2(18, 18), SabronisUITheme.COL_ACCENT))
			var t := Label.new()
			t.text = "MISI & KONTRAK AKTIF"
			t.add_theme_font_size_override("font_size", 18)
			t.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
			if fb:
				t.add_theme_font_override("font", fb)
			hdr_row.add_child(t)
			c_vbox.add_child(hdr_row)
			c_vbox.move_child(hdr_row, 0)

			contracts_list.visible = false
			var scroll := ScrollContainer.new()
			scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			SabronisUITheme.enable_touch_drag_scroll(scroll)
			c_vbox.add_child(scroll)
			_contracts_box = VBoxContainer.new()
			_contracts_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_contracts_box.mouse_filter = Control.MOUSE_FILTER_PASS
			_contracts_box.add_theme_constant_override("separation", 6)
			scroll.add_child(_contracts_box)

		var right_col := body.get_node_or_null("RightCol") as VBoxContainer if body else null
		if right_col:
			loadout_panel.reparent(right_col)
			right_col.move_child(loadout_panel, right_col.get_child_count() - 2)

			var lvbox := loadout_panel.get_node_or_null("Margin/VBox") as VBoxContainer
			if lvbox:
				var wpn_row := HBoxContainer.new()
				wpn_row.add_theme_constant_override("separation", 10)
				_wpn_thumb = TextureRect.new()
				_wpn_thumb.custom_minimum_size = Vector2(96, 46)
				_wpn_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				_wpn_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				wpn_row.add_child(_wpn_thumb)

				var stat_col := VBoxContainer.new()
				stat_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				wpn_row.add_child(stat_col)

				var val_row := HBoxContainer.new()
				val_row.add_theme_constant_override("separation", 6)
				val_row.add_child(SabronisUITheme.make_icon_rect("ic_ruble", Vector2(18, 18), SabronisUITheme.COL_ACCENT))
				_loadout_val_lbl = Label.new()
				_loadout_val_lbl.text = "₽ 0"
				_loadout_val_lbl.add_theme_font_size_override("font_size", 20)
				_loadout_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
				if fb:
					_loadout_val_lbl.add_theme_font_override("font", fb)
				val_row.add_child(_loadout_val_lbl)
				stat_col.add_child(val_row)

				var kg_row := HBoxContainer.new()
				kg_row.add_theme_constant_override("separation", 6)
				kg_row.add_child(SabronisUITheme.make_icon_rect("ic_weight", Vector2(18, 18), SabronisUITheme.COL_SAFE))
				_loadout_kg_lbl = Label.new()
				_loadout_kg_lbl.text = "0.00 / 70 kg"
				_loadout_kg_lbl.add_theme_font_size_override("font_size", 16)
				_loadout_kg_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
				kg_row.add_child(_loadout_kg_lbl)
				stat_col.add_child(kg_row)

				lvbox.add_child(wpn_row)
				lvbox.move_child(wpn_row, 1)

	if btn_deploy:
		SabronisUITheme.make_cta_button(btn_deploy, "SELANJUTNYA — DEPLOY")
		btn_deploy.custom_minimum_size = Vector2(0, 58)
		btn_deploy.add_theme_font_size_override("font_size", 19)


func open_overlay() -> void:
	if _map_data.is_empty() and DataManager:
		_map_data = DataManager.load_novigrad_map()
	if _player:
		_player.external_ui_open = true
		_player.set_firing(false)
		_player.set_ads(false)
		_player.reset_touch_ids()
	SabronisUITheme.animate_overlay_open(self, 0.18)
	if _map_canvas:
		_map_canvas.queue_redraw()
	refresh_ui()


func close_overlay() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if _player:
		_player.external_ui_open = false
	SabronisUITheme.animate_overlay_close(self, Callable(), 0.14)
	closed.emit()


func _select_mode(mode: String) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_selected_mode = mode
	refresh_ui()


func refresh_ui() -> void:
	if not is_node_ready() or not GameState:
		return

	var total_val: int = int(GameState.call("get_total_gear_value")) if GameState.has_method("get_total_gear_value") else InventoryManager.get_total_value(InventoryManager.backpack_slots)
	var total_kg: float = float(GameState.call("get_total_gear_weight")) if GameState.has_method("get_total_gear_weight") else InventoryManager.get_total_weight(InventoryManager.backpack_slots)

	if GameState.active_weapon_id.is_empty():
		loadout_label.text = "Senjata Aktif: KOSONG (Unarmed)"
		if _wpn_thumb:
			_wpn_thumb.texture = null
		warning_label.visible = true
		warning_label.text = "PERINGATAN: Tidak ada senjata terpasang! Pasang di Stash atau klaim Kit Darurat."
	else:
		var w: WeaponBaseData = WeaponCatalog.get_weapon(GameState.active_weapon_id)
		var w_name: String = w.display_name if w else GameState.active_weapon_id
		loadout_label.text = "%s (%d attachment)" % [w_name, GameState.active_attachments.size()]
		if _wpn_thumb:
			_wpn_thumb.texture = ItemCatalog.get_icon(GameState.active_weapon_id)
		warning_label.visible = false

	var carry_items: int = 0
	for gname in ["pocket", "rig", "backpack"]:
		var g = InventoryManager.get(gname + "_grid") if InventoryManager else null
		if g is Dictionary and g.has("items"):
			for e in g["items"]:
				if e is Dictionary:
					carry_items += int(e.get("quantity", 1))
	if carry_items == 0 and InventoryManager:
		for slot in InventoryManager.backpack_slots:
			if not slot.is_empty():
				carry_items += int(slot.get("quantity", 1))

	backpack_label.text = "Perlengkapan Dibawa: %d item siap raid" % carry_items
	if _loadout_val_lbl:
		_loadout_val_lbl.text = SabronisUITheme.format_num(total_val)
	if _loadout_kg_lbl:
		_loadout_kg_lbl.text = "%.2f / 70 kg" % total_kg

	if btn_scav_kit:
		btn_scav_kit.visible = GameState.can_claim_emergency_kit()

	if _contracts_box:
		for ch in _contracts_box.get_children():
			ch.queue_free()
		var any_active: bool = false
		for c in DataManager.get_all_contracts():
			if not (c is Dictionary):
				continue
			var cid: String = str(c.get("id", ""))
			var prog: Dictionary = GameState.get_contract_progress(cid)
			if str(prog.get("status", "")) == "IN_PROGRESS":
				any_active = true
				var ready: bool = bool(prog.get("ready_to_claim", false))
				var card := PanelContainer.new()
				card.mouse_filter = Control.MOUSE_FILTER_PASS
				card.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SAFE if ready else SabronisUITheme.COL_SLOT_BORDER, 0, 1, 10, 8))
				var hb := HBoxContainer.new()
				hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
				card.add_child(hb)
				var title_l := Label.new()
				title_l.text = str(c.get("title", cid))
				title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				title_l.add_theme_font_size_override("font_size", 18)
				title_l.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
				title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hb.add_child(title_l)
				var prog_l := Label.new()
				prog_l.text = "SIAP KLAIM" if ready else "%d / %d" % [int(prog["current"]), int(prog["required"])]
				prog_l.add_theme_font_size_override("font_size", 16)
				prog_l.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE if ready else SabronisUITheme.COL_ACCENT)
				prog_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hb.add_child(prog_l)
				_contracts_box.add_child(card)
		if not any_active:
			var empty_l := Label.new()
			empty_l.text = "Belum ada kontrak aktif.\nAmbil kontrak di Viktor Kolesnikov terlebih dulu!"
			empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			empty_l.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
			empty_l.add_theme_font_size_override("font_size", 16)
			_contracts_box.add_child(empty_l)

	SabronisUITheme.style_tab_button(btn_mode_raid, _selected_mode == "raid")
	SabronisUITheme.style_tab_button(btn_mode_range, _selected_mode == "firing_range")

	if _selected_mode == "raid":
		var mins: int = int(GameState.raid_duration_sec / 60.0)
		mode_desc.text = "OPERASI TAKTIS — NOVIGRAD SECTOR (Extraction PvE)\n• Durasi: %d menit | Extract: %.0fs\n• NPC Patrol & Raider aktif — amankan rampasan ke Extraction Van.\n• KIA / waktu habis = Loadout & Isi Tas hilang (Penyimpanan aman)." % [mins, GameState.extraction_countdown_sec]
	else:
		mode_desc.text = "LAPANGAN TEMBAK (Sandbox & Gunsmith)\n• Uji seluruh 6 senjata & 26 attachment\n• AI dapat di-toggle PASSIVE / COMBAT — aman dari risiko KIA."


func _on_map_backdrop_draw() -> void:
	if not _map_canvas or _map_data.is_empty():
		return
	var rsize: Vector2 = _map_canvas.size
	if rsize.x <= 20.0:
		return
	var min_x := -212.0
	var max_x := 212.0
	var min_z := -92.0
	var max_z := 92.0
	var pad := 24.0
	var avail := Vector2(maxf(10.0, rsize.x - pad * 2.0), maxf(10.0, rsize.y - pad * 2.0))
	var sc: float = minf(avail.x / (max_x - min_x), avail.y / (max_z - min_z))
	var drawn := Vector2((max_x - min_x) * sc, (max_z - min_z) * sc)
	var origin := (rsize - drawn) * 0.5

	var to_pt := func(wx: float, wz: float) -> Vector2:
		return Vector2(origin.x + ((wx - min_x) / (max_x - min_x)) * drawn.x, origin.y + ((wz - min_z) / (max_z - min_z)) * drawn.y)

	for gx in range(0, 9):
		var x: float = origin.x + (float(gx) / 8.0) * drawn.x
		_map_canvas.draw_line(Vector2(x, origin.y), Vector2(x, origin.y + drawn.y), Color(SabronisUITheme.COL_SLOT_BORDER, 0.25), 1.0)
	for gz in range(0, 5):
		var y: float = origin.y + (float(gz) / 4.0) * drawn.y
		_map_canvas.draw_line(Vector2(origin.x, y), Vector2(origin.x + drawn.x, y), Color(SabronisUITheme.COL_SLOT_BORDER, 0.25), 1.0)

	for bp in _map_data.get("building_placements", []):
		var aabb: Array = bp.get("world_aabb", [])
		if aabb.size() == 4:
			var p0: Vector2 = to_pt.call(float(aabb[0]), float(aabb[2]))
			var p1: Vector2 = to_pt.call(float(aabb[1]), float(aabb[3]))
			var rect := Rect2(minf(p0.x, p1.x), minf(p0.y, p1.y), maxf(3.0, absf(p1.x - p0.x)), maxf(3.0, absf(p1.y - p0.y)))
			_map_canvas.draw_rect(rect, Color(0.16, 0.19, 0.23, 0.48))

	var markers: Dictionary = _map_data.get("tactical_markers", {})
	for ext in markers.get("extractions", []):
		var pt: Vector2 = to_pt.call(float(ext["x"]), float(ext["z"]))
		_map_canvas.draw_circle(pt, 5.0, Color(SabronisUITheme.COL_SAFE, 0.55))

	var font: Font = SabronisUITheme.font_regular()
	if font:
		for poi in _map_data.get("pois", []):
			var pt: Vector2 = to_pt.call(float(poi["x"]), float(poi["z"]))
			var pname: String = str(poi["name"]).split("(")[0].strip_edges().to_upper()
			_map_canvas.draw_string(font, pt + Vector2(-36, 4), pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(SabronisUITheme.COL_MUTED, 0.45))


func _on_deploy_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -4.0, 0.96, 1.04, 40)
	visible = false
	if _player:
		_player.external_ui_open = false
	var target: String = GameState.RAID_SCENE_PATH if _selected_mode == "raid" else GameState.FIRING_RANGE_SCENE_PATH
	GameState.deploy_to_mission(_selected_mode, target)


func _on_claim_scav_kit() -> void:
	var res: Dictionary = GameState.claim_emergency_scav_kit()
	if bool(res.get("ok", false)) and SabronisAudio:
		SabronisAudio.play_sfx("sfx_trader_deal", -1.5, 0.97, 1.03)
	toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
	refresh_ui()
