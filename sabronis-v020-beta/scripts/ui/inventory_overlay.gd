extends Control
class_name SabronisInventoryOverlay

## Arena Breakout-inspired Split-Screen Character, Equipment Doll,
## True 2D Square Tetris Grids (Pocket / Rig / Backpack / Stash / Container),
## Green Compatible Slot Highlighting (#3CC67A), and Bottom Action Bar.

signal closed
signal toast_requested(message: String, ok: bool)
signal gunsmith_requested(location: String, uid: String)
signal inspect_requested(item_id: String)

@onready var title_label: Label = $Panel/Margin/VBox/Header/TitleLabel
@onready var money_label: Label = $Panel/Margin/VBox/Header/MoneyLabel
@onready var save_btn: Button = $Panel/Margin/VBox/Header/SaveButton
@onready var close_btn: Button = $Panel/Margin/VBox/Header/CloseButton

@onready var bp_header_label: Label = $Panel/Margin/VBox/Body/LeftCol/BackpackHeader
@onready var bp_grid: GridContainer = $Panel/Margin/VBox/Body/LeftCol/BackpackScroll/BackpackGrid

@onready var right_header_label: Label = $Panel/Margin/VBox/Body/RightCol/RightTop/RightHeader
@onready var take_all_btn: Button = $Panel/Margin/VBox/Body/RightCol/RightTop/TakeAllButton
@onready var right_grid: GridContainer = $Panel/Margin/VBox/Body/RightCol/RightScroll/RightGrid

@onready var detail_name: Label = $Panel/Margin/VBox/Body/RightCol/DetailPanel/Margin/VBox/DetailName
@onready var detail_meta: Label = $Panel/Margin/VBox/Body/RightCol/DetailPanel/Margin/VBox/DetailMeta
@onready var detail_desc: Label = $Panel/Margin/VBox/Body/RightCol/DetailPanel/Margin/VBox/DetailDesc
@onready var btn_use: Button = $Panel/Margin/VBox/Body/RightCol/DetailPanel/Margin/VBox/Actions/BtnUse
@onready var btn_transfer: Button = $Panel/Margin/VBox/Body/RightCol/DetailPanel/Margin/VBox/Actions/BtnTransfer
@onready var btn_drop: Button = $Panel/Margin/VBox/Body/RightCol/DetailPanel/Margin/VBox/Actions/BtnDrop

const CELL_PX := 68.0
const EQUIP_SLOT_ORDER := ["slot_helmet", "slot_armor", "slot_backpack", "slot_primary", "slot_pistol", "slot_secondary"]
const EQUIP_SLOT_LABELS := {
	"slot_helmet": "HELM",
	"slot_armor": "ARMOR TUBUH",
	"slot_backpack": "RANSEL",
	"slot_primary": "DI GANTUNGAN",
	"slot_pistol": "PISTOL",
	"slot_secondary": "DI PUNGGUNG"
}

var _player: PlayerController
var _active_container: SabronisLootContainer = null
var _theme_applied: bool = false

# Selection state
var _sel_kind: String = "" # "" | "grid" | "equip"
var _sel_grid_name: String = "" # "pocket" | "rig" | "backpack" | "stash" | "container"
var _sel_uid: String = ""
var _sel_slot: String = ""

# Left Column UI
var _gear_val_lbl: Label
var _gear_weight_lbl: Label
var _equip_buttons: Dictionary = {} # slot_name -> Panel
var _pocket_view: SabronisTetrisGridView
var _rig_view: SabronisTetrisGridView
var _backpack_view: SabronisTetrisGridView
var _left_scroll: ScrollContainer
var _right_scroll: ScrollContainer
var _left_scroll_vbox: VBoxContainer
var _right_scroll_vbox: VBoxContainer

# Right Column UI
var _right_view: SabronisTetrisGridView
var _raid_info_card: PanelContainer
var _raid_info_lbl: Label

# Progressive container search state
var _is_searching: bool = false
var _search_elapsed: float = 0.0
var _search_duration: float = 1.0
var _search_reveal_uids: Array[String] = []
var _search_revealed_count: int = 0
var _search_banner: PanelContainer
var _search_icon: TextureRect
var _search_label: Label
var _search_bar: ProgressBar

# Bottom Action Bar (#24)
var _action_bar: PanelContainer
var _bar_thumb: TextureRect
var _bar_name_lbl: Label
var _bar_val_lbl: Label
var _bar_btn_primary: Button
var _bar_btn_gunsmith: Button
var _bar_btn_inspect: Button
var _bar_btn_transfer: Button
var _bar_btn_rotate: Button
var _bar_btn_drop: Button
var _bar_btn_clear: Button

# Touch/Mouse Drag & Drop state
var _is_dragging: bool = false
var _drag_src_kind: String = "" # "grid" | "equip"
var _drag_src_grid: String = ""
var _drag_src_slot: String = ""
var _drag_uid: String = ""
var _drag_item_id: String = ""
var _drag_qty: int = 1
var _drag_atts: Dictionary = {}
var _drag_rotated: bool = false
var _drag_pointer_pos: Vector2 = Vector2.ZERO
var _drag_ghost: PanelContainer
var _drag_ghost_icon: TextureRect
var _drag_ghost_lbl: Label
var _drag_hover_slot: String = ""

var _eq_drag_down: bool = false
var _eq_drag_active: bool = false
var _eq_drag_idx: int = -1
var _eq_drag_slot: String = ""
var _eq_drag_start: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_process(false)
	_apply_arena_style()
	resized.connect(_on_overlay_resized)
	_connect_static_buttons()
	if _player:
		_init_ui()


func _on_overlay_resized() -> void:
	if visible:
		refresh_ui()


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
		dimmer.color = Color(0.04, 0.05, 0.06, 0.85)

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

	# 1. Edge-to-Edge Top Header Bar (#101317 + 1px #282E36 bottom border)
	var header := get_node_or_null("Panel/Margin/VBox/Header") as HBoxContainer
	if header and main_vbox:
		var header_bar := PanelContainer.new()
		header_bar.name = "TopHeaderBar"
		header_bar.custom_minimum_size = Vector2(0, 54)
		header_bar.add_theme_stylebox_override("panel", SabronisUITheme.make_header_bar_style())
		main_vbox.add_child(header_bar)
		main_vbox.move_child(header_bar, 0)
		header.reparent(header_bar)

		title_label.text = "KARAKTER"
		title_label.size_flags_horizontal = Control.SIZE_FILL
		title_label.add_theme_font_size_override("font_size", 20)
		title_label.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		var f_bold := SabronisUITheme.font_bold()
		if f_bold:
			title_label.add_theme_font_override("font", f_bold)

		var pakai_tab := Button.new()
		pakai_tab.text = "PAKAI"
		pakai_tab.custom_minimum_size = Vector2(108, 42)
		SabronisUITheme.style_tab_button(pakai_tab, true)
		pakai_tab.add_theme_font_size_override("font_size", 16)
		header.add_child(pakai_tab)
		header.move_child(pakai_tab, 1)

		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(spacer)
		header.move_child(spacer, 2)

		var rub_ic := SabronisUITheme.make_icon_rect("ic_ruble", Vector2(22, 22), SabronisUITheme.COL_ACCENT)
		header.add_child(rub_ic)
		header.move_child(rub_ic, 3)

	if money_label:
		money_label.add_theme_font_size_override("font_size", 20)
		money_label.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		var f_bold_m := SabronisUITheme.font_bold()
		if f_bold_m:
			money_label.add_theme_font_override("font", f_bold_m)
	if save_btn:
		save_btn.text = "SIMPAN"
		SabronisUITheme.style_button(save_btn, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.16, 0.19, 0.23), 1)
		save_btn.custom_minimum_size = Vector2(104, 42)
		save_btn.add_theme_font_size_override("font_size", 16)
	if close_btn:
		SabronisUITheme.apply_close_icon(close_btn)
		close_btn.custom_minimum_size = Vector2(48, 42)

	# Wrap Body in padded MarginContainer
	var body := get_node_or_null("Panel/Margin/VBox/Body") as HBoxContainer
	if body and main_vbox:
		body.add_theme_constant_override("separation", 12)
		var body_margin := MarginContainer.new()
		body_margin.name = "BodyMargin"
		body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body_margin.add_theme_constant_override("margin_left", 14)
		body_margin.add_theme_constant_override("margin_top", 8)
		body_margin.add_theme_constant_override("margin_right", 14)
		body_margin.add_theme_constant_override("margin_bottom", 8)
		main_vbox.add_child(body_margin)
		body.reparent(body_margin)

	# 2. Left Column (44%: Gear Value/Weight + Scrollable Doll & Tetris Carry Grids)
	var left_col := get_node_or_null("Panel/Margin/VBox/BodyMargin/Body/LeftCol") as VBoxContainer
	if not left_col:
		left_col = get_node_or_null("Panel/Margin/VBox/Body/LeftCol") as VBoxContainer
	if left_col:
		left_col.size_flags_stretch_ratio = 0.44
		left_col.add_theme_constant_override("separation", 8)
		if bp_header_label:
			bp_header_label.visible = false
		if bp_grid:
			bp_grid.visible = false

		# Summary Bar (Orange Gear Value left, Green Weight right)
		var sum_bar := PanelContainer.new()
		sum_bar.custom_minimum_size = Vector2(0, 42)
		sum_bar.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_HEADER, SabronisUITheme.COL_SLOT_BORDER, 0, 1, 12, 6))
		left_col.add_child(sum_bar)
		left_col.move_child(sum_bar, 0)

		var sum_row := HBoxContainer.new()
		sum_row.add_theme_constant_override("separation", 8)
		sum_bar.add_child(sum_row)
		sum_row.add_child(SabronisUITheme.make_icon_rect("ic_ruble", Vector2(20, 20), SabronisUITheme.COL_ACCENT))
		_gear_val_lbl = Label.new()
		_gear_val_lbl.text = "0"
		_gear_val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_gear_val_lbl.add_theme_font_size_override("font_size", 22)
		_gear_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
		var fb := SabronisUITheme.font_bold()
		if fb:
			_gear_val_lbl.add_theme_font_override("font", fb)
		sum_row.add_child(_gear_val_lbl)

		_gear_weight_lbl = Label.new()
		_gear_weight_lbl.text = "0.00 / 70 kg"
		_gear_weight_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_gear_weight_lbl.add_theme_font_size_override("font_size", 20)
		_gear_weight_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
		if fb:
			_gear_weight_lbl.add_theme_font_override("font", fb)
		sum_row.add_child(_gear_weight_lbl)

		# Reuse BackpackScroll as Left ScrollContainer (touch-scroll safe)
		_left_scroll = left_col.get_node_or_null("BackpackScroll") as ScrollContainer
		if _left_scroll:
			_left_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			_left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			SabronisUITheme.enable_touch_drag_scroll(_left_scroll)

			_left_scroll_vbox = VBoxContainer.new()
			_left_scroll_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_left_scroll_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
			_left_scroll_vbox.add_theme_constant_override("separation", 10)
			_left_scroll.add_child(_left_scroll_vbox)

			_build_equipment_doll(_left_scroll_vbox)

			# Carry Tetris Grids: Pocket (4x1), Rig (4x3), Backpack (4x5 / 5x6)
			_pocket_view = _add_section_grid(_left_scroll_vbox, "SAKU", "pocket", false)
			_rig_view = _add_section_grid(_left_scroll_vbox, "RIG DADA", "rig", false)
			_backpack_view = _add_section_grid(_left_scroll_vbox, "RANSEL", "backpack", true)

			var left_bottom_pad := Control.new()
			left_bottom_pad.custom_minimum_size = Vector2(0, 92)
			left_bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_left_scroll_vbox.add_child(left_bottom_pad)

	# 3. Right Column (56%: Stash / Container 2D Square Tetris Grid)
	var right_col := get_node_or_null("Panel/Margin/VBox/BodyMargin/Body/RightCol") as VBoxContainer
	if not right_col:
		right_col = get_node_or_null("Panel/Margin/VBox/Body/RightCol") as VBoxContainer
	if right_col:
		right_col.size_flags_stretch_ratio = 0.56
		right_col.add_theme_constant_override("separation", 8)

		var detail_panel := right_col.get_node_or_null("DetailPanel") as Control
		if detail_panel:
			detail_panel.visible = false
		if right_grid:
			right_grid.visible = false

		if right_header_label:
			right_header_label.add_theme_font_size_override("font_size", 18)
			right_header_label.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
			var fb_r := SabronisUITheme.font_bold()
			if fb_r:
				right_header_label.add_theme_font_override("font", fb_r)
		if take_all_btn:
			SabronisUITheme.make_cta_button(take_all_btn, "AMBIL SEMUA")
			take_all_btn.custom_minimum_size = Vector2(154, 44)
			take_all_btn.add_theme_font_size_override("font_size", 17)

		# Search Banner (#12/#15)
		_search_banner = PanelContainer.new()
		_search_banner.visible = false
		_search_banner.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_CARD, SabronisUITheme.COL_ACCENT, 0, 1, 10, 6))
		right_col.add_child(_search_banner)
		right_col.move_child(_search_banner, 1)

		var sb_hbox := HBoxContainer.new()
		sb_hbox.add_theme_constant_override("separation", 10)
		_search_banner.add_child(sb_hbox)
		_search_icon = SabronisUITheme.make_icon_rect("ic_search", Vector2(22, 22), SabronisUITheme.COL_ACCENT)
		_search_icon.pivot_offset = Vector2(11, 11)
		sb_hbox.add_child(_search_icon)
		_search_label = Label.new()
		_search_label.text = "Mencari..."
		_search_label.add_theme_font_size_override("font_size", 16)
		_search_label.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
		sb_hbox.add_child(_search_label)
		_search_bar = ProgressBar.new()
		_search_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_search_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_search_bar.custom_minimum_size = Vector2(0, 10)
		_search_bar.max_value = 1.0
		_search_bar.show_percentage = false
		sb_hbox.add_child(_search_bar)

		_right_scroll = right_col.get_node_or_null("RightScroll") as ScrollContainer
		if _right_scroll:
			_right_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			SabronisUITheme.enable_touch_drag_scroll(_right_scroll)

			_right_scroll_vbox = VBoxContainer.new()
			_right_scroll_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_right_scroll_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
			_right_scroll_vbox.add_theme_constant_override("separation", 8)
			_right_scroll.add_child(_right_scroll_vbox)

			_right_view = SabronisTetrisGridView.new()
			_right_view.grid_name = "stash"
			_right_view.cell_size = CELL_PX
			_right_view.item_tapped.connect(_on_grid_item_tapped)
			_right_view.empty_cell_tapped.connect(_on_grid_empty_tapped)
			_right_view.item_drag_started.connect(_on_grid_item_drag_started)
			_right_view.item_drag_moved.connect(_on_drag_moved)
			_right_view.item_drag_ended.connect(_on_drag_ended)
			_right_scroll_vbox.add_child(_right_view)

			_raid_info_card = PanelContainer.new()
			_raid_info_card.visible = false
			_raid_info_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_raid_info_card.mouse_filter = Control.MOUSE_FILTER_PASS
			_raid_info_card.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, 0, 1, 14, 12))
			_right_scroll_vbox.add_child(_raid_info_card)

			_raid_info_lbl = Label.new()
			_raid_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_raid_info_lbl.add_theme_font_size_override("font_size", 16)
			_raid_info_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
			_raid_info_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_raid_info_card.add_child(_raid_info_lbl)

			var right_bottom_pad := Control.new()
			right_bottom_pad.custom_minimum_size = Vector2(0, 92)
			right_bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_right_scroll_vbox.add_child(right_bottom_pad)

	# 4. Docked Bottom Action Bar (#24)
	if main_vbox:
		_build_bottom_action_bar(main_vbox)


func _build_equipment_doll(parent: VBoxContainer) -> void:
	var doll_vbox := VBoxContainer.new()
	doll_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	doll_vbox.add_theme_constant_override("separation", 6)
	parent.add_child(doll_vbox)

	# Row 1: HELM | ARMOR TUBUH | RANSEL
	var row1 := HBoxContainer.new()
	row1.mouse_filter = Control.MOUSE_FILTER_PASS
	row1.add_theme_constant_override("separation", 6)
	doll_vbox.add_child(row1)
	for sname in ["slot_helmet", "slot_armor", "slot_backpack"]:
		var slot_ctrl := _create_equip_slot_button(sname, Vector2(0, 100), 1.0)
		row1.add_child(slot_ctrl)

	# Row 2: DI GANTUNGAN (wide) | PISTOL
	var row2 := HBoxContainer.new()
	row2.mouse_filter = Control.MOUSE_FILTER_PASS
	row2.add_theme_constant_override("separation", 6)
	doll_vbox.add_child(row2)
	row2.add_child(_create_equip_slot_button("slot_primary", Vector2(0, 94), 1.75))
	row2.add_child(_create_equip_slot_button("slot_pistol", Vector2(0, 94), 1.0))

	# Row 3: DI PUNGGUNG (wide)
	var row3 := HBoxContainer.new()
	row3.mouse_filter = Control.MOUSE_FILTER_PASS
	row3.add_theme_constant_override("separation", 6)
	doll_vbox.add_child(row3)
	row3.add_child(_create_equip_slot_button("slot_secondary", Vector2(0, 88), 1.0))


func _create_equip_slot_button(slot_name: String, min_sz: Vector2, stretch_ratio: float) -> Panel:
	var slot_panel := Panel.new()
	slot_panel.name = "EquipBtn_" + slot_name
	slot_panel.custom_minimum_size = min_sz
	slot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_panel.size_flags_stretch_ratio = stretch_ratio
	slot_panel.clip_contents = true
	slot_panel.gui_input.connect(_on_equip_panel_gui_input.bind(slot_panel, slot_name))
	_equip_buttons[slot_name] = slot_panel
	return slot_panel


func _add_section_grid(parent: VBoxContainer, title_txt: String, grid_key: String, show_val: bool) -> SabronisTetrisGridView:
	var hdr := Label.new()
	hdr.text = "[ %s ]" % title_txt
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		hdr.add_theme_font_override("font", fb)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hdr)

	var gv := SabronisTetrisGridView.new()
	gv.grid_name = grid_key
	gv.cell_size = CELL_PX
	gv.show_value = show_val
	gv.item_tapped.connect(_on_grid_item_tapped)
	gv.empty_cell_tapped.connect(_on_grid_empty_tapped)
	gv.item_drag_started.connect(_on_grid_item_drag_started)
	gv.item_drag_moved.connect(_on_drag_moved)
	gv.item_drag_ended.connect(_on_drag_ended)
	parent.add_child(gv)
	return gv


func _build_bottom_action_bar(main_vbox: VBoxContainer) -> void:
	_action_bar = PanelContainer.new()
	_action_bar.name = "BottomActionBar"
	_action_bar.visible = false
	_action_bar.custom_minimum_size = Vector2(0, 82)
	_action_bar.add_theme_stylebox_override("panel", SabronisUITheme.make_footer_bar_style())
	main_vbox.add_child(_action_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	_action_bar.add_child(hbox)

	var thumb_frame := PanelContainer.new()
	thumb_frame.custom_minimum_size = Vector2(72, 58)
	thumb_frame.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, 0, 1, 4, 4))
	hbox.add_child(thumb_frame)

	_bar_thumb = TextureRect.new()
	_bar_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bar_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_frame.add_child(_bar_thumb)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_theme_constant_override("separation", 2)
	hbox.add_child(info_col)

	_bar_name_lbl = Label.new()
	_bar_name_lbl.clip_text = true
	_bar_name_lbl.add_theme_font_size_override("font_size", 18)
	_bar_name_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		_bar_name_lbl.add_theme_font_override("font", fb)
	info_col.add_child(_bar_name_lbl)

	_bar_val_lbl = Label.new()
	_bar_val_lbl.clip_text = true
	_bar_val_lbl.add_theme_font_size_override("font_size", 16)
	_bar_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	info_col.add_child(_bar_val_lbl)

	_bar_btn_primary = Button.new()
	_bar_btn_primary.custom_minimum_size = Vector2(124, 52)
	SabronisUITheme.make_cta_button(_bar_btn_primary, "PAKAI")
	_bar_btn_primary.add_theme_font_size_override("font_size", 16)
	_bar_btn_primary.pressed.connect(_on_bar_primary_pressed)
	hbox.add_child(_bar_btn_primary)

	_bar_btn_gunsmith = Button.new()
	_bar_btn_gunsmith.text = "AHLI SENJATA"
	_bar_btn_gunsmith.custom_minimum_size = Vector2(138, 52)
	SabronisUITheme.style_button(_bar_btn_gunsmith)
	_bar_btn_gunsmith.add_theme_font_size_override("font_size", 17)
	_bar_btn_gunsmith.pressed.connect(_on_bar_gunsmith_pressed)
	hbox.add_child(_bar_btn_gunsmith)

	_bar_btn_inspect = Button.new()
	_bar_btn_inspect.text = "INSPECT"
	_bar_btn_inspect.custom_minimum_size = Vector2(118, 52)
	SabronisUITheme.style_button(_bar_btn_inspect, Color(0.24, 0.08, 0.09, 0.96), Color(0.92, 0.26, 0.26, 0.95), Color(0.36, 0.12, 0.13, 0.98), 2)
	_bar_btn_inspect.add_theme_font_size_override("font_size", 17)
	_bar_btn_inspect.pressed.connect(_on_bar_inspect_pressed)
	_bar_btn_inspect.visible = false
	hbox.add_child(_bar_btn_inspect)

	_bar_btn_transfer = Button.new()
	_bar_btn_transfer.text = "PINDAH"
	_bar_btn_transfer.custom_minimum_size = Vector2(114, 52)
	SabronisUITheme.style_button(_bar_btn_transfer)
	_bar_btn_transfer.add_theme_font_size_override("font_size", 17)
	_bar_btn_transfer.pressed.connect(_on_bar_transfer_pressed)
	hbox.add_child(_bar_btn_transfer)

	_bar_btn_rotate = Button.new()
	_bar_btn_rotate.text = "PUTAR 90°"
	_bar_btn_rotate.custom_minimum_size = Vector2(108, 52)
	SabronisUITheme.style_button(_bar_btn_rotate)
	_bar_btn_rotate.add_theme_font_size_override("font_size", 17)
	_bar_btn_rotate.pressed.connect(_on_bar_rotate_pressed)
	hbox.add_child(_bar_btn_rotate)

	_bar_btn_drop = Button.new()
	_bar_btn_drop.text = "BUANG"
	_bar_btn_drop.custom_minimum_size = Vector2(96, 52)
	SabronisUITheme.style_button(_bar_btn_drop, SabronisUITheme.COL_CARD, SabronisUITheme.COL_DANGER, Color(0.28, 0.11, 0.13, 0.96), 1)
	_bar_btn_drop.add_theme_font_size_override("font_size", 17)
	_bar_btn_drop.pressed.connect(_on_bar_drop_pressed)
	hbox.add_child(_bar_btn_drop)

	_bar_btn_clear = Button.new()
	SabronisUITheme.apply_close_icon(_bar_btn_clear)
	_bar_btn_clear.custom_minimum_size = Vector2(52, 52)
	_bar_btn_clear.pressed.connect(_clear_selection)
	hbox.add_child(_bar_btn_clear)


func _connect_static_buttons() -> void:
	if close_btn and not close_btn.pressed.is_connected(close_overlay):
		close_btn.pressed.connect(close_overlay)
	if save_btn and not save_btn.pressed.is_connected(_on_save_pressed):
		save_btn.pressed.connect(_on_save_pressed)
	if take_all_btn and not take_all_btn.pressed.is_connected(_on_take_all_pressed):
		take_all_btn.pressed.connect(_on_take_all_pressed)


func _init_ui() -> void:
	_connect_static_buttons()

	if InventoryManager:
		if not InventoryManager.inventory_changed.is_connected(_on_data_changed):
			InventoryManager.inventory_changed.connect(_on_data_changed)
		if not InventoryManager.stash_changed.is_connected(_on_data_changed):
			InventoryManager.stash_changed.connect(_on_data_changed)
		if not InventoryManager.economy_changed.is_connected(_on_economy_changed):
			InventoryManager.economy_changed.connect(_on_economy_changed)
	if GameState and not GameState.loadout_changed.is_connected(_on_data_changed):
		GameState.loadout_changed.connect(_on_data_changed)


func open_inventory() -> void:
	_active_container = null
	_is_searching = false
	set_process(false)
	_open_common()


func open_container(container: SabronisLootContainer) -> void:
	_active_container = container
	_setup_container_search()
	_open_common()


func _setup_container_search() -> void:
	_is_searching = false
	_search_elapsed = 0.0
	_search_reveal_uids.clear()
	_search_revealed_count = 0
	if not _active_container or not is_instance_valid(_active_container):
		return
	if bool(_active_container.get_meta("sabronis_searched", false)):
		return

	var cgrid: Dictionary = _get_container_grid()
	var items_arr = cgrid.get("items", [])
	if items_arr is Array:
		for entry in items_arr:
			if entry is Dictionary and not str(entry.get("uid", "")).is_empty():
				_search_reveal_uids.append(str(entry.get("uid", "")))

	if _search_reveal_uids.is_empty():
		_active_container.set_meta("sabronis_searched", true)
		return
	_is_searching = true
	_search_duration = minf(3.0, 0.55 + 0.35 * float(_search_reveal_uids.size()))
	set_process(true)


func _open_common() -> void:
	_sel_kind = ""
	_sel_grid_name = ""
	_sel_uid = ""
	_sel_slot = ""
	if _player:
		_player.inventory_open = true
		_player.set_firing(false)
		_player.set_ads(false)
	SabronisUITheme.animate_overlay_open(self, 0.18)
	refresh_ui()


func close_overlay() -> void:
	_active_container = null
	_is_searching = false
	set_process(false)
	_sel_kind = ""
	_sel_uid = ""
	_sel_slot = ""
	if _player:
		_player.inventory_open = false
	SabronisUITheme.animate_overlay_close(self, Callable(), 0.14)
	closed.emit()


func _process(delta: float) -> void:
	if not visible or not _is_searching:
		return
	if not _active_container or not is_instance_valid(_active_container):
		_is_searching = false
		set_process(false)
		return

	_search_elapsed += delta
	if _search_icon:
		_search_icon.rotation += delta * 4.5
	var progress: float = clampf(_search_elapsed / maxf(0.1, _search_duration), 0.0, 1.0)
	if _search_bar:
		_search_bar.value = progress
	if _search_label:
		_search_label.text = "Mencari... %.2fs" % maxf(0.0, _search_duration - _search_elapsed)

	var total_items: int = _search_reveal_uids.size()
	var target_revealed: int = mini(total_items, int(floor(progress * float(total_items))))
	if target_revealed > _search_revealed_count:
		_search_revealed_count = target_revealed
		_refresh_right_panel()

	if _search_elapsed >= _search_duration:
		_is_searching = false
		set_process(false)
		_search_revealed_count = total_items
		_active_container.set_meta("sabronis_searched", true)
		refresh_ui()


func _on_data_changed() -> void:
	if visible:
		refresh_ui()


func _on_economy_changed(_m: int, _r: int) -> void:
	if visible:
		refresh_ui()


func _get_right_cols() -> int:
	if _active_container and is_instance_valid(_active_container):
		var cg := _get_container_grid()
		return maxi(4, int(cg.get("cols", 5)))
	var sg := _get_grid("stash")
	return maxi(4, int(sg.get("cols", 8)))


func _compute_responsive_cell_sizes() -> Dictionary:
	var vp_size := get_viewport_rect().size
	var vp_h: float = vp_size.y if vp_size.y > 100.0 else 720.0
	var vp_w: float = vp_size.x if vp_size.x > 100.0 else 1280.0
	var right_avail_w: float = vp_w * 0.54 - 44.0
	var left_avail_w: float = vp_w * 0.42 - 36.0
	var target_cell: float = float(clampi(int(round(vp_h * 0.095)), 58, 76))
	var cols_right: int = maxi(4, _get_right_cols())
	var fit_right: float = floorf(right_avail_w / float(cols_right))
	var right_cell: float = clampf(maxf(target_cell, fit_right), 62.0, 90.0)
	if fit_right < right_cell:
		right_cell = clampf(fit_right, 58.0, 90.0)
	var bp_g: Dictionary = _get_grid("backpack")
	var rig_g: Dictionary = _get_grid("rig")
	var max_left_cols: int = maxi(4, maxi(int(bp_g.get("cols", 4)), int(rig_g.get("cols", 4))))
	var fit_left: float = floorf(left_avail_w / float(max_left_cols))
	var left_cell: float = clampf(maxf(target_cell, fit_left * 0.80), 62.0, 82.0)
	if fit_left < left_cell:
		left_cell = clampf(fit_left, 58.0, 82.0)
	return {"left": left_cell, "right": right_cell}


func refresh_ui() -> void:
	if not is_node_ready():
		return

	if money_label and InventoryManager:
		money_label.text = SabronisUITheme.format_num(InventoryManager.money)

	var gear_val: int = _get_total_gear_value()
	var gear_kg: float = _get_total_gear_weight()
	if _gear_val_lbl:
		_gear_val_lbl.text = SabronisUITheme.format_num(gear_val)
	if _gear_weight_lbl:
		var max_kg: float = float(InventoryManager.get("MAX_LOADOUT_WEIGHT_KG")) if InventoryManager and InventoryManager.get("MAX_LOADOUT_WEIGHT_KG") != null else 70.0
		_gear_weight_lbl.text = "%.2f / %.0f kg" % [gear_kg, max_kg]
		_gear_weight_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER if gear_kg > max_kg else SabronisUITheme.COL_SAFE)

	var cell_sizes: Dictionary = _compute_responsive_cell_sizes()
	var left_cell_px: float = float(cell_sizes.get("left", CELL_PX))
	var right_cell_px: float = float(cell_sizes.get("right", CELL_PX))

	# Refresh Left Carry Grids
	var sel_u: String = _sel_uid if _sel_kind == "grid" else ""
	if _pocket_view:
		_pocket_view.cell_size = left_cell_px
		_pocket_view.selected_uid = sel_u if _sel_grid_name == "pocket" else ""
		_pocket_view.set_grid(_get_grid("pocket"), "pocket")
	if _rig_view:
		_rig_view.cell_size = left_cell_px
		_rig_view.selected_uid = sel_u if _sel_grid_name == "rig" else ""
		_rig_view.set_grid(_get_grid("rig"), "rig")
	if _backpack_view:
		_backpack_view.cell_size = left_cell_px
		_backpack_view.selected_uid = sel_u if _sel_grid_name == "backpack" else ""
		_backpack_view.set_grid(_get_grid("backpack"), "backpack")
	if _right_view:
		_right_view.cell_size = right_cell_px

	# Refresh Equipment Doll (including green compatible slot highlights!)
	_refresh_equipment_doll()

	# Refresh Right Panel (Container or Stash or Raid Summary)
	_refresh_right_panel()

	# Refresh Bottom Action Bar
	_refresh_bottom_action_bar()


func _refresh_equipment_doll() -> void:
	var compat_slots: Array[String] = []
	if _sel_kind == "grid" and not _sel_uid.is_empty():
		var sel_entry := _get_selected_grid_entry()
		if not sel_entry.is_empty():
			compat_slots = _get_compatible_equip_slots(str(sel_entry.get("item_id", "")))

	var equip_dict: Dictionary = _get_equipment_dict()
	var f_reg := SabronisUITheme.font_regular()
	var f_bold := SabronisUITheme.font_bold()
	for slot_name in EQUIP_SLOT_ORDER:
		var slot_panel: Panel = _equip_buttons.get(slot_name, null) as Panel
		if not slot_panel:
			continue
		for ch in slot_panel.get_children():
			ch.queue_free()

		var eq_entry: Dictionary = equip_dict.get(slot_name, {}) if equip_dict.get(slot_name, {}) is Dictionary else {}
		var item_id: String = str(eq_entry.get("item_id", ""))
		var is_green_compat: bool = compat_slots.has(slot_name)
		var is_sel_slot: bool = (_sel_kind == "equip" and _sel_slot == slot_name)
		var is_active_wpn: bool = (GameState != null and str(GameState.get("active_weapon_slot")) == slot_name and not item_id.is_empty())

		if is_green_compat:
			slot_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_green_highlight_style())
		elif not item_id.is_empty():
			var r_col: Color = ItemCatalog.get_rarity_color(item_id)
			var sb := SabronisUITheme.make_slot_style(r_col, is_sel_slot or is_active_wpn)
			if sb is StyleBoxFlat and not is_sel_slot and is_active_wpn:
				(sb as StyleBoxFlat).border_color = SabronisUITheme.COL_ACCENT
			elif sb is StyleBoxTexture and not is_sel_slot and is_active_wpn:
				(sb as StyleBoxTexture).modulate_color = Color(1.22, 1.12, 1.02, 1.0)
			slot_panel.add_theme_stylebox_override("panel", sb)
		else:
			slot_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, Color("#2C333C"), 1, 1))

		# Faint silhouette when empty (opacity 0.14), or item PNG when equipped
		var tex_rect := TextureRect.new()
		tex_rect.anchor_left = 0.0
		tex_rect.anchor_top = 0.0
		tex_rect.anchor_right = 1.0
		tex_rect.anchor_bottom = 1.0
		tex_rect.offset_left = 8.0
		tex_rect.offset_top = 22.0
		tex_rect.offset_right = -8.0
		tex_rect.offset_bottom = -18.0
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not item_id.is_empty():
			tex_rect.texture = ItemCatalog.get_icon(item_id)
			tex_rect.modulate = Color.WHITE
		else:
			tex_rect.texture = SabronisUITheme.icon(_slot_silhouette_icon(slot_name))
			tex_rect.modulate = Color(SabronisUITheme.COL_SAFE, 0.42) if is_green_compat else Color(Color.WHITE, 0.14)
		slot_panel.add_child(tex_rect)

		# Top-right slot label (#7B8591, 14px)
		var slot_lbl := Label.new()
		slot_lbl.text = EQUIP_SLOT_LABELS.get(slot_name, slot_name)
		slot_lbl.anchor_left = 0.0
		slot_lbl.anchor_right = 1.0
		slot_lbl.anchor_top = 0.0
		slot_lbl.offset_left = 6.0
		slot_lbl.offset_right = -6.0
		slot_lbl.offset_top = 3.0
		slot_lbl.offset_bottom = 22.0
		slot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		slot_lbl.add_theme_font_size_override("font_size", 15)
		slot_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE if is_green_compat else Color("#7B8591"))
		if f_reg:
			slot_lbl.add_theme_font_override("font", f_reg)
		slot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_panel.add_child(slot_lbl)

		if not item_id.is_empty():
			var item: ItemData = ItemCatalog.get_item(item_id)
			var r_col: Color = ItemCatalog.get_rarity_color(item_id)
			var bar := ColorRect.new()
			bar.color = SabronisUITheme.COL_ACCENT if (is_sel_slot or is_active_wpn) else r_col
			bar.anchor_left = 0.0
			bar.anchor_right = 1.0
			bar.anchor_top = 1.0
			bar.anchor_bottom = 1.0
			bar.offset_left = 1.0
			bar.offset_right = -1.0
			bar.offset_top = -3.0
			bar.offset_bottom = -1.0
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_panel.add_child(bar)

			var nm_lbl := Label.new()
			nm_lbl.text = item.display_name if item else item_id
			nm_lbl.anchor_left = 0.0
			nm_lbl.anchor_right = 1.0
			nm_lbl.anchor_top = 1.0
			nm_lbl.anchor_bottom = 1.0
			nm_lbl.offset_left = 6.0
			nm_lbl.offset_right = -6.0
			nm_lbl.offset_top = -22.0
			nm_lbl.offset_bottom = -4.0
			nm_lbl.clip_text = true
			nm_lbl.add_theme_font_size_override("font_size", 16)
			nm_lbl.add_theme_color_override("font_color", Color("#DCE2E8"))
			nm_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
			nm_lbl.add_theme_constant_override("outline_size", 2)
			if f_bold:
				nm_lbl.add_theme_font_override("font", f_bold)
			nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_panel.add_child(nm_lbl)

			var eq_max_d: float = float(eq_entry.get("max_durability", item.max_durability if item else 0.0))
			if eq_max_d > 0.0:
				var eq_cur_d: float = clampf(float(eq_entry.get("durability", eq_max_d)), 0.0, eq_max_d)
				var d_ratio: float = eq_cur_d / maxf(1.0, eq_max_d)
				var d_col: Color = SabronisUITheme.COL_SAFE
				if eq_cur_d <= 0.001 or d_ratio < 0.30:
					d_col = SabronisUITheme.COL_DANGER
				elif d_ratio < 0.65:
					d_col = SabronisUITheme.COL_WARN

				var dur_lbl := Label.new()
				dur_lbl.text = "%d/%d" % [int(round(eq_cur_d)), int(round(eq_max_d))]
				dur_lbl.anchor_left = 0.0
				dur_lbl.anchor_top = 0.0
				dur_lbl.offset_left = 6.0
				dur_lbl.offset_top = 3.0
				dur_lbl.offset_right = 76.0
				dur_lbl.offset_bottom = 22.0
				dur_lbl.add_theme_font_size_override("font_size", 15)
				dur_lbl.add_theme_color_override("font_color", d_col)
				dur_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
				dur_lbl.add_theme_constant_override("outline_size", 2)
				if f_bold:
					dur_lbl.add_theme_font_override("font", f_bold)
				dur_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot_panel.add_child(dur_lbl)

				var dur_bg := ColorRect.new()
				dur_bg.color = Color(0.06, 0.07, 0.09, 0.90)
				dur_bg.anchor_left = 0.0
				dur_bg.anchor_right = 1.0
				dur_bg.anchor_top = 1.0
				dur_bg.anchor_bottom = 1.0
				dur_bg.offset_left = 4.0
				dur_bg.offset_right = -4.0
				dur_bg.offset_top = -7.0
				dur_bg.offset_bottom = -4.0
				dur_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot_panel.add_child(dur_bg)

				var dur_fill := ColorRect.new()
				dur_fill.color = d_col
				dur_fill.anchor_left = 0.0
				dur_fill.anchor_right = clampf(d_ratio, 0.0, 1.0)
				dur_fill.anchor_top = 0.0
				dur_fill.anchor_bottom = 1.0
				dur_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
				dur_bg.add_child(dur_fill)


func _slot_silhouette_icon(slot_name: String) -> String:
	match slot_name:
		"slot_helmet":
			return "ic_body_hp"
		"slot_armor":
			return "ic_body_hp"
		"slot_backpack":
			return "ic_backpack"
		"slot_primary", "slot_secondary", "slot_pistol":
			return "ic_cat_weapon"
		_:
			return "ic_cat_loot"


func _refresh_right_panel() -> void:
	if _search_banner:
		_search_banner.visible = _is_searching
		if _search_bar and _is_searching:
			_search_bar.value = clampf(_search_elapsed / maxf(0.1, _search_duration), 0.0, 1.0)

	var in_live_raid: bool = (GameState != null and GameState.session_mode == "raid")
	if _active_container and is_instance_valid(_active_container):
		if right_header_label:
			right_header_label.text = "ISI PETI — %s" % _active_container.display_name.to_upper()
		if take_all_btn:
			take_all_btn.visible = not _is_searching
		if _raid_info_card:
			_raid_info_card.visible = false
		if _right_view:
			_right_view.visible = true
			_right_view.show_value = true
			_right_view.selected_uid = _sel_uid if (_sel_kind == "grid" and _sel_grid_name == "container") else ""
			var hidden_map: Dictionary = {}
			if _is_searching:
				var revealed_map: Dictionary = {}
				for k in range(mini(_search_revealed_count, _search_reveal_uids.size())):
					revealed_map[_search_reveal_uids[k]] = true
				for u in _search_reveal_uids:
					if not revealed_map.has(u):
						hidden_map[u] = true
			_right_view.set_grid(_get_container_grid(), "container", hidden_map)
	elif in_live_raid:
		if right_header_label:
			right_header_label.text = "RINGKASAN RAID AKTIF"
		if take_all_btn:
			take_all_btn.visible = false
		if _right_view:
			_right_view.visible = false
		if _raid_info_card and _raid_info_lbl:
			_raid_info_card.visible = true
			var carry_val: int = _get_player_carry_value()
			var gear_val: int = _get_total_gear_value()
			_raid_info_lbl.text = "Nilai Rampasan Tas: %s\nTotal Nilai Loadout: %s\n\nStash permanen (8×12) hanya tersedia di Base Hideout.\nTap item di Saku / Rig / Ransel untuk menggunakan, memindah, memutar 90°, atau membuang item." % [
				SabronisUITheme.format_rub(carry_val),
				SabronisUITheme.format_rub(gear_val)
			]
	else:
		var stash_g: Dictionary = _get_grid("stash")
		var stash_val: int = _get_grid_value(stash_g)
		if right_header_label:
			right_header_label.text = "PENYIMPANAN (%d×%d)  —  %s" % [
				int(stash_g.get("cols", 8)),
				int(stash_g.get("rows", 12)),
				SabronisUITheme.format_rub(stash_val)
			]
		if take_all_btn:
			take_all_btn.visible = false
		if _raid_info_card:
			_raid_info_card.visible = false
		if _right_view:
			_right_view.visible = true
			_right_view.show_value = false
			_right_view.selected_uid = _sel_uid if (_sel_kind == "grid" and _sel_grid_name == "stash") else ""
			_right_view.set_grid(stash_g, "stash")


func _refresh_bottom_action_bar() -> void:
	if not _action_bar:
		return

	var item_id: String = ""
	var qty: int = 1
	var is_equip_sel: bool = false
	var grid_entry: Dictionary = {}

	if _sel_kind == "equip" and not _sel_slot.is_empty():
		var eq_dict := _get_equipment_dict()
		var eq: Dictionary = eq_dict.get(_sel_slot, {}) if eq_dict.get(_sel_slot, {}) is Dictionary else {}
		item_id = str(eq.get("item_id", ""))
		is_equip_sel = true
	elif _sel_kind == "grid" and not _sel_uid.is_empty():
		grid_entry = _get_selected_grid_entry()
		item_id = str(grid_entry.get("item_id", ""))
		qty = maxi(1, int(grid_entry.get("quantity", 1)))

	if item_id.is_empty():
		_action_bar.visible = false
		return

	var item: ItemData = ItemCatalog.get_item(item_id)
	var disp_name: String = item.display_name if item else item_id
	if qty > 1:
		disp_name = "%s (x%d)" % [disp_name, qty]
	var unit_val: int = (item.sell_price if item.sell_price > 0 else item.base_value) if item else 0
	var est_val: int = unit_val * qty

	_action_bar.visible = true
	_bar_thumb.texture = ItemCatalog.get_icon(item_id)
	_bar_name_lbl.text = disp_name
	var dur_suffix: String = ""
	var sel_src_dict: Dictionary = {}
	if is_equip_sel:
		var eq_d_map := _get_equipment_dict()
		var eq_v: Variant = eq_d_map.get(_sel_slot, {})
		sel_src_dict = eq_v as Dictionary if eq_v is Dictionary else {}
	else:
		sel_src_dict = grid_entry
	var b_max_d: float = float(sel_src_dict.get("max_durability", item.max_durability if item else 0.0))
	if b_max_d > 0.0:
		var b_cur_d: float = clampf(float(sel_src_dict.get("durability", b_max_d)), 0.0, b_max_d)
		dur_suffix = " | Dur: %d/%d" % [int(round(b_cur_d)), int(round(b_max_d))]
	_bar_val_lbl.text = "Perkiraan %s | %.2f kg%s" % [SabronisUITheme.format_rub(est_val), (item.weight_kg * qty) if item else 0.0, dur_suffix]

	var is_weapon: bool = (item != null and item.item_type == "weapon")
	var compat_slots: Array[String] = _get_compatible_equip_slots(item_id)
	var is_equippable: bool = not compat_slots.is_empty()
	var is_consumable: bool = (item != null and item.is_consumable)
	var in_base: bool = (GameState == null or GameState.session_mode != "raid")
	var in_carry: bool = (_sel_grid_name in ["pocket", "rig", "backpack"])

	if is_equip_sel:
		_bar_btn_primary.visible = true
		_bar_btn_primary.text = "LEPAS"
		_bar_btn_primary.disabled = false
		_bar_btn_gunsmith.visible = is_weapon
		if _bar_btn_inspect:
			_bar_btn_inspect.visible = false
		_bar_btn_transfer.visible = false
		_bar_btn_rotate.visible = false
		_bar_btn_drop.visible = false
	else:
		if is_equippable:
			_bar_btn_primary.visible = true
			_bar_btn_primary.text = "PAKAI"
			_bar_btn_primary.disabled = false
		elif is_consumable and in_carry:
			_bar_btn_primary.visible = true
			_bar_btn_primary.text = "GUNAKAN"
			_bar_btn_primary.disabled = false
		else:
			_bar_btn_primary.visible = false

		_bar_btn_gunsmith.visible = is_weapon
		if _bar_btn_inspect:
			_bar_btn_inspect.visible = (item != null and item.inspect_cinematic and (_sel_grid_name in ["pocket", "rig", "backpack", "stash"]))
		_bar_btn_transfer.visible = (_active_container != null) or in_base
		if _sel_grid_name == "container":
			_bar_btn_transfer.text = "AMBIL"
		elif _sel_grid_name == "stash":
			_bar_btn_transfer.text = "PINDAH"
		elif _active_container != null:
			_bar_btn_transfer.text = "TARUH"
		else:
			_bar_btn_transfer.text = "SIMPAN"

		_bar_btn_rotate.visible = true
		_bar_btn_drop.visible = in_carry


func _on_grid_item_tapped(grid_name: String, uid: String) -> void:
	if _sel_kind == "grid" and _sel_grid_name == grid_name and _sel_uid == uid:
		# Double-tap container item -> quick loot
		if grid_name == "container":
			_on_bar_transfer_pressed()
			return
		_clear_selection()
		return

	_sel_kind = "grid"
	_sel_grid_name = grid_name
	_sel_uid = uid
	_sel_slot = ""
	refresh_ui()


func _on_grid_empty_tapped(target_grid_name: String, cx: int, cy: int) -> void:
	if _sel_kind != "grid" or _sel_uid.is_empty():
		return
	var src_grid: Dictionary = _get_grid_or_container(_sel_grid_name)
	var dst_grid: Dictionary = _get_grid_or_container(target_grid_name)
	if src_grid.is_empty() or dst_grid.is_empty():
		return

	if _sel_grid_name == target_grid_name:
		var entry := _get_selected_grid_entry()
		if entry.is_empty():
			return
		var rot: bool = bool(entry.get("rotated", false))
		if InventoryManager and InventoryManager.has_method("move_item_in_grid"):
			if bool(InventoryManager.call("move_item_in_grid", src_grid, _sel_uid, cx, cy, rot)):
				if _active_container == null and SaveManager:
					SaveManager.save_game()
				refresh_ui()
		return

	# Cross-grid transfer to tapped cell if fits, else auto_transfer
	if _sel_grid_name == "stash" and GameState and GameState.session_mode == "raid" and _active_container == null:
		return
	var entry2 := _get_selected_grid_entry()
	if entry2.is_empty():
		return
	var iid: String = str(entry2.get("item_id", ""))
	var qty: int = int(entry2.get("quantity", 1))
	var atts: Dictionary = entry2.get("attachments", {}) if entry2.get("attachments", {}) is Dictionary else {}
	var rot2: bool = bool(entry2.get("rotated", false))
	var dims: Vector2i = _get_item_dims(iid, rot2)

	if InventoryManager and InventoryManager.has_method("can_place_at") and bool(InventoryManager.call("can_place_at", dst_grid, cx, cy, dims.x, dims.y, "")):
		var src_is_carry: bool = (_sel_grid_name in ["pocket", "rig", "backpack"])
		var enforce_w: bool = (target_grid_name in ["pocket", "rig", "backpack"]) and not src_is_carry
		var max_kg: float = float(InventoryManager.get("MAX_LOADOUT_WEIGHT_KG")) if InventoryManager.get("MAX_LOADOUT_WEIGHT_KG") != null else 70.0
		var entry_kg: float = InventoryManager.get_entry_weight(iid, qty, atts) if InventoryManager.has_method("get_entry_weight") else 0.0
		if enforce_w and _get_total_gear_weight() + entry_kg > max_kg + 0.001:
			toast_requested.emit("Terlalu berat (> 70 kg)!", false)
			return
		InventoryManager.call("remove_item_from_grid", src_grid, _sel_uid, qty)
		InventoryManager.call("place_item", dst_grid, iid, qty, cx, cy, rot2, atts, _sel_uid)
		_sel_grid_name = target_grid_name
		if _active_container == null and SaveManager:
			SaveManager.save_game()
		refresh_ui()
	else:
		_on_bar_transfer_pressed()


func _on_equip_slot_pressed(slot_name: String) -> void:
	# If an item is currently selected in a grid and is compatible with this slot -> EQUIP IMMEDIATELY!
	if _sel_kind == "grid" and not _sel_uid.is_empty():
		var entry := _get_selected_grid_entry()
		if not entry.is_empty():
			var iid: String = str(entry.get("item_id", ""))
			if _get_compatible_equip_slots(iid).has(slot_name):
				_equip_selected_into_slot(slot_name)
				return

	# Otherwise select the equipped slot to inspect / unequip / mod in Gunsmith
	var eq_dict := _get_equipment_dict()
	var eq: Dictionary = eq_dict.get(slot_name, {}) if eq_dict.get(slot_name, {}) is Dictionary else {}
	if eq.is_empty():
		_clear_selection()
		return

	if _sel_kind == "equip" and _sel_slot == slot_name:
		_clear_selection()
		return

	_sel_kind = "equip"
	_sel_slot = slot_name
	_sel_grid_name = ""
	_sel_uid = str(eq.get("uid", ""))
	refresh_ui()


func _equip_selected_into_slot(target_slot: String) -> void:
	if not GameState or _sel_uid.is_empty():
		return
	var override_grid: Dictionary = _get_container_grid() if _sel_grid_name == "container" else {}
	if GameState.has_method("equip_item"):
		var res: Dictionary = GameState.call("equip_item", _sel_grid_name, _sel_uid, target_slot, override_grid)
		toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
		if bool(res.get("ok", false)):
			_clear_selection()
		else:
			refresh_ui()


func _on_bar_primary_pressed() -> void:
	if _sel_kind == "equip" and not _sel_slot.is_empty():
		if GameState and GameState.has_method("unequip_item"):
			var dest: String = "stash" if (GameState.session_mode != "raid") else "backpack"
			var res: Dictionary = GameState.call("unequip_item", _sel_slot, dest)
			toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
			if bool(res.get("ok", false)):
				_clear_selection()
		return

	if _sel_kind != "grid" or _sel_uid.is_empty():
		return
	var entry := _get_selected_grid_entry()
	if entry.is_empty():
		return
	var iid: String = str(entry.get("item_id", ""))
	var compat := _get_compatible_equip_slots(iid)
	if not compat.is_empty():
		# Pass "" so GameState.equip_item picks an empty compatible slot first (e.g. slot_primary -> slot_secondary)
		_equip_selected_into_slot("")
		return

	var item: ItemData = ItemCatalog.get_item(iid)
	if item and item.is_consumable and (_sel_grid_name in ["pocket", "rig", "backpack"]):
		if (not item.med_role.is_empty() or item.category == "MEDICAL") and _player and _player.has_method("start_medical_action"):
			var grid_n: String = _sel_grid_name
			var item_u: String = _sel_uid
			_clear_selection()
			close_overlay()
			_player.call("start_medical_action", iid, grid_n, item_u)
			return
		if InventoryManager and InventoryManager.has_method("use_grid_item"):
			var eff: Dictionary = InventoryManager.call("use_grid_item", _sel_grid_name, _sel_uid)
			if not eff.is_empty():
				toast_requested.emit("Dipakai: %s" % str(eff.get("display_name", item.display_name)), true)
				_clear_selection()


func _on_bar_gunsmith_pressed() -> void:
	var loc: String = ""
	var uid: String = ""
	if _sel_kind == "equip" and not _sel_slot.is_empty():
		loc = _sel_slot
		var eq_var: Variant = _get_equipment_dict().get(_sel_slot, {})
		var eq: Dictionary = eq_var as Dictionary if eq_var is Dictionary else {}
		uid = str(eq.get("uid", ""))
	elif _sel_kind == "grid" and not _sel_uid.is_empty():
		loc = _sel_grid_name
		uid = _sel_uid
	if loc.is_empty():
		return
	gunsmith_requested.emit(loc, uid)


func _on_bar_inspect_pressed() -> void:
	if _sel_kind != "grid" or _sel_uid.is_empty() or not InventoryManager:
		return
	var grid: Dictionary = InventoryManager.get_grid_by_name(_sel_grid_name)
	var entry: Dictionary = InventoryManager.get_item_by_uid(grid, _sel_uid)
	if entry.is_empty():
		return
	var item_id: String = str(entry.get("item_id", ""))
	var item: ItemData = ItemCatalog.get_item(item_id) if ItemCatalog else null
	if not item or not item.inspect_cinematic:
		return
	close_overlay()
	inspect_requested.emit(item_id)


func _on_bar_transfer_pressed() -> void:
	if _sel_kind != "grid" or _sel_uid.is_empty() or not InventoryManager:
		return
	var src := _get_grid_or_container(_sel_grid_name)
	if src.is_empty():
		return

	var ok: bool = false
	var msg: String = ""
	if _sel_grid_name == "container" or _sel_grid_name == "stash":
		# Move into player carry grids (pocket -> rig -> backpack)
		for dst_name in ["backpack", "rig", "pocket"]:
			var dst := _get_grid(dst_name)
			if dst.is_empty():
				continue
			if InventoryManager.has_method("auto_transfer"):
				var res: Dictionary = InventoryManager.call("auto_transfer", _sel_uid, src, dst, true)
				if bool(res.get("ok", false)):
					ok = true
					break
				msg = str(res.get("message", ""))
	else:
		var dst2: Dictionary = _get_container_grid() if _active_container else _get_grid("stash")
		if not dst2.is_empty() and InventoryManager.has_method("auto_transfer"):
			var res2: Dictionary = InventoryManager.call("auto_transfer", _sel_uid, src, dst2, false)
			ok = bool(res2.get("ok", false))
			msg = str(res2.get("message", ""))

	if ok:
		if (_sel_grid_name == "container" or _sel_grid_name == "stash") and SabronisAudio:
			SabronisAudio.play_sfx("sfx_loot_pickup", -3.0, 0.95, 1.05, 50)
		elif SabronisAudio:
			SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
		_clear_selection()
		if _active_container == null and SaveManager:
			SaveManager.save_game()
	else:
		toast_requested.emit(msg if not msg.is_empty() else "Grid tujuan penuh / terlalu berat!", false)
		refresh_ui()


func _on_bar_rotate_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if _sel_kind != "grid" or _sel_uid.is_empty() or not InventoryManager:
		return
	var g := _get_grid_or_container(_sel_grid_name)
	if g.is_empty():
		return
	if InventoryManager.has_method("rotate_item"):
		var ok: bool = bool(InventoryManager.call("rotate_item", g, _sel_uid))
		if not ok:
			toast_requested.emit("Tidak ada ruang untuk memutar item 90°!", false)
		else:
			if _active_container == null and SaveManager:
				SaveManager.save_game()
			refresh_ui()


func _on_bar_drop_pressed() -> void:
	if _sel_kind != "grid" or _sel_uid.is_empty():
		return
	if not (_sel_grid_name in ["pocket", "rig", "backpack"]):
		return
	if _player and _player.has_method("drop_item_from_grid"):
		if bool(_player.call("drop_item_from_grid", _sel_grid_name, _sel_uid)):
			_clear_selection()
			return
	var g := _get_grid(_sel_grid_name)
	if InventoryManager and InventoryManager.has_method("remove_item_from_grid") and not g.is_empty():
		InventoryManager.call("remove_item_from_grid", g, _sel_uid, -1)
		_clear_selection()


# ---------------------------------------------------------------------------
# TOUCH / MOUSE DRAG & DROP + REAL-TIME TETRIS HIGHLIGHT + ROTATE (R)
# ---------------------------------------------------------------------------

func _ensure_drag_ghost() -> void:
	if _drag_ghost and is_instance_valid(_drag_ghost):
		return
	_drag_ghost = PanelContainer.new()
	_drag_ghost.name = "DragGhost"
	_drag_ghost.visible = false
	_drag_ghost.z_index = 120
	_drag_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_ghost.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.10, 0.12, 0.16, 0.90), SabronisUITheme.COL_ACCENT, 0, 2))
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_drag_ghost.add_child(vb)
	_drag_ghost_icon = TextureRect.new()
	_drag_ghost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_drag_ghost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_drag_ghost_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drag_ghost_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_drag_ghost_icon)
	_drag_ghost_lbl = Label.new()
	_drag_ghost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drag_ghost_lbl.add_theme_font_size_override("font_size", 14)
	_drag_ghost_lbl.add_theme_color_override("font_color", Color.WHITE)
	_drag_ghost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_drag_ghost_lbl)
	add_child(_drag_ghost)


func _set_scroll_locked(locked: bool) -> void:
	var mode := ScrollContainer.SCROLL_MODE_DISABLED if locked else ScrollContainer.SCROLL_MODE_AUTO
	if _left_scroll:
		_left_scroll.vertical_scroll_mode = mode
	if _right_scroll:
		_right_scroll.vertical_scroll_mode = mode


func _all_grid_views() -> Array[SabronisTetrisGridView]:
	var out: Array[SabronisTetrisGridView] = []
	for gv in [_pocket_view, _rig_view, _backpack_view, _right_view]:
		if gv and is_instance_valid(gv) and gv.visible:
			out.append(gv)
	return out


func _clear_all_drag_previews() -> void:
	for gv in [_pocket_view, _rig_view, _backpack_view, _right_view]:
		if gv and is_instance_valid(gv):
			gv.clear_drag_preview()
	if not _drag_hover_slot.is_empty():
		var prev_p: Panel = _equip_buttons.get(_drag_hover_slot, null) as Panel
		if prev_p:
			prev_p.modulate = Color.WHITE
		_drag_hover_slot = ""


func _on_grid_item_drag_started(grid_name: String, uid: String, pointer_global_pos: Vector2) -> void:
	var g := _get_grid_or_container(grid_name)
	if g.is_empty() or not InventoryManager:
		return
	var entry: Dictionary = InventoryManager.get_item_by_uid(g, uid)
	if entry.is_empty():
		return
	_is_dragging = true
	_drag_src_kind = "grid"
	_drag_src_grid = grid_name
	_drag_src_slot = ""
	_drag_uid = uid
	_drag_item_id = str(entry.get("item_id", ""))
	_drag_qty = maxi(1, int(entry.get("quantity", 1)))
	_drag_atts = (entry.get("attachments", {}) as Dictionary).duplicate(true)
	_drag_rotated = bool(entry.get("rotated", false))
	_sel_kind = "grid"
	_sel_grid_name = grid_name
	_sel_uid = uid
	_sel_slot = ""
	_set_scroll_locked(true)
	_show_drag_ghost(pointer_global_pos)
	_on_drag_moved(pointer_global_pos)


func _on_equip_panel_gui_input(event: InputEvent, panel: Control, slot_name: String) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not st.canceled and not _eq_drag_down:
			_eq_drag_down = true
			_eq_drag_active = false
			_eq_drag_idx = st.index
			_eq_drag_slot = slot_name
			_eq_drag_start = panel.get_global_transform_with_canvas() * st.position
			accept_event()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not _eq_drag_down:
			_eq_drag_down = true
			_eq_drag_active = false
			_eq_drag_idx = -2
			_eq_drag_slot = slot_name
			_eq_drag_start = mb.global_position
			accept_event()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_R:
			if _is_dragging:
				_drag_rotated = not _drag_rotated
				_show_drag_ghost(_drag_pointer_pos)
				_on_drag_moved(_drag_pointer_pos)
			elif _sel_kind == "grid" and not _sel_uid.is_empty():
				_on_bar_rotate_pressed()
			return

	if not _eq_drag_down:
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _eq_drag_idx:
			if not _eq_drag_active and (sd.position - _eq_drag_start).length() > 14.0:
				_start_equip_drag(_eq_drag_slot, sd.position)
			elif _eq_drag_active:
				_on_drag_moved(sd.position)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if (not st.pressed or st.canceled) and st.index == _eq_drag_idx:
			var was_act := _eq_drag_active
			var sname := _eq_drag_slot
			_eq_drag_down = false
			_eq_drag_active = false
			_eq_drag_idx = -1
			_eq_drag_slot = ""
			if was_act:
				_on_drag_ended(st.position)
			elif not st.canceled:
				_on_equip_slot_pressed(sname)
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _eq_drag_idx == -2:
			var mm := event as InputEventMouseMotion
			if not _eq_drag_active and (mm.global_position - _eq_drag_start).length() > 14.0:
				_start_equip_drag(_eq_drag_slot, mm.global_position)
			elif _eq_drag_active:
				_on_drag_moved(mm.global_position)
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _eq_drag_idx == -2:
			var was_act := _eq_drag_active
			var sname := _eq_drag_slot
			_eq_drag_down = false
			_eq_drag_active = false
			_eq_drag_idx = -1
			_eq_drag_slot = ""
			if was_act:
				_on_drag_ended(mb.global_position)
			else:
				_on_equip_slot_pressed(sname)


func _start_equip_drag(slot_name: String, pointer_pos: Vector2) -> void:
	var eq_dict := _get_equipment_dict()
	var eq: Dictionary = eq_dict.get(slot_name, {}) as Dictionary
	if eq.is_empty():
		return
	_eq_drag_active = true
	_is_dragging = true
	_drag_src_kind = "equip"
	_drag_src_grid = ""
	_drag_src_slot = slot_name
	_drag_uid = str(eq.get("uid", ""))
	_drag_item_id = str(eq.get("item_id", ""))
	_drag_qty = 1
	_drag_atts = (eq.get("attachments", {}) as Dictionary).duplicate(true)
	_drag_rotated = false
	_set_scroll_locked(true)
	_show_drag_ghost(pointer_pos)
	_on_drag_moved(pointer_pos)


func _show_drag_ghost(pointer_pos: Vector2) -> void:
	_ensure_drag_ghost()
	_drag_pointer_pos = pointer_pos
	var dims: Vector2i = _get_item_dims(_drag_item_id, _drag_rotated)
	var px_sz := Vector2(maxf(52.0, float(dims.x) * 52.0), maxf(52.0, float(dims.y) * 52.0))
	_drag_ghost.size = px_sz
	_drag_ghost.global_position = pointer_pos - px_sz * 0.5
	_drag_ghost_icon.texture = ItemCatalog.get_icon(_drag_item_id)
	var it: ItemData = ItemCatalog.get_item(_drag_item_id)
	_drag_ghost_lbl.text = (it.display_name if it else _drag_item_id) + (" [R]" if _drag_rotated else "")
	_drag_ghost.visible = true


func _compute_drop_cell(gv: SabronisTetrisGridView, pointer_pos: Vector2, dst_grid: Dictionary) -> Dictionary:
	var local_pos: Vector2 = gv.get_global_transform_with_canvas().affine_inverse() * pointer_pos
	var dims: Vector2i = _get_item_dims(_drag_item_id, _drag_rotated)
	var cols: int = maxi(1, int(dst_grid.get("cols", 4)))
	var rows: int = maxi(1, int(dst_grid.get("rows", 4)))
	var cx: int = clampi(int(floor(local_pos.x / gv.cell_size - float(dims.x) * 0.5 + 0.5)), 0, maxi(0, cols - dims.x))
	var cy: int = clampi(int(floor(local_pos.y / gv.cell_size - float(dims.y) * 0.5 + 0.5)), 0, maxi(0, rows - dims.y))
	var ignore_uid: String = _drag_uid if (_drag_src_kind == "grid" and _drag_src_grid == gv.grid_name) else ""
	var valid: bool = InventoryManager != null and InventoryManager.can_place_at(dst_grid, cx, cy, dims.x, dims.y, ignore_uid)
	return {"cx": cx, "cy": cy, "w": dims.x, "h": dims.y, "valid": valid}


func _on_drag_moved(pointer_global_pos: Vector2) -> void:
	if not _is_dragging:
		return
	_drag_pointer_pos = pointer_global_pos
	if _drag_ghost:
		_drag_ghost.global_position = pointer_global_pos - _drag_ghost.size * 0.5
	_clear_all_drag_previews()

	for sname in _equip_buttons.keys():
		var p: Panel = _equip_buttons[sname] as Panel
		if p and p.visible and p.get_global_rect().has_point(pointer_global_pos):
			var compat: bool = _get_compatible_equip_slots(_drag_item_id).has(sname)
			p.modulate = Color(0.45, 1.0, 0.55) if compat else Color(1.0, 0.40, 0.40)
			_drag_hover_slot = sname
			return

	for gv in _all_grid_views():
		if gv.get_global_rect().has_point(pointer_global_pos):
			var dst_grid := _get_grid_or_container(gv.grid_name)
			if dst_grid.is_empty():
				return
			var info := _compute_drop_cell(gv, pointer_global_pos, dst_grid)
			gv.set_grid_drag_preview(int(info["cx"]), int(info["cy"]), int(info["w"]), int(info["h"]), bool(info["valid"]))
			return


func _on_drag_ended(pointer_global_pos: Vector2) -> void:
	if not _is_dragging:
		return
	_is_dragging = false
	_set_scroll_locked(false)
	if _drag_ghost:
		_drag_ghost.visible = false
	_clear_all_drag_previews()

	# 1. Dropped onto an Equipment Slot
	for sname in _equip_buttons.keys():
		var p: Panel = _equip_buttons[sname] as Panel
		if p and p.visible and p.get_global_rect().has_point(pointer_global_pos):
			if _drag_src_kind == "grid" and _get_compatible_equip_slots(_drag_item_id).has(sname):
				_sel_kind = "grid"
				_sel_grid_name = _drag_src_grid
				_sel_uid = _drag_uid
				_equip_selected_into_slot(sname)
			elif _drag_src_kind == "grid":
				toast_requested.emit("Slot %s tidak cocok untuk item ini!" % sname.replace("slot_", "").to_upper(), false)
			return

	# 2. Dropped onto a Tetris Grid
	for gv in _all_grid_views():
		if gv.get_global_rect().has_point(pointer_global_pos):
			var dst_name: String = gv.grid_name
			var dst_grid := _get_grid_or_container(dst_name)
			if dst_grid.is_empty() or not InventoryManager:
				return
			var info := _compute_drop_cell(gv, pointer_global_pos, dst_grid)
			var cx: int = int(info["cx"])
			var cy: int = int(info["cy"])
			var valid: bool = bool(info["valid"])

			if _drag_src_kind == "equip":
				if dst_name in ["pocket", "rig", "backpack", "stash"] and GameState:
					var res: Dictionary = GameState.unequip_item(_drag_src_slot, dst_name)
					toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
					if bool(res.get("ok", false)):
						_clear_selection()
				return

			if _drag_src_grid == dst_name:
				if valid and InventoryManager.move_item_in_grid(dst_grid, _drag_uid, cx, cy, _drag_rotated):
					if _active_container == null and SaveManager:
						SaveManager.save_game()
					refresh_ui()
				return

			if _drag_src_grid == "stash" and GameState and GameState.session_mode == "raid" and _active_container == null:
				return
			var src_grid := _get_grid_or_container(_drag_src_grid)
			if src_grid.is_empty():
				return
			var enforce_w: bool = (dst_name in ["pocket", "rig", "backpack"]) and not (_drag_src_grid in ["pocket", "rig", "backpack"])
			var max_kg: float = float(InventoryManager.get("MAX_LOADOUT_WEIGHT_KG")) if InventoryManager.get("MAX_LOADOUT_WEIGHT_KG") != null else 70.0
			var it: ItemData = ItemCatalog.get_item(_drag_item_id)
			if enforce_w and it and _get_total_gear_weight() + it.weight_kg * float(_drag_qty) > max_kg + 0.001:
				toast_requested.emit("Terlalu berat (> 70 kg)!", false)
				return
			if valid:
				InventoryManager.remove_item_from_grid(src_grid, _drag_uid, _drag_qty)
				InventoryManager.place_item(dst_grid, _drag_item_id, _drag_qty, cx, cy, _drag_rotated, _drag_atts, _drag_uid)
				_sel_kind = "grid"
				_sel_grid_name = dst_name
				_sel_uid = _drag_uid
				if _active_container == null and SaveManager:
					SaveManager.save_game()
				refresh_ui()
			else:
				var tr_res: Dictionary = InventoryManager.auto_transfer(_drag_uid, src_grid, dst_grid, enforce_w)
				if bool(tr_res.get("ok", false)):
					_clear_selection()
					if _active_container == null and SaveManager:
						SaveManager.save_game()
				else:
					toast_requested.emit(str(tr_res.get("message", "Tidak muat!")), false)
			return


func _on_take_all_pressed() -> void:
	if not _active_container or _is_searching or not InventoryManager:
		return
	var cgrid := _get_container_grid()
	var items_arr = cgrid.get("items", [])
	if not (items_arr is Array):
		return
	var uids: Array[String] = []
	for e in items_arr:
		if e is Dictionary:
			uids.append(str(e.get("uid", "")))
	var moved_any: bool = false
	var blocked: bool = false
	for u in uids:
		var moved: bool = false
		for dst_name in ["backpack", "rig", "pocket"]:
			var dst := _get_grid(dst_name)
			if not dst.is_empty() and InventoryManager.has_method("auto_transfer"):
				var res: Dictionary = InventoryManager.call("auto_transfer", u, cgrid, dst, true)
				if bool(res.get("ok", false)):
					moved = true
					moved_any = true
					break
		if not moved:
			blocked = true
	if blocked:
		toast_requested.emit("Sebagian item tidak muat — Ransel/Rig penuh!", false)
	elif moved_any:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_loot_pickup", -2.5, 0.95, 1.05, 60)
		toast_requested.emit("Semua loot dipindahkan.", true)
	refresh_ui()


func _on_save_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	var ok: bool = SaveManager.save_game() if SaveManager else false
	toast_requested.emit("Progres Loadout & Stash tersimpan!" if ok else "Gagal menyimpan file save.", ok)


func _clear_selection() -> void:
	_sel_kind = ""
	_sel_grid_name = ""
	_sel_uid = ""
	_sel_slot = ""
	refresh_ui()


# ---------------------------------------------------------------------------
# SA1 Contract Safe Accessors (works seamlessly before & after SA1 finishes)
# ---------------------------------------------------------------------------

func _get_grid(gname: String) -> Dictionary:
	if not InventoryManager:
		return {}
	if InventoryManager.has_method("get_grid_by_name"):
		var g = InventoryManager.call("get_grid_by_name", gname)
		if g is Dictionary:
			return g
	var prop = InventoryManager.get(gname + "_grid")
	if prop is Dictionary:
		return prop
	return {"name": gname, "cols": 8 if gname == "stash" else 4, "rows": 12 if gname == "stash" else (1 if gname == "pocket" else (3 if gname == "rig" else 5)), "items": []}


func _get_container_grid() -> Dictionary:
	if not _active_container or not is_instance_valid(_active_container):
		return {}
	var cg = _active_container.get("loot_grid")
	if cg is Dictionary and not cg.is_empty():
		return cg
	return {"name": "container", "cols": 5, "rows": 4, "items": []}


func _get_grid_or_container(gname: String) -> Dictionary:
	if gname == "container":
		return _get_container_grid()
	return _get_grid(gname)


func _get_selected_grid_entry() -> Dictionary:
	var g := _get_grid_or_container(_sel_grid_name)
	if g.is_empty() or _sel_uid.is_empty():
		return {}
	if InventoryManager and InventoryManager.has_method("get_item_by_uid"):
		var res = InventoryManager.call("get_item_by_uid", g, _sel_uid)
		if res is Dictionary:
			return res
	var items_arr = g.get("items", [])
	if items_arr is Array:
		for e in items_arr:
			if e is Dictionary and str(e.get("uid", "")) == _sel_uid:
				return e
	return {}


func _get_equipment_dict() -> Dictionary:
	if GameState:
		var eq = GameState.get("equipment")
		if eq is Dictionary:
			return eq
	return {}


func _get_compatible_equip_slots(item_id: String) -> Array[String]:
	var out: Array[String] = []
	if GameState and GameState.has_method("get_compatible_equip_slots"):
		var res = GameState.call("get_compatible_equip_slots", item_id)
		if res is Array:
			for s in res:
				out.append(str(s))
			return out
	var it: ItemData = ItemCatalog.get_item(item_id)
	if not it:
		return out
	if it.item_type == "weapon":
		if it.subtype == "pistol":
			out.append("slot_pistol")
		else:
			out.append("slot_primary")
			out.append("slot_secondary")
	elif item_id == "loot_gear_ballistic_helmet":
		out.append("slot_helmet")
	elif item_id == "loot_gear_plate_carrier":
		out.append("slot_armor")
	elif item_id == "loot_gear_tactical_backpack":
		out.append("slot_backpack")
	return out


func _get_item_dims(item_id: String, rotated: bool) -> Vector2i:
	if InventoryManager and InventoryManager.has_method("get_item_dims"):
		return InventoryManager.call("get_item_dims", item_id, rotated)
	var it: ItemData = ItemCatalog.get_item(item_id)
	var w: int = it.grid_w if it else 1
	var h: int = it.grid_h if it else 1
	return Vector2i(h, w) if rotated else Vector2i(w, h)


func _get_grid_value(g: Dictionary) -> int:
	if InventoryManager and InventoryManager.has_method("get_grid_value"):
		return int(InventoryManager.call("get_grid_value", g))
	var total: int = 0
	var items_arr = g.get("items", [])
	if items_arr is Array:
		for e in items_arr:
			if e is Dictionary:
				var it: ItemData = ItemCatalog.get_item(str(e.get("item_id", "")))
				if it:
					var uv: int = it.sell_price if it.sell_price > 0 else it.base_value
					total += uv * maxi(1, int(e.get("quantity", 1)))
	return total


func _get_player_carry_value() -> int:
	if InventoryManager and InventoryManager.has_method("get_player_carry_value"):
		return int(InventoryManager.call("get_player_carry_value"))
	return _get_grid_value(_get_grid("pocket")) + _get_grid_value(_get_grid("rig")) + _get_grid_value(_get_grid("backpack"))


func _get_total_gear_value() -> int:
	if GameState and GameState.has_method("get_total_gear_value"):
		return int(GameState.call("get_total_gear_value"))
	return _get_player_carry_value()


func _get_total_gear_weight() -> float:
	if GameState and GameState.has_method("get_total_gear_weight"):
		return float(GameState.call("get_total_gear_weight"))
	return 0.0
