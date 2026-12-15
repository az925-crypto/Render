extends Control
class_name GunsmithOverlay

## Arena Breakout-inspired 3D Gunsmith Modding Overlay (#19 & #20):
## Top: Header + Harga Referensi | PILIH SENJATA horizontal strip (all owned weapons) |
## Left: Semi-transparent Stat Dasar | Center: Interactive 3D Weapon Studio Preview |
## Bottom: Attachment Picker + Horizontal Attachment Slots + Orange SELESAIKAN CTA.

signal closed

@onready var weapon_tabs: HBoxContainer = $Panel/Margin/VBox/WeaponTabs
@onready var slots_container: VBoxContainer = $Panel/Margin/VBox/Body/SlotsScroll/SlotsContainer
@onready var stats_container: VBoxContainer = $Panel/Margin/VBox/Body/StatsPanel/StatsVBox
@onready var close_button: Button = $Panel/Margin/VBox/Header/CloseButton
@onready var title_label: Label = $Panel/Margin/VBox/Header/TitleLabel

var _player: PlayerController
var _stash_mod_mode: bool = false
var _theme_applied: bool = false
var _selected_slot: String = "optic"

# Active target weapon (owned weapon entry OR sandbox weapon)
var _target_location: String = "" # "slot_primary" | "slot_secondary" | "slot_pistol" | "stash" | "backpack" | "rig" | "sandbox"
var _target_uid: String = ""
var _target_weapon_id: String = ""
var _target_attachments: Dictionary = {}

# Header price readout
var _ref_price_lbl: Label

# Weapon selector scroll wrapper
var _weapon_strip_panel: PanelContainer

# 3D Studio Preview
var _preview_vp_container: SubViewportContainer
var _preview_vp: SubViewport
var _preview_cam: Camera3D
var _preview_pivot: Node3D
var _preview_weapon_root: Node3D
var _orbit_yaw: float = 0.35
var _orbit_pitch: float = -0.08
var _is_dragging: bool = false
var _drag_touch_idx: int = -1

# Bottom Horizontal Strips
var _picker_panel: PanelContainer
var _picker_title: Label
var _picker_hbox: HBoxContainer
var _slots_hbox: HBoxContainer
var _btn_finish: Button


func _ready() -> void:
	set_process(false)
	_apply_arena_style()
	if _player:
		_init_ui()


func setup(player: PlayerController) -> void:
	_player = player
	if is_node_ready():
		_init_ui()


func _apply_arena_style() -> void:
	if _theme_applied:
		return
	_theme_applied = true
	SabronisUITheme.apply_theme(self)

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

	# 1. Edge-to-Edge Header Bar (#111418)
	var header := get_node_or_null("Panel/Margin/VBox/Header") as HBoxContainer
	if header and main_vbox:
		var hbar := PanelContainer.new()
		hbar.name = "TopHeaderBar"
		hbar.custom_minimum_size = Vector2(0, 46)
		hbar.add_theme_stylebox_override("panel", SabronisUITheme.make_header_bar_style())
		main_vbox.add_child(hbar)
		main_vbox.move_child(hbar, 0)
		header.reparent(hbar)

		header.add_theme_constant_override("separation", 12)
		if title_label:
			title_label.add_theme_font_size_override("font_size", 20)
			title_label.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
			if fb:
				title_label.add_theme_font_override("font", fb)

		var price_row := HBoxContainer.new()
		price_row.add_theme_constant_override("separation", 6)
		price_row.add_child(SabronisUITheme.make_icon_rect("ic_ruble", Vector2(18, 18), SabronisUITheme.COL_ACCENT))
		_ref_price_lbl = Label.new()
		_ref_price_lbl.text = "Harga Referensi: ₽ 0"
		_ref_price_lbl.add_theme_font_size_override("font_size", 16)
		_ref_price_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		price_row.add_child(_ref_price_lbl)
		header.add_child(price_row)
		header.move_child(price_row, 1)

	if close_button:
		SabronisUITheme.apply_close_icon(close_button)
		close_button.custom_minimum_size = Vector2(44, 38)

	# 2. PILIH SENJATA Horizontal Strip (#19)
	if weapon_tabs and main_vbox:
		_weapon_strip_panel = PanelContainer.new()
		_weapon_strip_panel.name = "PilihSenjataBar"
		_weapon_strip_panel.custom_minimum_size = Vector2(0, 74)
		_weapon_strip_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_HEADER, SabronisUITheme.COL_HEADER_BORDER, 0, 1, 12, 4))
		main_vbox.add_child(_weapon_strip_panel)
		main_vbox.move_child(_weapon_strip_panel, 1)

		var w_row := HBoxContainer.new()
		w_row.add_theme_constant_override("separation", 10)
		_weapon_strip_panel.add_child(w_row)

		var w_cap := Label.new()
		w_cap.text = "PILIH\nSENJATA"
		w_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		w_cap.add_theme_font_size_override("font_size", 16)
		w_cap.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
		if fb:
			w_cap.add_theme_font_override("font", fb)
		w_row.add_child(w_cap)

		var w_scroll := ScrollContainer.new()
		w_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		w_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		SabronisUITheme.enable_touch_drag_scroll(w_scroll)
		w_row.add_child(w_scroll)

		weapon_tabs.reparent(w_scroll)
		weapon_tabs.mouse_filter = Control.MOUSE_FILTER_PASS
		weapon_tabs.add_theme_constant_override("separation", 6)

	# 3. Studio Body (Left Stat Dasar + Center 3D Preview)
	var body := get_node_or_null("Panel/Margin/VBox/Body") as HBoxContainer
	var slots_scroll := get_node_or_null("Panel/Margin/VBox/Body/SlotsScroll") as ScrollContainer
	var stats_panel := get_node_or_null("Panel/Margin/VBox/Body/StatsPanel") as PanelContainer
	if slots_scroll:
		slots_scroll.visible = false

	if body and main_vbox:
		var body_margin := MarginContainer.new()
		body_margin.name = "StudioMargin"
		body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body_margin.add_theme_constant_override("margin_left", 12)
		body_margin.add_theme_constant_override("margin_top", 6)
		body_margin.add_theme_constant_override("margin_right", 12)
		body_margin.add_theme_constant_override("margin_bottom", 6)
		main_vbox.add_child(body_margin)
		body.reparent(body_margin)
		body.add_theme_constant_override("separation", 10)

	if body and stats_panel:
		body.move_child(stats_panel, 0)
		stats_panel.size_flags_horizontal = Control.SIZE_FILL
		stats_panel.custom_minimum_size = Vector2(268, 0)
		stats_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.086, 0.098, 0.114, 0.88), SabronisUITheme.COL_SLOT_BORDER, 0, 1, 10, 8))

		var preview_frame := PanelContainer.new()
		preview_frame.name = "PreviewFrame"
		preview_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview_frame.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, 0, 1, 0, 0))
		body.add_child(preview_frame)

		var preview_host := Control.new()
		preview_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview_frame.add_child(preview_host)

		_preview_vp_container = SubViewportContainer.new()
		_preview_vp_container.stretch = true
		_preview_vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
		_preview_vp_container.gui_input.connect(_on_preview_gui_input)
		preview_host.add_child(_preview_vp_container)

		_preview_vp = SubViewport.new()
		_preview_vp.own_world_3d = true
		_preview_vp.transparent_bg = false
		_preview_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		_preview_vp.msaa_3d = Viewport.MSAA_DISABLED
		_preview_vp_container.add_child(_preview_vp)

		_setup_studio_world(_preview_vp)

		var hint_lbl := Label.new()
		hint_lbl.text = "Geser untuk putar 3D"
		hint_lbl.anchor_left = 0.0
		hint_lbl.anchor_top = 1.0
		hint_lbl.anchor_bottom = 1.0
		hint_lbl.offset_left = 10.0
		hint_lbl.offset_top = -26.0
		hint_lbl.offset_right = 210.0
		hint_lbl.offset_bottom = -4.0
		hint_lbl.add_theme_font_size_override("font_size", 15)
		hint_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_host.add_child(hint_lbl)

	# 4. Bottom Attachment Picker + Attachment Slots + Orange SELESAIKAN CTA (#20)
	if main_vbox:
		_picker_panel = PanelContainer.new()
		_picker_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_CARD, SabronisUITheme.COL_HEADER_BORDER, 0, 1, 12, 5))
		main_vbox.add_child(_picker_panel)

		var pvbox := VBoxContainer.new()
		pvbox.add_theme_constant_override("separation", 4)
		_picker_panel.add_child(pvbox)

		_picker_title = Label.new()
		_picker_title.text = "ATTACHMENT KOMPATIBEL — OPTIC"
		_picker_title.add_theme_font_size_override("font_size", 17)
		_picker_title.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
		pvbox.add_child(_picker_title)

		var pscroll := ScrollContainer.new()
		pscroll.custom_minimum_size = Vector2(0, 84)
		pscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		pscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		SabronisUITheme.enable_touch_drag_scroll(pscroll)
		pvbox.add_child(pscroll)

		_picker_hbox = HBoxContainer.new()
		_picker_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		_picker_hbox.add_theme_constant_override("separation", 6)
		pscroll.add_child(_picker_hbox)

		var bottom_panel := PanelContainer.new()
		bottom_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_footer_bar_style())
		main_vbox.add_child(bottom_panel)

		var bottom_bar := HBoxContainer.new()
		bottom_bar.add_theme_constant_override("separation", 12)
		bottom_panel.add_child(bottom_bar)

		var sscroll := ScrollContainer.new()
		sscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sscroll.custom_minimum_size = Vector2(0, 88)
		sscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		SabronisUITheme.enable_touch_drag_scroll(sscroll)
		bottom_bar.add_child(sscroll)

		_slots_hbox = HBoxContainer.new()
		_slots_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		_slots_hbox.add_theme_constant_override("separation", 6)
		sscroll.add_child(_slots_hbox)

		_btn_finish = Button.new()
		_btn_finish.custom_minimum_size = Vector2(176, 56)
		_btn_finish.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		SabronisUITheme.make_cta_button(_btn_finish, "SELESAIKAN")
		_btn_finish.add_theme_font_size_override("font_size", 18)
		_btn_finish.pressed.connect(_on_close_pressed)
		bottom_bar.add_child(_btn_finish)


func _setup_studio_world(vp: SubViewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.055, 0.067, 0.082) # #0E1115
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.48, 0.55)
	env.ambient_light_energy = 1.15

	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-35.0, 42.0, 0.0)
	key_light.light_energy = 1.7
	key_light.light_color = Color(1.0, 0.96, 0.90)
	vp.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(20.0, -135.0, 0.0)
	rim_light.light_energy = 1.0
	rim_light.light_color = Color(0.55, 0.72, 0.95)
	vp.add_child(rim_light)

	_preview_cam = Camera3D.new()
	_preview_cam.fov = 38.0
	_preview_cam.position = Vector3(0.0, 0.04, 0.95)
	vp.add_child(_preview_cam)

	_preview_pivot = Node3D.new()
	vp.add_child(_preview_pivot)


func _process(delta: float) -> void:
	if not visible or not _preview_pivot:
		return
	if not _is_dragging:
		_orbit_yaw += delta * 0.22
	_preview_pivot.rotation = Vector3(_orbit_pitch, _orbit_yaw, 0.0)


func _on_preview_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging = mb.pressed
	elif event is InputEventMouseMotion and _is_dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw += mm.relative.x * 0.012
		_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * 0.009, -0.55, 0.55)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _drag_touch_idx == -1:
			_drag_touch_idx = st.index
			_is_dragging = true
		elif not st.pressed and st.index == _drag_touch_idx:
			_drag_touch_idx = -1
			_is_dragging = false
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _drag_touch_idx:
			_orbit_yaw += sd.relative.x * 0.012
			_orbit_pitch = clampf(_orbit_pitch + sd.relative.y * 0.009, -0.55, 0.55)


func _init_ui() -> void:
	if close_button and not close_button.pressed.is_connected(_on_close_pressed):
		close_button.pressed.connect(_on_close_pressed)
	if _player and _player.weapon_assembler:
		if not _player.weapon_assembler.stats_updated.is_connected(_on_stats_updated):
			_player.weapon_assembler.stats_updated.connect(_on_stats_updated)


func open_overlay(stash_mode: bool = false) -> void:
	_stash_mod_mode = stash_mode or (GameState != null and GameState.session_mode != "firing_range")
	_select_default_target_weapon()
	if _player:
		_player.gunsmith_open = true
		_player.set_firing(false)
		_player.set_ads(false)
	SabronisUITheme.animate_overlay_open(self, 0.18)
	set_process(true)
	refresh_ui()


func open_for_weapon(location: String, uid: String) -> void:
	_stash_mod_mode = (GameState == null or GameState.session_mode != "firing_range")
	_target_location = location
	_target_uid = uid
	_sync_target_from_owned()
	if _target_weapon_id.is_empty():
		_select_default_target_weapon()
	if _player:
		_player.gunsmith_open = true
		_player.set_firing(false)
		_player.set_ads(false)
	SabronisUITheme.animate_overlay_open(self, 0.18)
	set_process(true)
	refresh_ui()


func _on_close_pressed() -> void:
	set_process(false)
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if _player:
		_player.gunsmith_open = false
	SabronisUITheme.animate_overlay_close(self, Callable(), 0.14)
	closed.emit()


func _select_default_target_weapon() -> void:
	var owned := _get_all_owned_weapons()
	if not owned.is_empty():
		# Prefer active_weapon_slot first, then any entry
		var active_slot: String = str(GameState.get("active_weapon_slot")) if GameState else "slot_primary"
		for entry in owned:
			if str(entry.get("location", "")) == active_slot:
				_apply_owned_entry(entry)
				return
		_apply_owned_entry(owned[0])
		return

	if not _stash_mod_mode:
		var all_w := WeaponCatalog.get_all_weapons()
		if not all_w.is_empty():
			var cur_id: String = _player.weapon_assembler.current_weapon_data.id if (_player and _player.weapon_assembler and _player.weapon_assembler.current_weapon_data) else all_w[0].id
			_target_location = "sandbox"
			_target_uid = cur_id
			_target_weapon_id = cur_id
			_target_attachments = _player.weapon_assembler.equipped_attachments.duplicate() if (_player and _player.weapon_assembler) else {}
			return

	_target_location = ""
	_target_uid = ""
	_target_weapon_id = ""
	_target_attachments = {}


func _sync_target_from_owned() -> void:
	if _target_location == "sandbox":
		return
	var owned := _get_all_owned_weapons()
	for entry in owned:
		if str(entry.get("location", "")) == _target_location and (str(entry.get("uid", "")) == _target_uid or _target_uid.is_empty()):
			_apply_owned_entry(entry)
			return
	# Fallback match by uid only
	for entry in owned:
		if not _target_uid.is_empty() and str(entry.get("uid", "")) == _target_uid:
			_apply_owned_entry(entry)
			return
	_target_weapon_id = ""
	_target_attachments = {}


func _apply_owned_entry(entry: Dictionary) -> void:
	_target_location = str(entry.get("location", ""))
	_target_uid = str(entry.get("uid", ""))
	_target_weapon_id = str(entry.get("item_id", ""))
	var atts = entry.get("attachments", {})
	_target_attachments = atts.duplicate() if atts is Dictionary else {}


func _build_weapon_strip() -> void:
	if not weapon_tabs:
		return
	for ch in weapon_tabs.get_children():
		ch.queue_free()

	var entries: Array[Dictionary] = []
	if not _stash_mod_mode and GameState and GameState.session_mode == "firing_range":
		for w in WeaponCatalog.get_all_weapons():
			entries.append({
				"location": "sandbox",
				"uid": w.id,
				"item_id": w.id,
				"attachments": w.default_attachments.duplicate(),
				"label": "SANDBOX"
			})
	else:
		entries = _get_all_owned_weapons()

	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Belum ada senjata dimiliki. Beli senjata di Pasar Viktor Kolesnikov atau klaim Scav Kit!"
		empty_lbl.add_theme_font_size_override("font_size", 16)
		empty_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER)
		weapon_tabs.add_child(empty_lbl)
		return

	var f_bold := SabronisUITheme.font_bold()
	var f_reg := SabronisUITheme.font_regular()

	for entry in entries:
		var loc: String = str(entry.get("location", ""))
		var uid: String = str(entry.get("uid", ""))
		var wid: String = str(entry.get("item_id", ""))
		var loc_lbl: String = str(entry.get("label", loc.to_upper()))
		var wd: WeaponBaseData = WeaponCatalog.get_weapon(wid)
		var is_sel: bool = (loc == _target_location and uid == _target_uid)
		var r_col: Color = ItemCatalog.get_rarity_color(wid)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(194, 60)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.clip_contents = true
		btn.add_theme_stylebox_override("normal", SabronisUITheme.make_slot_style(r_col, is_sel))
		btn.add_theme_stylebox_override("hover", SabronisUITheme.make_slot_style(r_col, true))
		btn.add_theme_stylebox_override("pressed", SabronisUITheme.make_slot_style(r_col, true))

		var hbox := HBoxContainer.new()
		hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		hbox.offset_left = 8.0
		hbox.offset_top = 4.0
		hbox.offset_right = -8.0
		hbox.offset_bottom = -6.0
		hbox.add_theme_constant_override("separation", 8)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hbox)

		var txt_col := VBoxContainer.new()
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_col.alignment = BoxContainer.ALIGNMENT_CENTER
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(txt_col)

		var nm := Label.new()
		nm.text = wd.display_name if wd else wid
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		if f_bold:
			nm.add_theme_font_override("font", f_bold)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.add_child(nm)

		var sub := Label.new()
		var short_loc: String = _short_location_label(loc)
		sub.text = "%s • %s" % [short_loc, wd.caliber if wd else ""]
		sub.clip_text = true
		sub.add_theme_font_size_override("font_size", 15)
		sub.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT if is_sel else SabronisUITheme.COL_MUTED)
		if f_reg:
			sub.add_theme_font_override("font", f_reg)
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.add_child(sub)

		var tr := TextureRect.new()
		tr.texture = ItemCatalog.get_icon(wid)
		tr.custom_minimum_size = Vector2(68, 42)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(tr)

		var bar := ColorRect.new()
		bar.color = SabronisUITheme.COL_ACCENT if is_sel else r_col
		bar.anchor_left = 0.0
		bar.anchor_right = 1.0
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
		bar.offset_left = 1.0
		bar.offset_right = -1.0
		bar.offset_top = -3.0
		bar.offset_bottom = -1.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bar)

		btn.pressed.connect(_on_owned_weapon_selected.bind(entry))
		weapon_tabs.add_child(btn)


func _on_owned_weapon_selected(entry: Dictionary) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if str(entry.get("location", "")) == "sandbox":
		if _player:
			_player.equip_weapon_by_id(str(entry.get("item_id", "")))
		_target_location = "sandbox"
		_target_uid = str(entry.get("item_id", ""))
		_target_weapon_id = _target_uid
		_target_attachments = _player.weapon_assembler.equipped_attachments.duplicate() if (_player and _player.weapon_assembler) else {}
	else:
		_apply_owned_entry(entry)
	refresh_ui()


func refresh_ui() -> void:
	if not is_node_ready():
		return

	if _target_weapon_id.is_empty():
		_select_default_target_weapon()
	elif _target_location != "sandbox":
		_sync_target_from_owned()

	_build_weapon_strip()

	var w_data: WeaponBaseData = WeaponCatalog.get_weapon(_target_weapon_id) if not _target_weapon_id.is_empty() else null
	if not w_data:
		title_label.text = "AHLI SENJATA — PILIH SENJATA"
		if _ref_price_lbl:
			_ref_price_lbl.text = "Harga Referensi: 0"
		for child in stats_container.get_children():
			child.queue_free()
		if _slots_hbox:
			for ch in _slots_hbox.get_children():
				ch.queue_free()
		if _picker_hbox:
			for ch in _picker_hbox.get_children():
				ch.queue_free()
		_clear_3d_preview()
		var msg := Label.new()
		msg.text = "Tidak ada senjata dimiliki.\nKunjungi Viktor Kolesnikov untuk membeli senjata atau klaim Scav Kit!"
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		stats_container.add_child(msg)
		return

	title_label.text = "AHLI SENJATA — %s (%s)" % [w_data.display_name.to_upper(), w_data.caliber]
	if _ref_price_lbl:
		_ref_price_lbl.text = "Harga Referensi: %s" % SabronisUITheme.format_num(_compute_ref_value(w_data.id, _target_attachments))

	if not w_data.available_slots.has(_selected_slot) and not w_data.available_slots.is_empty():
		_selected_slot = w_data.available_slots[0]

	_rebuild_slot_strip(w_data)
	_rebuild_attachment_picker(w_data)
	_refresh_stats(_compute_weapon_stats(w_data, _target_attachments), w_data)
	_rebuild_3d_preview(w_data, _target_attachments)


func _compute_ref_value(wid: String, atts: Dictionary) -> int:
	var total: int = 0
	var wi := ItemCatalog.get_item(wid)
	if wi:
		total += wi.sell_price if wi.sell_price > 0 else wi.base_value
	for aid in atts.values():
		var ai := ItemCatalog.get_item(str(aid))
		if ai:
			total += ai.sell_price if ai.sell_price > 0 else ai.base_value
	return total


func _compute_weapon_stats(w: WeaponBaseData, atts: Dictionary) -> Dictionary:
	var rv: float = w.base_recoil_v
	var rh: float = w.base_recoil_h
	var ergo: float = w.base_ergo
	var noise: float = w.base_noise
	var mag_cap: int = w.base_mag_capacity
	var wt: float = w.base_weight
	var zoom_f: float = 1.15
	for slot in WeaponCatalog.SLOT_ORDER:
		var aid: String = str(atts.get(slot, ""))
		if aid.is_empty():
			continue
		var att := WeaponCatalog.get_attachment(aid)
		if not att:
			continue
		rv += att.recoil_v_mod
		rh += att.recoil_h_mod
		ergo += att.ergo_mod
		noise += att.noise_mod
		wt += att.weight_mod
		if att.mag_capacity_override > 0:
			mag_cap = att.mag_capacity_override
		if att.ads_zoom_factor > 1.0:
			zoom_f = att.ads_zoom_factor
	return {
		"final_recoil_v": maxf(0.4, rv),
		"final_recoil_h": maxf(0.2, rh),
		"final_ergo": clampf(ergo, 5.0, 100.0),
		"final_noise": maxf(30.0, noise),
		"mag_capacity": mag_cap,
		"total_weight": wt,
		"ads_zoom_factor": zoom_f
	}


func _rebuild_slot_strip(w_data: WeaponBaseData) -> void:
	if not _slots_hbox:
		return
	for ch in _slots_hbox.get_children():
		ch.queue_free()

	for slot in WeaponCatalog.SLOT_ORDER:
		if not w_data.available_slots.has(slot):
			continue
		var att_id: String = str(_target_attachments.get(slot, ""))
		var is_sel: bool = (slot == _selected_slot)
		var slot_title: String = WeaponCatalog.SLOT_LABELS.get(slot, slot.capitalize())

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(126, 82)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		var rarity_col: Color = ItemCatalog.get_rarity_color(att_id) if not att_id.is_empty() else SabronisUITheme.COL_SLOT_BORDER
		btn.add_theme_stylebox_override("normal", SabronisUITheme.make_slot_style(rarity_col, is_sel))
		btn.add_theme_stylebox_override("hover", SabronisUITheme.make_slot_style(rarity_col, true))
		btn.add_theme_stylebox_override("pressed", SabronisUITheme.make_slot_style(rarity_col, true))

		var bar := ColorRect.new()
		bar.anchor_left = 0.0
		bar.anchor_right = 1.0
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
		bar.offset_left = 1.0
		bar.offset_right = -1.0
		bar.offset_top = -3.0
		bar.offset_bottom = -1.0
		bar.color = SabronisUITheme.COL_ACCENT if is_sel else rarity_col
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bar)

		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 5.0
		vb.offset_top = 3.0
		vb.offset_right = -5.0
		vb.offset_bottom = -5.0
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		var sl_lbl := Label.new()
		sl_lbl.text = slot_title.to_upper()
		sl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl_lbl.add_theme_font_size_override("font_size", 15)
		sl_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT if is_sel else SabronisUITheme.COL_MUTED)
		sl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sl_lbl)

		var tr := TextureRect.new()
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not att_id.is_empty():
			tr.texture = ItemCatalog.get_icon(att_id)
		else:
			tr.texture = SabronisUITheme.icon("ic_cat_attachment")
			tr.modulate = Color(SabronisUITheme.COL_MUTED, 0.35)
		vb.add_child(tr)

		var name_lbl := Label.new()
		var att_data: WeaponAttachmentData = WeaponCatalog.get_attachment(att_id) if not att_id.is_empty() else null
		name_lbl.text = att_data.display_name if att_data else "Kosong"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override("font_size", 15)
		name_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT if att_data else SabronisUITheme.COL_MUTED)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(name_lbl)

		btn.pressed.connect(_on_slot_tab_pressed.bind(slot))
		_slots_hbox.add_child(btn)


func _on_slot_tab_pressed(slot: String) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_selected_slot = slot
	refresh_ui()
	SabronisUITheme.animate_tab_content(_picker_hbox, 16.0, 0.16)


func _rebuild_attachment_picker(w_data: WeaponBaseData) -> void:
	if not _picker_hbox or not _picker_title:
		return
	for ch in _picker_hbox.get_children():
		ch.queue_free()

	var slot_lbl: String = WeaponCatalog.SLOT_LABELS.get(_selected_slot, _selected_slot.capitalize())
	_picker_title.text = "ATTACHMENT KOMPATIBEL — %s" % slot_lbl.to_upper()

	var equipped_id: String = str(_target_attachments.get(_selected_slot, ""))
	var owned_counts: Dictionary = _get_owned_attachment_counts() if _stash_mod_mode else {}

	var none_btn := Button.new()
	none_btn.custom_minimum_size = Vector2(96, 76)
	none_btn.text = "LEPAS\n(None)" if _stash_mod_mode else "KOSONG\n(None)"
	none_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	SabronisUITheme.style_tab_button(none_btn, equipped_id.is_empty())
	none_btn.add_theme_font_size_override("font_size", 16)
	none_btn.pressed.connect(_on_attachment_chosen.bind(_selected_slot, ""))
	_picker_hbox.add_child(none_btn)

	var compat_atts := WeaponCatalog.get_compatible_attachments(w_data.id, _selected_slot)
	for att in compat_atts:
		var is_eq: bool = (att.id == equipped_id)
		var owned_qty: int = int(owned_counts.get(att.id, 0))
		if _stash_mod_mode and not is_eq and owned_qty <= 0:
			continue

		var cell := SabronisUITheme.make_item_cell(att.id, owned_qty if _stash_mod_mode else 1, is_eq, false, Vector2(118, 76))
		if is_eq:
			var eq_tag := Label.new()
			eq_tag.text = "AKTIF"
			eq_tag.anchor_left = 0.0
			eq_tag.anchor_top = 0.0
			eq_tag.offset_left = 5.0
			eq_tag.offset_top = 2.0
			eq_tag.add_theme_font_size_override("font_size", 15)
			eq_tag.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
			eq_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(eq_tag)
		cell.pressed.connect(_on_attachment_chosen.bind(_selected_slot, att.id))
		_picker_hbox.add_child(cell)


func _on_attachment_chosen(slot: String, att_id: String) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -4.5, 0.96, 1.04, 40)
	if _target_location == "sandbox":
		if _player:
			_player.set_weapon_attachment(slot, att_id)
			if _player.weapon_assembler:
				_target_attachments = _player.weapon_assembler.equipped_attachments.duplicate()
		refresh_ui()
		return

	if GameState and GameState.has_method("attach_mod_to_weapon"):
		var res: Dictionary = GameState.call("attach_mod_to_weapon", _target_location, _target_uid, slot, att_id)
		if _player:
			_player.interact_feedback.emit(str(res.get("message", "")), bool(res.get("ok", false)))
		_sync_target_from_owned()
		refresh_ui()
	elif _stash_mod_mode and GameState and GameState.has_method("attach_mod_from_stash"):
		var res2: Dictionary = GameState.call("attach_mod_from_stash", slot, att_id)
		if _player:
			_player.interact_feedback.emit(str(res2.get("message", "")), bool(res2.get("ok", false)))
		_target_attachments = GameState.active_attachments.duplicate()
		refresh_ui()


func _on_stats_updated(stats: Dictionary) -> void:
	if visible and _target_location == "sandbox":
		var w := WeaponCatalog.get_weapon(_target_weapon_id)
		if w:
			_refresh_stats(stats, w)


func _refresh_stats(stats: Dictionary, w: WeaponBaseData) -> void:
	if not w or not stats_container:
		return
	for child in stats_container.get_children():
		child.queue_free()

	var hdr := Label.new()
	hdr.text = "STAT DASAR"
	hdr.add_theme_font_size_override("font_size", 16)
	hdr.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		hdr.add_theme_font_override("font", fb)
	stats_container.add_child(hdr)

	var base_rec_ctrl: float = clampf(100.0 - (w.base_recoil_v * 6.0 + w.base_recoil_h * 5.0), 10.0, 98.0)
	var final_rv: float = float(stats.get("final_recoil_v", w.base_recoil_v))
	var final_rh: float = float(stats.get("final_recoil_h", w.base_recoil_h))
	var final_rec_ctrl: float = clampf(100.0 - (final_rv * 6.0 + final_rh * 5.0), 10.0, 98.0)

	var base_acc: float = clampf(96.0 - w.spread_deg * 10.0, 20.0, 98.0)
	var zoom_f: float = float(stats.get("ads_zoom_factor", 1.15))
	var final_acc: float = clampf(base_acc + (zoom_f - 1.0) * 3.5, 20.0, 99.0)

	var base_range: float = 45.0 if w.id == "wpn_m92_base" else (55.0 if w.id == "wpn_v870_shotgun_base" else (75.0 if w.id == "wpn_k9_smg_base" else (180.0 if w.id == "wpn_dmr12_base" else 120.0)))
	var final_range: float = base_range + (zoom_f - 1.0) * 18.0

	_add_stat_bar_row("Kontrol Rekoil", final_rec_ctrl, base_rec_ctrl, 100.0, false, "%.0f")
	_add_stat_bar_row("Ergonomis", float(stats.get("final_ergo", w.base_ergo)), w.base_ergo, 100.0, false, "%.0f")
	_add_stat_bar_row("Akurasi", final_acc, base_acc, 100.0, false, "%.0f")
	_add_stat_bar_row("Jarak Efektif", final_range, base_range, 260.0, false, "%.0fm")
	_add_stat_bar_row("Kapasitas Mag", float(stats.get("mag_capacity", w.base_mag_capacity)), float(w.base_mag_capacity), 60.0, false, "%.0f")
	_add_stat_bar_row("Suara", float(stats.get("final_noise", w.base_noise)), w.base_noise, 140.0, true, "%.0f dB")
	_add_stat_bar_row("Berat", float(stats.get("total_weight", w.base_weight)), w.base_weight, 6.0, true, "%.2f kg")


func _add_stat_bar_row(stat_name: String, final_val: float, base_val: float, max_val: float, lower_is_better: bool, fmt: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var row := HBoxContainer.new()
	var name_lbl := Label.new()
	name_lbl.text = stat_name
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	row.add_child(name_lbl)

	var val_lbl := Label.new()
	var diff: float = final_val - base_val
	var text_str := fmt % final_val
	var col: Color = SabronisUITheme.COL_TEXT

	if absf(diff) > 0.05:
		var is_good: bool = (diff < 0.0) if lower_is_better else (diff > 0.0)
		col = SabronisUITheme.COL_SAFE if is_good else SabronisUITheme.COL_DANGER
		var sign_str := "+" if diff > 0.0 else ""
		text_str += " (%s%s)" % [sign_str, fmt % diff]

	val_lbl.text = text_str
	val_lbl.add_theme_font_size_override("font_size", 16)
	val_lbl.add_theme_color_override("font_color", col)
	row.add_child(val_lbl)
	box.add_child(row)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 4)
	bar.max_value = max_val
	bar.value = clampf(final_val, 0.0, max_val)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, 0, 1))
	bar.add_theme_stylebox_override("fill", SabronisUITheme.make_panel(col if absf(diff) > 0.05 else SabronisUITheme.COL_ACCENT, Color.TRANSPARENT, 0, 0))
	box.add_child(bar)

	stats_container.add_child(box)


func _clear_3d_preview() -> void:
	if _preview_weapon_root and is_instance_valid(_preview_weapon_root):
		_preview_weapon_root.queue_free()
		_preview_weapon_root = null


func _rebuild_3d_preview(w_data: WeaponBaseData, equipped: Dictionary) -> void:
	_clear_3d_preview()
	if not _preview_pivot or not w_data:
		return
	var packed: PackedScene = load(w_data.scene_path) as PackedScene
	if not packed:
		return

	_preview_weapon_root = packed.instantiate() as Node3D
	if not _preview_weapon_root:
		return
	_preview_pivot.add_child(_preview_weapon_root)

	for slot in WeaponAssembler.SLOT_TO_SOCKET.keys():
		var att_id: String = str(equipped.get(slot, ""))
		if att_id.is_empty():
			continue
		var att: WeaponAttachmentData = WeaponCatalog.get_attachment(att_id)
		if not att or att.scene_path.is_empty():
			continue
		var socket := _preview_weapon_root.find_child(WeaponAssembler.SLOT_TO_SOCKET[slot], true, false) as Node3D
		if socket:
			var att_packed: PackedScene = load(att.scene_path) as PackedScene
			if att_packed:
				var inst := att_packed.instantiate() as Node3D
				if inst:
					socket.add_child(inst)

	_preview_weapon_root.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	var aabb: AABB = _compute_preview_aabb(_preview_weapon_root, _preview_pivot)
	if aabb.size.length() > 0.01:
		_preview_weapon_root.position -= aabb.get_center()
		var max_dim: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		if _preview_cam:
			_preview_cam.position = Vector3(0.0, 0.02, clampf(max_dim * 1.42, 0.45, 1.85))


func _compute_preview_aabb(node: Node3D, ref_root: Node3D) -> AABB:
	var out := AABB()
	var has_b: bool = false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh:
				var mb: AABB = mi.mesh.get_aabb()
				var xf: Transform3D = _rel_xform(mi, ref_root)
				var corners: Array[Vector3] = [
					mb.position,
					mb.position + Vector3(mb.size.x, 0, 0),
					mb.position + Vector3(0, mb.size.y, 0),
					mb.position + Vector3(0, 0, mb.size.z),
					mb.position + Vector3(mb.size.x, mb.size.y, 0),
					mb.position + Vector3(mb.size.x, 0, mb.size.z),
					mb.position + Vector3(0, mb.size.y, mb.size.z),
					mb.position + mb.size
				]
				var tb := AABB(xf * corners[0], Vector3.ZERO)
				for i in range(1, corners.size()):
					tb = tb.expand(xf * corners[i])
				out = tb if not has_b else out.merge(tb)
				has_b = true
		for ch in cur.get_children():
			stack.append(ch)
	return out


func _rel_xform(node: Node3D, ref_root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur and cur != ref_root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


# ---------------------------------------------------------------------------
# SA1 Safe Helpers
# ---------------------------------------------------------------------------

func _short_location_label(loc: String) -> String:
	match loc:
		"slot_primary":
			return "DI GANTUNGAN"
		"slot_secondary":
			return "DI PUNGGUNG"
		"slot_pistol":
			return "PISTOL"
		"stash":
			return "STASH"
		"backpack":
			return "RANSEL"
		"rig":
			return "RIG DADA"
		"pocket":
			return "SAKU"
		"sandbox":
			return "SANDBOX"
		_:
			return loc.to_upper()


func _get_all_owned_weapons() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if GameState and GameState.has_method("get_all_owned_weapons"):
		var res = GameState.call("get_all_owned_weapons")
		if res is Array:
			for e in res:
				if e is Dictionary:
					out.append(e)
			return out
	# Fallback if SA1 not yet updated
	if GameState and not GameState.active_weapon_id.is_empty():
		out.append({
			"location": "slot_primary",
			"uid": "active_primary",
			"item_id": GameState.active_weapon_id,
			"attachments": GameState.active_attachments.duplicate(),
			"label": "DI GANTUNGAN"
		})
	return out


func _get_owned_attachment_counts() -> Dictionary:
	if GameState and GameState.has_method("get_owned_attachment_counts"):
		var res = GameState.call("get_owned_attachment_counts")
		if res is Dictionary:
			return res
	var counts: Dictionary = {}
	if InventoryManager:
		for gname in ["stash", "backpack", "rig", "pocket"]:
			var g = InventoryManager.get(gname + "_grid")
			if g is Dictionary and g.has("items"):
				for e in g["items"]:
					if e is Dictionary:
						var iid := str(e.get("item_id", ""))
						var it := ItemCatalog.get_item(iid)
						if it and it.item_type == "attachment":
							counts[iid] = int(counts.get(iid, 0)) + maxi(1, int(e.get("quantity", 1)))
	return counts
