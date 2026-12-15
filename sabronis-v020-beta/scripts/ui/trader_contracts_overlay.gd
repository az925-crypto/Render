extends Control
class_name SabronisTraderOverlay

## Arena Breakout-inspired Market & Contracts UI (#21 & #22) for Viktor Kolesnikov:
## Edge-to-edge #16191D matte dark, #111418 header & category sidebar,
## sharp 0-2px cards, Buy Detail Modal with faint grid backdrop & quantity stepper.

signal closed
signal toast_requested(message: String, ok: bool)

@onready var title_label: Label = $Panel/Margin/VBox/Header/TitleLabel
@onready var rep_label: Label = $Panel/Margin/VBox/Header/RepLabel
@onready var money_label: Label = $Panel/Margin/VBox/Header/MoneyLabel
@onready var btn_scav_kit: Button = $Panel/Margin/VBox/Header/BtnScavKit
@onready var close_btn: Button = $Panel/Margin/VBox/Header/CloseButton

@onready var tab_buy: Button = $Panel/Margin/VBox/Tabs/TabBuy
@onready var tab_sell: Button = $Panel/Margin/VBox/Tabs/TabSell
@onready var tab_contracts: Button = $Panel/Margin/VBox/Tabs/TabContracts
@onready var filter_bar: HBoxContainer = $Panel/Margin/VBox/FilterBar
@onready var list_vbox: VBoxContainer = $Panel/Margin/VBox/Scroll/ListVBox

var _player: PlayerController = null
var _active_tab: String = "buy" # "buy" | "sell" | "contracts" | "repair"
var _tab_repair: Button = null
var _buy_filter: String = "WEAPON" # "WEAPON" | "AMMO" | "ATTACHMENT" | "GEAR" | "MEDS" | "ALL"
var _theme_applied: bool = false

# Enhanced Arena Breakout Layout Nodes
var _body_split: HBoxContainer
var _cat_sidebar: VBoxContainer
var _buy_sections_vbox: VBoxContainer
var _sell_list_vbox: VBoxContainer

const BUY_CATEGORIES := [
	["WEAPON", "SENJATA", "ic_cat_weapon"],
	["AMMO", "MAGAZIN & AMUNISI", "ic_cat_ammo"],
	["ATTACHMENT", "OPTIK & ATTACHMENT", "ic_cat_attachment"],
	["GEAR", "ARMOR & GEAR", "ic_backpack"],
	["MEDS", "MEDIS & SUPLAI", "ic_medkit"],
	["ALL", "SEMUA", "ic_ruble"]
]

# Buy Detail Modal (#22)
var _buy_modal: Control
var _modal_item_id: String = ""
var _modal_qty: int = 1
var _modal_thumb: TextureRect
var _modal_rarity_bar: ColorRect
var _modal_title: Label
var _modal_meta: Label
var _modal_desc: Label
var _modal_unit_lbl: Label
var _modal_qty_lbl: Label
var _modal_total_lbl: Label
var _modal_buy_btn: Button


func _ready() -> void:
	_apply_arena_style()
	if close_btn and not close_btn.pressed.is_connected(close_overlay):
		close_btn.pressed.connect(close_overlay)
	if tab_buy:
		tab_buy.pressed.connect(_set_tab.bind("buy"))
	if tab_sell:
		tab_sell.pressed.connect(_set_tab.bind("sell"))
	if tab_contracts:
		tab_contracts.pressed.connect(_set_tab.bind("contracts"))
	if btn_scav_kit:
		btn_scav_kit.pressed.connect(_on_claim_scav_kit)

	if InventoryManager and not InventoryManager.economy_changed.is_connected(_on_economy_or_data_changed):
		InventoryManager.economy_changed.connect(_on_economy_or_data_changed)
	if GameState and not GameState.contracts_changed.is_connected(_refresh_if_visible):
		GameState.contracts_changed.connect(_refresh_if_visible)


func setup(player: PlayerController) -> void:
	_player = player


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

	var fb := SabronisUITheme.font_bold()

	# Top Header Bar (#101317)
	var header := get_node_or_null("Panel/Margin/VBox/Header") as HBoxContainer
	var tabs := get_node_or_null("Panel/Margin/VBox/Tabs") as HBoxContainer
	if header and main_vbox:
		var hbar := PanelContainer.new()
		hbar.name = "TopHeaderBar"
		hbar.custom_minimum_size = Vector2(0, 68)
		hbar.add_theme_stylebox_override("panel", SabronisUITheme.make_header_bar_style())
		main_vbox.add_child(hbar)
		main_vbox.move_child(hbar, 0)
		header.reparent(hbar)
		header.add_theme_constant_override("separation", 12)

		if tabs:
			tabs.reparent(header)
			header.move_child(tabs, 1)
			tabs.add_theme_constant_override("separation", 6)

		var rub_ic := SabronisUITheme.make_icon_rect("ic_ruble", Vector2(22, 22), SabronisUITheme.COL_ACCENT)
		header.add_child(rub_ic)
		header.move_child(rub_ic, header.get_child_count() - 3)

	if title_label:
		title_label.size_flags_horizontal = Control.SIZE_FILL
		title_label.add_theme_font_size_override("font_size", 20)
		title_label.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		if fb:
			title_label.add_theme_font_override("font", fb)
	if rep_label:
		rep_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rep_label.add_theme_font_size_override("font_size", 16)
		rep_label.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
	if money_label:
		money_label.add_theme_font_size_override("font_size", 20)
		money_label.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		if fb:
			money_label.add_theme_font_override("font", fb)
	if btn_scav_kit:
		SabronisUITheme.style_button(btn_scav_kit, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SAFE, Color(0.14, 0.22, 0.18), 1)
		btn_scav_kit.custom_minimum_size = Vector2(190, 50)
		btn_scav_kit.add_theme_font_size_override("font_size", 16)
	if close_btn:
		SabronisUITheme.apply_close_icon(close_btn)
		close_btn.custom_minimum_size = Vector2(52, 50)
		close_btn.add_theme_font_size_override("font_size", 18)

	if tab_buy:
		tab_buy.text = "BELI"
		tab_buy.custom_minimum_size = Vector2(114, 56)
		tab_buy.add_theme_font_size_override("font_size", 17)
	if tab_sell:
		tab_sell.text = "JUAL"
		tab_sell.custom_minimum_size = Vector2(114, 56)
		tab_sell.add_theme_font_size_override("font_size", 17)
	if tab_contracts:
		tab_contracts.text = "KONTRAK"
		tab_contracts.custom_minimum_size = Vector2(134, 56)
		tab_contracts.add_theme_font_size_override("font_size", 17)
	if tabs and _tab_repair == null:
		_tab_repair = Button.new()
		_tab_repair.name = "TabRepair"
		_tab_repair.text = "REPAIR"
		_tab_repair.custom_minimum_size = Vector2(118, 56)
		_tab_repair.add_theme_font_size_override("font_size", 17)
		_tab_repair.pressed.connect(_set_tab.bind("repair"))
		tabs.add_child(_tab_repair)

	if filter_bar:
		filter_bar.visible = false

	var scroll := get_node_or_null("Panel/Margin/VBox/Scroll") as ScrollContainer
	if main_vbox and scroll:
		_body_split = HBoxContainer.new()
		_body_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body_split.add_theme_constant_override("separation", 0)
		main_vbox.add_child(_body_split)

		# Left Category Sidebar (#101317 + right border #282E36)
		var side_panel := PanelContainer.new()
		side_panel.name = "CategorySidebarPanel"
		side_panel.custom_minimum_size = Vector2(232, 0)
		var side_sb := StyleBoxFlat.new()
		side_sb.bg_color = SabronisUITheme.COL_HEADER
		side_sb.border_color = SabronisUITheme.COL_HEADER_BORDER
		side_sb.border_width_right = 1
		side_sb.set_corner_radius_all(0)
		side_sb.content_margin_left = 6
		side_sb.content_margin_right = 6
		side_sb.content_margin_top = 10
		side_sb.content_margin_bottom = 10
		side_panel.add_theme_stylebox_override("panel", side_sb)
		_body_split.add_child(side_panel)

		_cat_sidebar = VBoxContainer.new()
		_cat_sidebar.add_theme_constant_override("separation", 6)
		side_panel.add_child(_cat_sidebar)

		# Right padded Scroll area (touch-scroll safe)
		var right_margin := MarginContainer.new()
		right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right_margin.add_theme_constant_override("margin_left", 14)
		right_margin.add_theme_constant_override("margin_top", 10)
		right_margin.add_theme_constant_override("margin_right", 14)
		right_margin.add_theme_constant_override("margin_bottom", 10)
		_body_split.add_child(right_margin)

		scroll.reparent(right_margin)
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		SabronisUITheme.enable_touch_drag_scroll(scroll)

		if list_vbox:
			list_vbox.mouse_filter = Control.MOUSE_FILTER_PASS

		_buy_sections_vbox = VBoxContainer.new()
		_buy_sections_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_buy_sections_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
		_buy_sections_vbox.add_theme_constant_override("separation", 12)
		list_vbox.add_child(_buy_sections_vbox)

		_sell_list_vbox = VBoxContainer.new()
		_sell_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sell_list_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
		_sell_list_vbox.add_theme_constant_override("separation", 12)
		list_vbox.add_child(_sell_list_vbox)

	_build_buy_modal()


func _build_buy_modal() -> void:
	_buy_modal = Control.new()
	_buy_modal.name = "BuyDetailModal"
	_buy_modal.visible = false
	_buy_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_buy_modal)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.025, 0.035, 0.78)
	_buy_modal.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_buy_modal.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(490, 370)
	card.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_BG, SabronisUITheme.COL_HEADER_BORDER, 0, 1, 0, 0))
	center.add_child(card)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 0)
	card.add_child(outer_vb)

	# Modal Header Bar (#111418)
	var m_hdr := PanelContainer.new()
	m_hdr.custom_minimum_size = Vector2(0, 54)
	m_hdr.add_theme_stylebox_override("panel", SabronisUITheme.make_header_bar_style())
	outer_vb.add_child(m_hdr)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	m_hdr.add_child(top)

	_modal_title = Label.new()
	_modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_title.add_theme_font_size_override("font_size", 19)
	_modal_title.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		_modal_title.add_theme_font_override("font", fb)
	top.add_child(_modal_title)

	var m_close := Button.new()
	SabronisUITheme.apply_close_icon(m_close)
	m_close.custom_minimum_size = Vector2(48, 48)
	m_close.add_theme_font_size_override("font_size", 18)
	m_close.add_theme_color_override("icon_normal_color", SabronisUITheme.COL_ACCENT)
	m_close.pressed.connect(_close_buy_modal)
	top.add_child(m_close)

	# Modal Body
	var body_pad := MarginContainer.new()
	body_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_pad.add_theme_constant_override("margin_left", 16)
	body_pad.add_theme_constant_override("margin_top", 12)
	body_pad.add_theme_constant_override("margin_right", 16)
	body_pad.add_theme_constant_override("margin_bottom", 14)
	outer_vb.add_child(body_pad)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	body_pad.add_child(vb)

	# Faint grid preview box (#22)
	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 12)
	vb.add_child(preview_row)

	var thumb_box := PanelContainer.new()
	thumb_box.custom_minimum_size = Vector2(128, 108)
	thumb_box.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, 0, 1, 6, 6))
	preview_row.add_child(thumb_box)

	var grid_bg := Control.new()
	grid_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid_bg.draw.connect(func() -> void:
		var sz := grid_bg.size
		grid_bg.draw_line(Vector2(sz.x * 0.5, 0), Vector2(sz.x * 0.5, sz.y), SabronisUITheme.COL_SLOT_BORDER, 1.0)
		grid_bg.draw_line(Vector2(0, sz.y * 0.5), Vector2(sz.x, sz.y * 0.5), SabronisUITheme.COL_SLOT_BORDER, 1.0)
	)
	thumb_box.add_child(grid_bg)

	_modal_thumb = TextureRect.new()
	_modal_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_modal_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_box.add_child(_modal_thumb)

	_modal_rarity_bar = ColorRect.new()
	_modal_rarity_bar.custom_minimum_size = Vector2(3, 104)
	preview_row.add_child(_modal_rarity_bar)

	var meta_col := VBoxContainer.new()
	meta_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_col.add_theme_constant_override("separation", 4)
	preview_row.add_child(meta_col)

	_modal_meta = Label.new()
	_modal_meta.add_theme_font_size_override("font_size", 15)
	_modal_meta.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	meta_col.add_child(_modal_meta)

	_modal_desc = Label.new()
	_modal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_desc.add_theme_font_size_override("font_size", 15)
	_modal_desc.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	meta_col.add_child(_modal_desc)

	_modal_unit_lbl = Label.new()
	_modal_unit_lbl.add_theme_font_size_override("font_size", 19)
	_modal_unit_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	meta_col.add_child(_modal_unit_lbl)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = SabronisUITheme.COL_HEADER_BORDER
	vb.add_child(sep)

	# Quantity stepper: Jumlah - 1 +
	var qty_row := HBoxContainer.new()
	qty_row.add_theme_constant_override("separation", 8)
	vb.add_child(qty_row)

	var q_lbl := Label.new()
	q_lbl.text = "Jumlah"
	q_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_lbl.add_theme_font_size_override("font_size", 16)
	q_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	qty_row.add_child(q_lbl)

	var btn_minus := Button.new()
	btn_minus.text = "-"
	btn_minus.custom_minimum_size = Vector2(52, 48)
	SabronisUITheme.style_button(btn_minus)
	btn_minus.pressed.connect(_adjust_modal_qty.bind(-1))
	qty_row.add_child(btn_minus)

	_modal_qty_lbl = Label.new()
	_modal_qty_lbl.text = "1"
	_modal_qty_lbl.custom_minimum_size = Vector2(48, 0)
	_modal_qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_qty_lbl.add_theme_font_size_override("font_size", 18)
	_modal_qty_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	qty_row.add_child(_modal_qty_lbl)

	var btn_plus := Button.new()
	btn_plus.text = "+"
	btn_plus.custom_minimum_size = Vector2(52, 48)
	SabronisUITheme.style_button(btn_plus)
	btn_plus.pressed.connect(_adjust_modal_qty.bind(1))
	qty_row.add_child(btn_plus)

	# Total + Large Orange BELI CTA
	var buy_row := HBoxContainer.new()
	buy_row.add_theme_constant_override("separation", 12)
	vb.add_child(buy_row)

	var tot_box := VBoxContainer.new()
	tot_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tot_box.alignment = BoxContainer.ALIGNMENT_CENTER
	buy_row.add_child(tot_box)

	var t_cap := Label.new()
	t_cap.text = "Total Harga"
	t_cap.add_theme_font_size_override("font_size", 16)
	t_cap.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	tot_box.add_child(t_cap)

	_modal_total_lbl = Label.new()
	_modal_total_lbl.text = "₽ 0"
	_modal_total_lbl.add_theme_font_size_override("font_size", 22)
	_modal_total_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	if fb:
		_modal_total_lbl.add_theme_font_override("font", fb)
	tot_box.add_child(_modal_total_lbl)

	_modal_buy_btn = Button.new()
	SabronisUITheme.make_cta_button(_modal_buy_btn, "BELI")
	_modal_buy_btn.custom_minimum_size = Vector2(232, 56)
	_modal_buy_btn.add_theme_font_size_override("font_size", 18)
	_modal_buy_btn.pressed.connect(_confirm_modal_buy)
	buy_row.add_child(_modal_buy_btn)


func open_overlay(initial_tab: String = "buy") -> void:
	_active_tab = initial_tab
	_close_buy_modal()
	if _player:
		_player.external_ui_open = true
		_player.set_firing(false)
		_player.set_ads(false)
		_player.reset_touch_ids()
	SabronisUITheme.animate_overlay_open(self, 0.18)
	refresh_ui()


func close_overlay() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_close_buy_modal()
	if _player:
		_player.external_ui_open = false
	SabronisUITheme.animate_overlay_close(self, Callable(), 0.14)
	closed.emit()


func _set_tab(tab_name: String) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_active_tab = tab_name
	_close_buy_modal()
	refresh_ui()
	var target_box: Control = _buy_sections_vbox if _active_tab == "buy" else _sell_list_vbox
	SabronisUITheme.animate_tab_content(target_box, 18.0, 0.18)


func _set_buy_filter(f: String) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_buy_filter = f
	refresh_ui()
	SabronisUITheme.animate_tab_content(_buy_sections_vbox, 16.0, 0.16)


func _on_economy_or_data_changed(_m: int, _r: int) -> void:
	_refresh_if_visible()


func _refresh_if_visible() -> void:
	if visible:
		refresh_ui()


func refresh_ui() -> void:
	if not is_node_ready():
		return

	var tier_info: Dictionary = GameState.get_trader_tier_info() if GameState else {"tier": 1, "label": "Tier 1 — Recruit", "next_tier_rep": 150}
	var my_tier: int = int(tier_info.get("tier", 1))
	var next_rep: int = int(tier_info.get("next_tier_rep", -1))

	title_label.text = "PASAR — VIKTOR"
	rep_label.text = "SEMUA TIER TERBUKA"
	money_label.text = SabronisUITheme.format_num(InventoryManager.money)

	if btn_scav_kit:
		btn_scav_kit.visible = GameState != null and GameState.can_claim_emergency_kit()

	SabronisUITheme.style_tab_button(tab_buy, _active_tab == "buy")
	SabronisUITheme.style_tab_button(tab_sell, _active_tab == "sell")
	SabronisUITheme.style_tab_button(tab_contracts, _active_tab == "contracts")
	if _tab_repair:
		SabronisUITheme.style_tab_button(_tab_repair, _active_tab == "repair")

	var side_panel := _body_split.get_node_or_null("CategorySidebarPanel") as Control if _body_split else null
	if side_panel:
		side_panel.visible = (_active_tab == "buy")
	if _buy_sections_vbox:
		_buy_sections_vbox.visible = (_active_tab == "buy")
		for ch in _buy_sections_vbox.get_children():
			ch.queue_free()
	if _sell_list_vbox:
		_sell_list_vbox.visible = (_active_tab != "buy")
		for ch in _sell_list_vbox.get_children():
			ch.queue_free()

	var scroll := get_node_or_null("Panel/Margin/VBox/BodyMargin/Scroll") as ScrollContainer
	if not scroll and _body_split:
		for ch in _body_split.get_children():
			if ch is MarginContainer:
				for sub in ch.get_children():
					if sub is ScrollContainer:
						scroll = sub as ScrollContainer
						break
	if scroll:
		scroll.scroll_vertical = 0

	if _active_tab == "buy":
		_rebuild_category_sidebar()
		_build_buy_grid(my_tier)
	elif _active_tab == "sell":
		_build_sell_list()
	elif _active_tab == "repair":
		_build_repair_list()
	else:
		_build_contracts_list()


func _rebuild_category_sidebar() -> void:
	if not _cat_sidebar:
		return
	for ch in _cat_sidebar.get_children():
		ch.queue_free()

	for entry in BUY_CATEGORIES:
		var cid: String = entry[0]
		var clbl: String = entry[1]
		var icon_n: String = entry[2]
		var active: bool = (_buy_filter == cid)
		var btn := Button.new()
		btn.text = clbl
		btn.icon = SabronisUITheme.icon(icon_n)
		btn.expand_icon = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 56)
		SabronisUITheme.style_sidebar_button(btn, active)
		btn.add_theme_font_size_override("font_size", 17)
		btn.add_theme_color_override("icon_normal_color", SabronisUITheme.COL_ACCENT if active else SabronisUITheme.COL_MUTED)
		btn.pressed.connect(_set_buy_filter.bind(cid))
		_cat_sidebar.add_child(btn)


func _item_matches_category(item: ItemData, cat_key: String) -> bool:
	if not item or item.buy_price <= 0:
		return false
	match cat_key:
		"WEAPON":
			return item.item_type == "weapon"
		"AMMO":
			return item.subtype == "magazine" or item.id == "loot_gear_ammo_box"
		"ATTACHMENT":
			return item.item_type == "attachment" and item.subtype != "magazine"
		"GEAR":
			return item.category == "GEAR" and item.id != "loot_gear_ammo_box"
		"MEDS":
			return (item.category in ["MEDICAL", "FOOD"] or item.is_consumable) and item.id != "loot_gear_ammo_box"
		_:
			return true


func _build_buy_grid(my_tier: int) -> void:
	if not _buy_sections_vbox:
		return

	var all_items: Array[ItemData] = ItemCatalog.get_all_items()
	var sections_to_render: Array = []
	if _buy_filter == "ALL":
		for entry in BUY_CATEGORIES:
			if entry[0] != "ALL":
				sections_to_render.append(entry)
	else:
		for entry in BUY_CATEGORIES:
			if entry[0] == _buy_filter:
				sections_to_render.append(entry)
				break

	for sec in sections_to_render:
		var cat_key: String = sec[0]
		var cat_title: String = sec[1]
		var cat_items: Array[ItemData] = []
		for item in all_items:
			if _item_matches_category(item, cat_key):
				cat_items.append(item)
		if cat_items.is_empty():
			continue

		# Section Header Bar (shown in ALL grouped mode, and also cleanly labels single category)
		var hdr_panel := PanelContainer.new()
		hdr_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		hdr_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_HEADER, SabronisUITheme.COL_HEADER_BORDER, 0, 1, 10, 6))
		_buy_sections_vbox.add_child(hdr_panel)

		var hdr_row := HBoxContainer.new()
		hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr_row.add_theme_constant_override("separation", 10)
		hdr_panel.add_child(hdr_row)

		var accent_bar := ColorRect.new()
		accent_bar.custom_minimum_size = Vector2(4, 22)
		accent_bar.color = SabronisUITheme.COL_ACCENT
		accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr_row.add_child(accent_bar)

		var hdr_lbl := Label.new()
		hdr_lbl.text = cat_title
		hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_lbl.add_theme_font_size_override("font_size", 18)
		hdr_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		var fb := SabronisUITheme.font_bold()
		if fb:
			hdr_lbl.add_theme_font_override("font", fb)
		hdr_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr_row.add_child(hdr_lbl)

		var cnt_lbl := Label.new()
		cnt_lbl.text = "%d item" % cat_items.size()
		cnt_lbl.add_theme_font_size_override("font_size", 19)
		cnt_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr_row.add_child(cnt_lbl)

		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		_buy_sections_vbox.add_child(grid)

		for item in cat_items:
			grid.add_child(_create_buy_card(item, my_tier))

	var bottom_spacer := Control.new()
	bottom_spacer.custom_minimum_size = Vector2(0, 80)
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buy_sections_vbox.add_child(bottom_spacer)


func _create_buy_card(item: ItemData, _my_tier: int) -> Panel:
	var locked: bool = false
	var can_afford: bool = (InventoryManager.money >= item.buy_price)
	var rarity_col: Color = ItemCatalog.get_rarity_color(item.id)
	var fb := SabronisUITheme.font_bold()

	var card := Panel.new()
	card.custom_minimum_size = Vector2(0, 200)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.clip_contents = true
	card.add_theme_stylebox_override("panel", SabronisUITheme.make_slot_style(rarity_col, false))
	SabronisUITheme.bind_touch_scroll_tap(card, _open_buy_modal.bind(item.id))

	var bar := ColorRect.new()
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 1.0
	bar.offset_right = -1.0
	bar.offset_top = -3.0
	bar.offset_bottom = -1.0
	bar.color = rarity_col
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(bar)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 10.0
	vb.offset_top = 8.0
	vb.offset_right = -10.0
	vb.offset_bottom = -9.0
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	var tr := TextureRect.new()
	tr.texture = ItemCatalog.get_icon(item.id)
	tr.custom_minimum_size = Vector2(0, 92)
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.modulate = Color(0.55, 0.55, 0.58, 0.7) if locked else Color.WHITE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(tr)

	var name_l := Label.new()
	name_l.text = item.display_name
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.add_theme_font_size_override("font_size", 18)
	name_l.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED if locked else SabronisUITheme.COL_TEXT)
	if fb:
		name_l.add_theme_font_override("font", fb)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_l)

	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", 6)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(price_row)

	if locked:
		price_row.add_child(SabronisUITheme.make_icon_rect("ic_lock", Vector2(16, 16), SabronisUITheme.COL_DANGER))
		var lk := Label.new()
		lk.text = "Terkunci — Tier %d" % item.trader_tier
		lk.add_theme_font_size_override("font_size", 15)
		lk.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER)
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_row.add_child(lk)
	else:
		var pr := Label.new()
		pr.text = SabronisUITheme.format_rub(item.buy_price)
		pr.add_theme_font_size_override("font_size", 17)
		pr.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT if can_afford else SabronisUITheme.COL_DANGER)
		if fb:
			pr.add_theme_font_override("font", fb)
		pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_row.add_child(pr)

	return card


func _open_buy_modal(item_id: String) -> void:
	_modal_item_id = item_id
	_modal_qty = 1
	_refresh_buy_modal()
	if _buy_modal:
		SabronisUITheme.animate_overlay_open(_buy_modal, 0.16)


func _close_buy_modal() -> void:
	if _buy_modal and _buy_modal.visible:
		SabronisUITheme.animate_overlay_close(_buy_modal, Callable(), 0.12)
	elif _buy_modal:
		_buy_modal.visible = false
	_modal_item_id = ""


func _adjust_modal_qty(delta: int) -> void:
	var item: ItemData = ItemCatalog.get_item(_modal_item_id)
	var max_q: int = 10 if (item and item.stack_limit > 1) else 5
	_modal_qty = clampi(_modal_qty + delta, 1, max_q)
	_refresh_buy_modal()


func _refresh_buy_modal() -> void:
	var item: ItemData = ItemCatalog.get_item(_modal_item_id)
	if not item or not _buy_modal:
		return
	var locked: bool = false
	var total: int = item.buy_price * _modal_qty
	var affordable: bool = (InventoryManager.money >= total)

	_modal_thumb.texture = ItemCatalog.get_icon(item.id)
	_modal_rarity_bar.color = ItemCatalog.get_rarity_color(item.id)
	_modal_title.text = "%s (%.2f kg)" % [item.display_name, item.weight_kg]
	_modal_meta.text = "%s • %dx%d Slot • Tier %d" % [item.category, item.grid_w, item.grid_h, item.trader_tier]
	_modal_desc.text = item.description
	_modal_unit_lbl.text = "Harga Unit: %s" % SabronisUITheme.format_rub(item.buy_price)
	_modal_qty_lbl.text = str(_modal_qty)
	_modal_total_lbl.text = SabronisUITheme.format_rub(total)
	_modal_total_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT if affordable else SabronisUITheme.COL_DANGER)

	if locked:
		_modal_buy_btn.text = "TERKUNCI (TIER %d)" % item.trader_tier
		_modal_buy_btn.disabled = true
	elif not affordable:
		_modal_buy_btn.text = "SALDO TIDAK CUKUP"
		_modal_buy_btn.disabled = true
	else:
		_modal_buy_btn.text = "BELI (%s)" % SabronisUITheme.format_rub(total)
		_modal_buy_btn.disabled = false


func _confirm_modal_buy() -> void:
	if _modal_item_id.is_empty():
		return
	var res: Dictionary = GameState.buy_item(_modal_item_id, _modal_qty)
	if bool(res.get("ok", false)) and SabronisAudio:
		SabronisAudio.play_sfx("sfx_trader_deal", -1.5, 0.97, 1.03)
	toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
	_close_buy_modal()
	refresh_ui()


func _build_sell_list() -> void:
	if not _sell_list_vbox:
		return
	var entries: Array[Dictionary] = []

	var stash_g = InventoryManager.get("stash_grid") if InventoryManager else null
	if stash_g is Dictionary and stash_g.has("items"):
		var items_arr = stash_g.get("items", [])
		if items_arr is Array:
			for entry in items_arr:
				if not (entry is Dictionary):
					continue
				var uid: String = str(entry.get("uid", ""))
				var item_id: String = str(entry.get("item_id", ""))
				var qty: int = maxi(1, int(entry.get("quantity", 1)))
				if uid.is_empty() or item_id.is_empty():
					continue
				entries.append({"item_id": item_id, "qty": qty, "uid": uid, "legacy_idx": -1})
	else:
		for i in range(InventoryManager.stash_slots.size()):
			var slot: Dictionary = InventoryManager.stash_slots[i]
			if slot.is_empty():
				continue
			entries.append({
				"item_id": str(slot.get("item_id", "")),
				"qty": maxi(1, int(slot.get("quantity", 1))),
				"uid": "",
				"legacy_idx": i
			})

	if entries.is_empty():
		var empty_card := _make_row_panel(SabronisUITheme.COL_SLOT_BORDER, 96)
		var empty_lbl := Label.new()
		empty_lbl.text = "Penyimpanan kosong. Bawa pulang loot dari Raid untuk dijual ke Viktor."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 17)
		empty_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_card.add_child(empty_lbl)
		_sell_list_vbox.add_child(empty_card)
		return

	var sell_grid := GridContainer.new()
	sell_grid.name = "SellCardGrid"
	sell_grid.columns = 2
	sell_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	sell_grid.add_theme_constant_override("h_separation", 12)
	sell_grid.add_theme_constant_override("v_separation", 12)
	_sell_list_vbox.add_child(sell_grid)

	for e in entries:
		sell_grid.add_child(_create_sell_card(str(e["item_id"]), int(e["qty"]), str(e["uid"]), int(e["legacy_idx"])))

	var sell_spacer := Control.new()
	sell_spacer.custom_minimum_size = Vector2(0, 84)
	sell_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sell_list_vbox.add_child(sell_spacer)


func _create_sell_card(item_id: String, qty: int, uid: String, legacy_idx: int) -> PanelContainer:
	var item: ItemData = ItemCatalog.get_item(item_id)
	var unit_sell: int = item.sell_price if (item and item.sell_price > 0) else 50
	var rarity_col: Color = ItemCatalog.get_rarity_color(item_id)
	var fb := SabronisUITheme.font_bold()

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 146)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", SabronisUITheme.make_slot_style(rarity_col, false))

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_bottom", 12)
	card.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_theme_constant_override("separation", 10)
	pad.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_PASS
	top_row.add_theme_constant_override("separation", 14)
	vbox.add_child(top_row)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(4, 78)
	bar.color = rarity_col
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(bar)

	var thumb_frame := PanelContainer.new()
	thumb_frame.custom_minimum_size = Vector2(82, 82)
	thumb_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_frame.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, 2, 1, 6, 6))
	top_row.add_child(thumb_frame)

	var thumb := TextureRect.new()
	thumb.texture = ItemCatalog.get_icon(item_id)
	thumb.custom_minimum_size = Vector2(70, 70)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_frame.add_child(thumb)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 4)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(info)

	var name_lbl := Label.new()
	name_lbl.text = "%s (x%d)" % [item.display_name if item else item_id, qty]
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 19)
	name_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	if fb:
		name_lbl.add_theme_font_override("font", fb)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_lbl)

	var unit_lbl := Label.new()
	unit_lbl.text = "Satuan: +%s" % SabronisUITheme.format_rub(unit_sell)
	unit_lbl.add_theme_font_size_override("font_size", 16)
	unit_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
	unit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(unit_lbl)

	var tot_lbl := Label.new()
	tot_lbl.text = "Total Stack: +%s" % SabronisUITheme.format_rub(unit_sell * qty)
	tot_lbl.add_theme_font_size_override("font_size", 15)
	tot_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	tot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(tot_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.mouse_filter = Control.MOUSE_FILTER_PASS
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	var btn1 := Button.new()
	btn1.text = "JUAL x1 (+%s)" % SabronisUITheme.format_rub(unit_sell)
	btn1.custom_minimum_size = Vector2(150, 54)
	btn1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn1.mouse_filter = Control.MOUSE_FILTER_PASS
	SabronisUITheme.style_button(btn1)
	btn1.add_theme_font_size_override("font_size", 16)
	if fb:
		btn1.add_theme_font_override("font", fb)
	if not uid.is_empty():
		btn1.pressed.connect(_on_sell_uid_pressed.bind(uid, 1))
	else:
		btn1.pressed.connect(_on_sell_pressed.bind(legacy_idx, 1))
	btn_row.add_child(btn1)

	if qty > 1:
		var btn_all := Button.new()
		btn_all.custom_minimum_size = Vector2(166, 54)
		btn_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_all.mouse_filter = Control.MOUSE_FILTER_PASS
		SabronisUITheme.make_cta_button(btn_all, "SEMUA +%s" % SabronisUITheme.format_rub(unit_sell * qty))
		btn_all.add_theme_font_size_override("font_size", 16)
		if fb:
			btn_all.add_theme_font_override("font", fb)
		if not uid.is_empty():
			btn_all.pressed.connect(_on_sell_uid_pressed.bind(uid, qty))
		else:
			btn_all.pressed.connect(_on_sell_pressed.bind(legacy_idx, qty))
		btn_row.add_child(btn_all)

	return card


func _build_contracts_list() -> void:
	if not _sell_list_vbox:
		return
	var fb := SabronisUITheme.font_bold()
	for c in DataManager.get_all_contracts():
		if not (c is Dictionary):
			continue
		var cid: String = str(c.get("id", ""))
		var title: String = str(c.get("title", cid))
		var desc: String = str(c.get("description", ""))
		var reward_rub: int = int(c.get("reward_currency", 0))
		var reward_item_id: String = str(c.get("reward_item_id", ""))
		var reward_item_qty: int = maxi(1, int(c.get("reward_item_qty", 1)))
		var repeatable: bool = bool(c.get("is_repeatable", false))
		var prog: Dictionary = GameState.get_contract_progress(cid) if GameState else {}
		var status: String = str(prog.get("status", "NOT_STARTED"))
		var cur: int = int(prog.get("current", 0))
		var req: int = int(prog.get("required", 1))
		var unlocked: bool = bool(prog.get("unlocked", true))
		var min_rep: int = int(prog.get("min_reputation", 0))
		var ready_claim: bool = bool(prog.get("ready_to_claim", false))

		var accent_col: Color = SabronisUITheme.COL_SAFE if ready_claim else (SabronisUITheme.COL_ACCENT if status == "IN_PROGRESS" else SabronisUITheme.COL_SLOT_BORDER)
		var row := _make_row_panel(accent_col, 128)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 16)
		hbox.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(hbox)

		var stripe := ColorRect.new()
		stripe.custom_minimum_size = Vector2(4, 96)
		stripe.color = accent_col
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(stripe)

		var icon_frame := PanelContainer.new()
		icon_frame.custom_minimum_size = Vector2(64, 64)
		icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_frame.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, accent_col, 2, 1, 8, 8))
		icon_frame.add_child(SabronisUITheme.make_icon_rect("ic_contract", Vector2(48, 48), SabronisUITheme.COL_SAFE if ready_claim else SabronisUITheme.COL_ACCENT))
		hbox.add_child(icon_frame)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.add_theme_constant_override("separation", 6)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rep_tag: String = " [REPEAT]" if repeatable else ""
		var t_lbl := Label.new()
		t_lbl.text = "%s%s  (%d/%d)" % [title, rep_tag, cur, req]
		t_lbl.add_theme_font_size_override("font_size", 20)
		t_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE if ready_claim else SabronisUITheme.COL_TEXT)
		if fb:
			t_lbl.add_theme_font_override("font", fb)
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(t_lbl)

		var d_lbl := Label.new()
		d_lbl.text = desc
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override("font_size", 16)
		d_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(d_lbl)

		var rew_lbl := Label.new()
		var rew_item_txt: String = ""
		if not reward_item_id.is_empty():
			var rew_item: ItemData = ItemCatalog.get_item(reward_item_id) if ItemCatalog else null
			var rname: String = rew_item.display_name if rew_item else reward_item_id
			rew_item_txt = "   •   %dx %s [MERAH]" % [reward_item_qty, rname]
		rew_lbl.text = "HADIAH: +%s%s" % [SabronisUITheme.format_rub(reward_rub), rew_item_txt]
		rew_lbl.add_theme_font_size_override("font_size", 16)
		rew_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
		if fb:
			rew_lbl.add_theme_font_override("font", fb)
		rew_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(rew_lbl)
		hbox.add_child(info)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(196, 58)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.add_theme_font_size_override("font_size", 16)
		if fb:
			btn.add_theme_font_override("font", fb)
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		if not unlocked:
			SabronisUITheme.style_button(btn)
			btn.text = "TERKUNCI (Rep %d)" % min_rep
			btn.icon = SabronisUITheme.icon("ic_lock")
			btn.expand_icon = true
			btn.disabled = true
		elif ready_claim:
			SabronisUITheme.make_cta_button(btn, "KLAIM HADIAH")
			btn.pressed.connect(_on_claim_contract.bind(cid))
		elif status == "IN_PROGRESS":
			SabronisUITheme.style_button(btn)
			btn.text = "AKTIF (%d/%d)" % [cur, req]
			btn.disabled = true
		elif status == "COMPLETED":
			if repeatable:
				SabronisUITheme.make_cta_button(btn, "AMBIL LAGI")
				btn.pressed.connect(_on_accept_contract.bind(cid))
			else:
				SabronisUITheme.style_button(btn)
				btn.text = "SELESAI"
				btn.disabled = true
		else:
			SabronisUITheme.make_cta_button(btn, "TERIMA KONTRAK")
			btn.pressed.connect(_on_accept_contract.bind(cid))

		hbox.add_child(btn)
		_sell_list_vbox.add_child(row)

	var bottom_spacer := Control.new()
	bottom_spacer.custom_minimum_size = Vector2(0, 84)
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sell_list_vbox.add_child(bottom_spacer)


func _make_row_panel(border_col: Color = SabronisUITheme.COL_SLOT_BORDER, min_h: int = 116) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(0, min_h)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	pc.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_CARD, border_col, 2, 1, 16, 14))
	return pc


func _on_sell_uid_pressed(uid: String, qty: int) -> void:
	if GameState and GameState.has_method("sell_item_by_uid"):
		var res: Dictionary = GameState.call("sell_item_by_uid", uid, qty)
		if bool(res.get("ok", false)) and SabronisAudio:
			SabronisAudio.play_sfx("sfx_trader_deal", -1.5, 0.97, 1.03)
		toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
		refresh_ui()


func _on_sell_pressed(slot_idx: int, qty: int) -> void:
	var res: Dictionary = GameState.sell_item_from_stash(slot_idx, qty)
	if bool(res.get("ok", false)) and SabronisAudio:
		SabronisAudio.play_sfx("sfx_trader_deal", -1.5, 0.97, 1.03)
	toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
	refresh_ui()


func _on_accept_contract(cid: String) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -4.0, 0.96, 1.04, 40)
	var res: Dictionary = GameState.accept_contract(cid)
	toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
	refresh_ui()


func _on_claim_contract(cid: String) -> void:
	var res: Dictionary = GameState.claim_contract(cid)
	if bool(res.get("ok", false)) and SabronisAudio:
		SabronisAudio.play_sfx("sfx_trader_deal", -1.5, 0.97, 1.03)
	toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
	refresh_ui()


func _on_claim_scav_kit() -> void:
	var res: Dictionary = GameState.claim_emergency_scav_kit()
	if bool(res.get("ok", false)) and SabronisAudio:
		SabronisAudio.play_sfx("sfx_trader_deal", -1.5, 0.97, 1.03)
	toast_requested.emit(str(res.get("message", "")), bool(res.get("ok", false)))
	refresh_ui()


func _build_repair_list() -> void:
	if not _sell_list_vbox:
		return
	var fb := SabronisUITheme.font_bold()
	var items: Array[Dictionary] = InventoryManager.list_repairable_items() if (InventoryManager and InventoryManager.has_method("list_repairable_items")) else []
	if items.is_empty():
		var empty_card := _make_row_panel(SabronisUITheme.COL_SAFE, 96)
		var empty_lbl := Label.new()
		empty_lbl.text = "Semua armor & helm dalam kondisi prima (100% durability). Tidak ada yang perlu diperbaiki."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 17)
		empty_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_card.add_child(empty_lbl)
		_sell_list_vbox.add_child(empty_card)
		return

	var loc_names := {
		"slot_armor": "TERPASANG • ARMOR",
		"slot_helmet": "TERPASANG • HELM",
		"stash": "STASH",
		"backpack": "RANSEL",
		"rig": "RIG",
		"pocket": "SAKU"
	}

	var rep_grid := GridContainer.new()
	rep_grid.name = "RepairCardGrid"
	rep_grid.columns = 2
	rep_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rep_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	rep_grid.add_theme_constant_override("h_separation", 12)
	rep_grid.add_theme_constant_override("v_separation", 12)
	_sell_list_vbox.add_child(rep_grid)

	for entry in items:
		var iid: String = str(entry.get("item_id", ""))
		var loc: String = str(entry.get("location", ""))
		var uid: String = str(entry.get("uid", ""))
		var cur_d: float = float(entry.get("durability", 0.0))
		var max_d: float = maxf(1.0, float(entry.get("max_durability", 1.0)))
		var next_max_d: float = float(entry.get("next_max_durability", max_d))
		var cost: int = int(entry.get("repair_cost", 0))
		var disp: String = str(entry.get("display_name", iid))
		var can_afford: bool = InventoryManager != null and InventoryManager.money >= cost
		var rarity_col: Color = ItemCatalog.get_rarity_color(iid)
		var ratio: float = clampf(cur_d / max_d, 0.0, 1.0)
		var fill_col: Color = SabronisUITheme.COL_DANGER if (cur_d <= 0.001 or ratio < 0.30) else (SabronisUITheme.COL_WARN if ratio < 0.65 else SabronisUITheme.COL_SAFE)

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(0, 158)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_theme_stylebox_override("panel", SabronisUITheme.make_slot_style(rarity_col, false))
		rep_grid.add_child(card)

		var pad := MarginContainer.new()
		pad.mouse_filter = Control.MOUSE_FILTER_PASS
		pad.add_theme_constant_override("margin_left", 14)
		pad.add_theme_constant_override("margin_top", 12)
		pad.add_theme_constant_override("margin_right", 14)
		pad.add_theme_constant_override("margin_bottom", 12)
		card.add_child(pad)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_PASS
		vb.add_theme_constant_override("separation", 10)
		pad.add_child(vb)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_PASS
		top_row.add_theme_constant_override("separation", 14)
		vb.add_child(top_row)

		var thumb_frame := PanelContainer.new()
		thumb_frame.custom_minimum_size = Vector2(82, 82)
		thumb_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb_frame.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, fill_col, 2, 1, 6, 6))
		top_row.add_child(thumb_frame)

		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(70, 70)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.texture = ItemCatalog.get_icon(iid)
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb_frame.add_child(thumb)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.alignment = BoxContainer.ALIGNMENT_CENTER
		info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_col.add_theme_constant_override("separation", 6)
		top_row.add_child(info_col)

		var nm_lbl := Label.new()
		nm_lbl.text = disp
		nm_lbl.clip_text = true
		nm_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm_lbl.add_theme_font_size_override("font_size", 19)
		nm_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if fb:
			nm_lbl.add_theme_font_override("font", fb)
		info_col.add_child(nm_lbl)

		var loc_lbl := Label.new()
		loc_lbl.text = "[%s]" % str(loc_names.get(loc, loc.to_upper()))
		loc_lbl.add_theme_font_size_override("font_size", 15)
		loc_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT if loc.begins_with("slot_") else SabronisUITheme.COL_MUTED)
		loc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_col.add_child(loc_lbl)

		var dur_bar := ProgressBar.new()
		dur_bar.custom_minimum_size = Vector2(0, 12)
		dur_bar.max_value = max_d
		dur_bar.value = cur_d
		dur_bar.show_percentage = false
		dur_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dur_bar.add_theme_stylebox_override("background", SabronisUITheme.make_hp_bar_frame_style())
		dur_bar.add_theme_stylebox_override("fill", SabronisUITheme.make_panel(fill_col, Color.TRANSPARENT, 0, 0))
		info_col.add_child(dur_bar)

		var bot_row := HBoxContainer.new()
		bot_row.mouse_filter = Control.MOUSE_FILTER_PASS
		bot_row.add_theme_constant_override("separation", 10)
		vb.add_child(bot_row)

		var meta_lbl := Label.new()
		meta_lbl.text = "%d/%d → %d/%d" % [
			int(round(cur_d)), int(round(max_d)),
			int(round(next_max_d)), int(round(next_max_d))
		]
		meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		meta_lbl.add_theme_font_size_override("font_size", 16)
		meta_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bot_row.add_child(meta_lbl)

		var btn_rep := Button.new()
		SabronisUITheme.make_cta_button(btn_rep, "REPAIR %s" % SabronisUITheme.format_rub(cost))
		btn_rep.custom_minimum_size = Vector2(174, 54)
		btn_rep.add_theme_font_size_override("font_size", 16)
		if fb:
			btn_rep.add_theme_font_override("font", fb)
		btn_rep.mouse_filter = Control.MOUSE_FILTER_PASS
		btn_rep.disabled = not can_afford
		btn_rep.pressed.connect(_on_repair_item_pressed.bind(loc, uid))
		bot_row.add_child(btn_rep)

	var rep_spacer := Control.new()
	rep_spacer.custom_minimum_size = Vector2(0, 84)
	rep_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sell_list_vbox.add_child(rep_spacer)


func _on_repair_item_pressed(loc: String, uid: String) -> void:
	if not InventoryManager or not InventoryManager.has_method("repair_item"):
		return
	var res_v: Variant = InventoryManager.call("repair_item", loc, uid)
	var res: Dictionary = res_v as Dictionary if res_v is Dictionary else {}
	var ok: bool = bool(res.get("ok", false))
	var msg: String = str(res.get("message", "Repair gagal."))
	if ok and SabronisAudio:
		SabronisAudio.play_sfx("sfx_trader_deal", -1.5, 0.97, 1.03)
	toast_requested.emit(msg, ok)
	refresh_ui()
