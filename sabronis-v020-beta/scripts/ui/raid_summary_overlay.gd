extends Control
class_name SabronisRaidSummaryOverlay

## Arena Breakout-inspired Post-Raid Summary (#17 & #18):
## Full-screen #16191D dark matte screen, bold condensed status title,
## clean separator rules, prominent #D95A2B Total Nilai Rampasan, and sharp CTA.

@onready var status_label: Label = $Panel/Margin/VBox/StatusLabel
@onready var subtitle_label: Label = $Panel/Margin/VBox/SubtitleLabel
@onready var details_label: Label = $Panel/Margin/VBox/Scroll/DetailsLabel
@onready var btn_return_base: Button = $Panel/Margin/VBox/BtnReturnBase

var _theme_applied: bool = false
var _hero_panel: PanelContainer
var _dur_val_lbl: Label
var _kill_val_lbl: Label
var _loot_val_lbl: Label
var _secured_grid: GridContainer


func _ready() -> void:
	_apply_arena_style()
	if btn_return_base:
		btn_return_base.pressed.connect(_on_return_pressed)


func _apply_arena_style() -> void:
	if _theme_applied:
		return
	_theme_applied = true
	SabronisUITheme.apply_theme(self)

	var dimmer := get_node_or_null("Dimmer") as ColorRect
	if dimmer:
		dimmer.color = Color(0.03, 0.04, 0.05, 0.90)

	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.offset_left = 0.0
		panel.offset_top = 0.0
		panel.offset_right = 0.0
		panel.offset_bottom = 0.0
		panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_BG, Color.TRANSPARENT, 0, 0))

	var fb := SabronisUITheme.font_bold()
	if status_label:
		status_label.add_theme_font_size_override("font_size", 34)
		if fb:
			status_label.add_theme_font_override("font", fb)

	var vbox := get_node_or_null("Panel/Margin/VBox") as VBoxContainer
	if vbox:
		_hero_panel = PanelContainer.new()
		_hero_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_CARD, SabronisUITheme.COL_HEADER_BORDER, 0, 1, 18, 12))
		vbox.add_child(_hero_panel)
		vbox.move_child(_hero_panel, 2)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 16)
		_hero_panel.add_child(hbox)

		var dur_box := VBoxContainer.new()
		dur_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dur_cap := Label.new()
		dur_cap.text = "DURASI RAID"
		dur_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dur_cap.add_theme_font_size_override("font_size", 15)
		dur_cap.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		dur_box.add_child(dur_cap)
		_dur_val_lbl = Label.new()
		_dur_val_lbl.text = "00:00"
		_dur_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_dur_val_lbl.add_theme_font_size_override("font_size", 26)
		_dur_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		if fb:
			_dur_val_lbl.add_theme_font_override("font", fb)
		dur_box.add_child(_dur_val_lbl)
		hbox.add_child(dur_box)

		var kill_box := VBoxContainer.new()
		kill_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var kill_cap := Label.new()
		kill_cap.text = "TOTAL ELIMINASI"
		kill_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kill_cap.add_theme_font_size_override("font_size", 15)
		kill_cap.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		kill_box.add_child(kill_cap)
		_kill_val_lbl = Label.new()
		_kill_val_lbl.text = "0"
		_kill_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_kill_val_lbl.add_theme_font_size_override("font_size", 26)
		_kill_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
		if fb:
			_kill_val_lbl.add_theme_font_override("font", fb)
		kill_box.add_child(_kill_val_lbl)
		hbox.add_child(kill_box)

		var loot_box := VBoxContainer.new()
		loot_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		loot_box.size_flags_stretch_ratio = 1.4
		var loot_cap := Label.new()
		loot_cap.text = "TOTAL NILAI RAMPASAN"
		loot_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		loot_cap.add_theme_font_size_override("font_size", 15)
		loot_cap.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		loot_box.add_child(loot_cap)
		var val_row := HBoxContainer.new()
		val_row.alignment = BoxContainer.ALIGNMENT_CENTER
		val_row.add_theme_constant_override("separation", 6)
		val_row.add_child(SabronisUITheme.make_icon_rect("ic_ruble", Vector2(22, 22), SabronisUITheme.COL_ACCENT))
		_loot_val_lbl = Label.new()
		_loot_val_lbl.text = "₽ 0"
		_loot_val_lbl.add_theme_font_size_override("font_size", 26)
		_loot_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
		if fb:
			_loot_val_lbl.add_theme_font_override("font", fb)
		val_row.add_child(_loot_val_lbl)
		loot_box.add_child(val_row)
		hbox.add_child(loot_box)

		var scroll := get_node_or_null("Panel/Margin/VBox/Scroll") as ScrollContainer
		if scroll:
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			SabronisUITheme.enable_touch_drag_scroll(scroll)
			var svbox := VBoxContainer.new()
			svbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			svbox.mouse_filter = Control.MOUSE_FILTER_PASS
			svbox.add_theme_constant_override("separation", 10)
			scroll.add_child(svbox)

			_secured_grid = GridContainer.new()
			_secured_grid.columns = 5
			_secured_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_secured_grid.mouse_filter = Control.MOUSE_FILTER_PASS
			_secured_grid.add_theme_constant_override("h_separation", 8)
			_secured_grid.add_theme_constant_override("v_separation", 8)
			svbox.add_child(_secured_grid)

			details_label.reparent(svbox)
			details_label.add_theme_font_size_override("font_size", 16)

	if btn_return_base:
		SabronisUITheme.make_cta_button(btn_return_base, "LANJUTKAN KE BASE")
		btn_return_base.custom_minimum_size = Vector2(0, 56)
		btn_return_base.add_theme_font_size_override("font_size", 18)


var _summary_tween: Tween = null


func show_summary(summary: Dictionary) -> void:
	_apply_arena_style()
	visible = true
	if _summary_tween and _summary_tween.is_valid():
		_summary_tween.kill()
	var is_kia: bool = str(summary.get("status", "EXTRACTED")) != "EXTRACTED"
	var fade_dur: float = 0.55 if is_kia else 0.45
	modulate.a = 0.0
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.pivot_offset = panel.size * 0.5
		panel.scale = Vector2(0.96, 0.96)
		panel.offset_top = 24.0
		panel.offset_bottom = 24.0
	_summary_tween = create_tween()
	_summary_tween.set_parallel(true)
	_summary_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_summary_tween.tween_property(self, "modulate:a", 1.0, fade_dur)
	if panel:
		_summary_tween.tween_property(panel, "scale", Vector2.ONE, fade_dur)
		_summary_tween.tween_property(panel, "offset_top", 0.0, fade_dur)
		_summary_tween.tween_property(panel, "offset_bottom", 0.0, fade_dur)

	var st: String = str(summary.get("status", "EXTRACTED"))
	var secs: int = int(summary.get("elapsed_sec", 0))
	var kills: Dictionary = summary.get("kills", {})
	var total_kills: int = 0
	for kv in kills.values():
		total_kills += int(kv)

	if _dur_val_lbl:
		_dur_val_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]
	if _kill_val_lbl:
		_kill_val_lbl.text = str(total_kills)

	if _secured_grid:
		for ch in _secured_grid.get_children():
			ch.queue_free()

	var lines: Array[String] = []
	if st == "EXTRACTED":
		status_label.text = "MUNDUR — EKSTRAKSI BERHASIL"
		status_label.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
		var total_val: int = int(summary.get("total_loot_value", 0))
		var item_cnt: int = int(summary.get("total_items_count", 0))
		var overflow_cnt: int = int(summary.get("stash_overflow_count", 0))
		if overflow_cnt > 0:
			subtitle_label.text = "%d item diamankan (%d tetap di Ransel karena Stash penuh)" % [item_cnt, overflow_cnt]
		else:
			subtitle_label.text = "%d item berhasil diamankan (Stash / Pocket / Rig)" % item_cnt
		if _loot_val_lbl:
			_loot_val_lbl.text = SabronisUITheme.format_num(total_val)
			_loot_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)

		var secured: Array = summary.get("secured_items", [])
		if _secured_grid:
			_secured_grid.visible = not secured.is_empty()
			for it in secured:
				var cell := SabronisUITheme.make_item_cell(str(it.get("item_id", "")), int(it.get("quantity", 1)), false, true, Vector2(118, 98))
				cell.disabled = true
				cell.mouse_filter = Control.MOUSE_FILTER_PASS
				_secured_grid.add_child(cell)

		var w_surv: String = str(summary.get("weapon_survived", ""))
		if not w_surv.is_empty():
			var w: WeaponBaseData = WeaponCatalog.get_weapon(w_surv)
			lines.append("Loadout Selamat: %s" % (w.display_name if w else w_surv))

		var ready_cnt: Array = summary.get("ready_contracts", [])
		if not ready_cnt.is_empty():
			lines.append("\nKONTRAK SIAP DI-KLAIM DI VIKTOR:")
			for title in ready_cnt:
				lines.append("  ★ %s" % str(title))

		lines.append("\n[Auto-Saved ke user://sabronis_save.json]")
	else:
		status_label.text = "GUGUR (KIA)"
		status_label.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER)
		subtitle_label.text = str(summary.get("reason", "Operator Eliminated"))
		if _loot_val_lbl:
			_loot_val_lbl.text = "0"
			_loot_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER)
		if _secured_grid:
			_secured_grid.visible = false

		var lost: Array = summary.get("lost_items", [])
		lines.append("RAID LOADOUT & PERLENGKAPAN HILANG:")
		if lost.is_empty():
			lines.append("  • (Tidak membawa item saat KIA)")
		else:
			for nm in lost:
				lines.append("  ✕ %s" % str(nm))

		var stash_val: int = int(summary.get("stash_safe_value", 0))
		lines.append("\nPenyimpanan Permanen di Base AMAN (%s)." % SabronisUITheme.format_rub(stash_val))
		lines.append("Jika kehabisan senjata & saldo rendah, klaim Emergency Scav Kit gratis di Viktor / Radio Desk.")
		lines.append("\n[Auto-Saved]")

	details_label.text = "\n".join(lines)


func _on_return_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -4.5, 0.96, 1.04, 40)
	visible = false
	if GameState:
		GameState.enter_base_hideout()
