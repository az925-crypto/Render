extends Control
class_name SabronisHudLayoutEditor

## Interactive Drag-and-Resize Custom HUD Layout Editor for Android & Desktop.
## Allows moving and scaling all 12 tactical HUD controls + Joystick and saving normalized positions.

signal editor_saved(layout: Dictionary)
signal editor_cancelled

const MIN_SCALE := 0.65
const MAX_SCALE := 1.65

var _player: PlayerController
var _defaults: Dictionary = {} # key -> {"label": String, "nx": float, "ny": float, "size": Vector2, "icon": String, "is_circle": bool}
var _working: Dictionary = {}  # key -> {"nx": float, "ny": float, "scale": float}
var _handles: Dictionary = {}  # key -> Control
var _selected_key: String = "fire"
var _toolbar_at_bottom: bool = false

var _built: bool = false
var _canvas_bg: Control
var _toolbar: PanelContainer
var _sel_lbl: Label
var _size_slider: HSlider
var _size_val_lbl: Label
var _suppress_slider: bool = false

var _drag_key: String = ""
var _drag_touch_idx: int = -1
var _drag_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	_build_ui()


func setup(player: PlayerController) -> void:
	_player = player


func open_editor(default_specs: Dictionary, current_layout: Dictionary) -> void:
	_defaults = default_specs.duplicate(true)
	_working.clear()
	for k in _defaults.keys():
		var def: Dictionary = _defaults[k] as Dictionary
		var ov: Dictionary = current_layout.get(k, {}) if current_layout.get(k, {}) is Dictionary else {}
		_working[k] = {
			"nx": clampf(float(ov.get("nx", def.get("nx", 0.5))), 0.04, 0.96),
			"ny": clampf(float(ov.get("ny", def.get("ny", 0.5))), 0.06, 0.94),
			"scale": clampf(float(ov.get("scale", 1.0)), MIN_SCALE, MAX_SCALE)
		}
	_selected_key = "fire" if _defaults.has("fire") else (str(_defaults.keys()[0]) if not _defaults.is_empty() else "")
	_drag_key = ""
	_drag_touch_idx = -1

	_build_ui()
	visible = true
	if _player:
		_player.external_ui_open = true
		_player.set_firing(false)
		_player.set_ads(false)
		_player.reset_touch_ids()

	_rebuild_handles()
	_position_toolbar()
	_sync_toolbar_to_selected()


func close_editor() -> void:
	_drag_key = ""
	_drag_touch_idx = -1
	visible = false
	if _player:
		_player.external_ui_open = false


func _build_ui() -> void:
	if _built:
		return
	_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	SabronisUITheme.apply_theme(self)

	_canvas_bg = Control.new()
	_canvas_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_bg.draw.connect(_on_bg_draw)
	add_child(_canvas_bg)

	_toolbar = PanelContainer.new()
	_toolbar.custom_minimum_size = Vector2(760, 62)
	_toolbar.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.063, 0.075, 0.094, 0.94), SabronisUITheme.COL_ACCENT, 0, 1, 12, 8))
	add_child(_toolbar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_toolbar.add_child(hb)

	_sel_lbl = Label.new()
	_sel_lbl.text = "TEMBAK"
	_sel_lbl.custom_minimum_size = Vector2(128, 0)
	_sel_lbl.clip_text = true
	_sel_lbl.add_theme_font_size_override("font_size", 15)
	_sel_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		_sel_lbl.add_theme_font_override("font", fb)
	hb.add_child(_sel_lbl)

	var btn_m := Button.new()
	btn_m.text = "-"
	btn_m.custom_minimum_size = Vector2(40, 42)
	btn_m.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_m)
	btn_m.pressed.connect(func() -> void: _step_selected_scale(-0.05))
	hb.add_child(btn_m)

	_size_slider = HSlider.new()
	_size_slider.custom_minimum_size = Vector2(150, 42)
	_size_slider.min_value = MIN_SCALE
	_size_slider.max_value = MAX_SCALE
	_size_slider.step = 0.05
	_size_slider.value = 1.0
	_size_slider.focus_mode = Control.FOCUS_NONE
	_size_slider.value_changed.connect(_on_size_slider_changed)
	hb.add_child(_size_slider)

	var btn_p := Button.new()
	btn_p.text = "+"
	btn_p.custom_minimum_size = Vector2(40, 42)
	btn_p.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_p)
	btn_p.pressed.connect(func() -> void: _step_selected_scale(0.05))
	hb.add_child(btn_p)

	_size_val_lbl = Label.new()
	_size_val_lbl.text = "100%"
	_size_val_lbl.custom_minimum_size = Vector2(52, 0)
	_size_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_size_val_lbl.add_theme_font_size_override("font_size", 15)
	_size_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	hb.add_child(_size_val_lbl)

	var btn_flip := Button.new()
	btn_flip.text = "POSISI BAR"
	btn_flip.custom_minimum_size = Vector2(96, 42)
	btn_flip.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_flip)
	btn_flip.add_theme_font_size_override("font_size", 15)
	btn_flip.pressed.connect(_on_flip_toolbar)
	hb.add_child(btn_flip)

	var btn_reset_one := Button.new()
	btn_reset_one.text = "RESET ITEM"
	btn_reset_one.custom_minimum_size = Vector2(96, 42)
	btn_reset_one.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_reset_one)
	btn_reset_one.add_theme_font_size_override("font_size", 15)
	btn_reset_one.pressed.connect(_on_reset_one_pressed)
	hb.add_child(btn_reset_one)

	var btn_reset_all := Button.new()
	btn_reset_all.text = "RESET ALL"
	btn_reset_all.custom_minimum_size = Vector2(90, 42)
	btn_reset_all.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_reset_all)
	btn_reset_all.add_theme_font_size_override("font_size", 15)
	btn_reset_all.pressed.connect(_on_reset_all_pressed)
	hb.add_child(btn_reset_all)

	var btn_cancel := Button.new()
	btn_cancel.text = "BATAL"
	btn_cancel.custom_minimum_size = Vector2(78, 42)
	btn_cancel.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_cancel)
	btn_cancel.add_theme_font_size_override("font_size", 16)
	btn_cancel.pressed.connect(_on_cancel_pressed)
	hb.add_child(btn_cancel)

	var btn_save := Button.new()
	btn_save.custom_minimum_size = Vector2(92, 42)
	btn_save.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.make_cta_button(btn_save, "SIMPAN")
	btn_save.custom_minimum_size.y = 42.0
	btn_save.add_theme_font_size_override("font_size", 16)
	btn_save.pressed.connect(_on_save_pressed)
	hb.add_child(btn_save)


func _position_toolbar() -> void:
	if not _toolbar:
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var tw: float = minf(vp.x - 24.0, 960.0)
	_toolbar.size = Vector2(tw, 62.0)
	var x: float = (vp.x - tw) * 0.5
	var y: float = (vp.y - 74.0) if _toolbar_at_bottom else 12.0
	_toolbar.position = Vector2(x, y)


func _on_bg_draw() -> void:
	if not _canvas_bg:
		return
	var r: Vector2 = _canvas_bg.size
	_canvas_bg.draw_rect(Rect2(Vector2.ZERO, r), Color(0.035, 0.045, 0.060, 0.84), true)
	var step: float = 48.0
	var gx: float = step
	while gx < r.x:
		_canvas_bg.draw_line(Vector2(gx, 0.0), Vector2(gx, r.y), Color(1.0, 1.0, 1.0, 0.05), 1.0)
		gx += step
	var gy: float = step
	while gy < r.y:
		_canvas_bg.draw_line(Vector2(0.0, gy), Vector2(r.x, gy), Color(1.0, 1.0, 1.0, 0.05), 1.0)
		gy += step
	var f := SabronisUITheme.font_regular()
	if f:
		var hint: String = "SERET TOMBOL UNTUK PINDAH POSISI  •  ATUR UKURAN DI BAR ATAS  •  TEKAN SIMPAN"
		_canvas_bg.draw_string(f, Vector2(0.0, r.y * 0.5), hint, HORIZONTAL_ALIGNMENT_CENTER, r.x, 15, Color(1.0, 1.0, 1.0, 0.28))


func _rebuild_handles() -> void:
	for h in _handles.values():
		if is_instance_valid(h):
			(h as Node).queue_free()
	_handles.clear()

	for k in _defaults.keys():
		var h := Control.new()
		h.name = "Handle_%s" % k
		h.mouse_filter = Control.MOUSE_FILTER_STOP
		h.focus_mode = Control.FOCUS_NONE
		h.draw.connect(_on_handle_draw.bind(k, h))
		h.gui_input.connect(_on_handle_gui_input.bind(k))
		add_child(h)
		_handles[k] = h
		_apply_handle_rect(k)

	if _toolbar:
		move_child(_toolbar, get_child_count() - 1)


func _apply_handle_rect(k: String) -> void:
	var h := _handles.get(k, null) as Control
	if not h or not _defaults.has(k) or not _working.has(k):
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var def: Dictionary = _defaults[k] as Dictionary
	var wk: Dictionary = _working[k] as Dictionary
	var base_sz: Vector2 = def.get("size", Vector2(74, 74)) as Vector2
	var sc: float = float(wk.get("scale", 1.0))
	var sz: Vector2 = base_sz * sc
	var center := Vector2(float(wk.get("nx", 0.5)) * vp.x, float(wk.get("ny", 0.5)) * vp.y)
	center.x = clampf(center.x, sz.x * 0.5 + 8.0, vp.x - sz.x * 0.5 - 8.0)
	center.y = clampf(center.y, sz.y * 0.5 + 8.0, vp.y - sz.y * 0.5 - 8.0)
	wk["nx"] = center.x / vp.x
	wk["ny"] = center.y / vp.y
	h.position = center - sz * 0.5
	h.size = sz
	h.queue_redraw()


func _on_handle_draw(k: String, h: Control) -> void:
	var def: Dictionary = _defaults.get(k, {}) as Dictionary
	var is_sel: bool = (k == _selected_key)
	var is_circle: bool = bool(def.get("is_circle", true))
	var icon_name: String = str(def.get("icon", ""))
	var lbl: String = str(def.get("label", k.to_upper()))
	var sz: Vector2 = h.size
	var center: Vector2 = sz * 0.5
	var col_border: Color = SabronisUITheme.COL_ACCENT if is_sel else Color(1.0, 1.0, 1.0, 0.45)
	var col_fill: Color = Color(SabronisUITheme.COL_ACCENT, 0.24) if is_sel else Color(0.08, 0.10, 0.13, 0.65)

	if is_circle:
		var rad: float = minf(sz.x, sz.y) * 0.5 - 2.0
		h.draw_circle(center, rad, col_fill)
		h.draw_arc(center, rad, 0.0, TAU, 40, col_border, 2.5 if is_sel else 1.5, true)
	else:
		h.draw_rect(Rect2(Vector2.ZERO, sz), col_fill, true)
		h.draw_rect(Rect2(Vector2.ZERO, sz), col_border, false, 2.5 if is_sel else 1.5)

	if k == "joystick":
		var r_in: float = minf(sz.x, sz.y) * 0.22
		h.draw_circle(center, r_in, Color(1.0, 1.0, 1.0, 0.28))
	elif not icon_name.is_empty():
		var tex: Texture2D = SabronisUITheme.icon(icon_name)
		if tex:
			var dim: float = minf(sz.x, sz.y) * 0.48
			h.draw_texture_rect(tex, Rect2(center - Vector2(dim, dim) * 0.5, Vector2(dim, dim)), false, Color.WHITE)

	var fb := SabronisUITheme.font_bold()
	if fb:
		h.draw_string(fb, Vector2(2.0, sz.y - 6.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, sz.x - 4.0, 11, SabronisUITheme.COL_ACCENT if is_sel else Color.WHITE)


func _select_handle(k: String) -> void:
	var prev: String = _selected_key
	_selected_key = k
	if _handles.has(prev) and is_instance_valid(_handles[prev]):
		(_handles[prev] as Control).queue_redraw()
	if _handles.has(k) and is_instance_valid(_handles[k]):
		var h := _handles[k] as Control
		move_child(h, get_child_count() - 2 if _toolbar else get_child_count() - 1)
		h.queue_redraw()
	_sync_toolbar_to_selected()


func _sync_toolbar_to_selected() -> void:
	if _selected_key.is_empty() or not _defaults.has(_selected_key) or not _working.has(_selected_key):
		return
	var def: Dictionary = _defaults[_selected_key] as Dictionary
	var wk: Dictionary = _working[_selected_key] as Dictionary
	var sc: float = float(wk.get("scale", 1.0))
	if _sel_lbl:
		_sel_lbl.text = str(def.get("label", _selected_key))
	if _size_slider:
		_suppress_slider = true
		_size_slider.value = sc
		_suppress_slider = false
	if _size_val_lbl:
		_size_val_lbl.text = "%d%%" % int(round(sc * 100.0))


func _input(event: InputEvent) -> void:
	if not visible or _drag_key.is_empty():
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _drag_touch_idx:
			_move_handle_to(_drag_key, sd.position + _drag_offset)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if (not st.pressed or st.canceled) and st.index == _drag_touch_idx:
			_drag_key = ""
			_drag_touch_idx = -1
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mm := event as InputEventMouseMotion
		if _drag_touch_idx == -2:
			_move_handle_to(_drag_key, mm.global_position + _drag_offset)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _drag_touch_idx == -2:
			_drag_key = ""
			_drag_touch_idx = -1
			get_viewport().set_input_as_handled()


func _on_handle_gui_input(event: InputEvent, k: String) -> void:
	var h := _handles.get(k, null) as Control
	if not h:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not st.canceled:
			_select_handle(k)
			_drag_key = k
			_drag_touch_idx = st.index
			_drag_offset = (h.position + h.size * 0.5) - (h.global_position + st.position)
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_select_handle(k)
			_drag_key = k
			_drag_touch_idx = -2
			_drag_offset = (h.position + h.size * 0.5) - mb.global_position


func _move_handle_to(k: String, target_center: Vector2) -> void:
	if not _working.has(k):
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var wk: Dictionary = _working[k] as Dictionary
	wk["nx"] = clampf(target_center.x / vp.x, 0.02, 0.98)
	wk["ny"] = clampf(target_center.y / vp.y, 0.04, 0.96)
	_apply_handle_rect(k)


func _on_size_slider_changed(nv: float) -> void:
	if _suppress_slider or _selected_key.is_empty() or not _working.has(_selected_key):
		return
	(_working[_selected_key] as Dictionary)["scale"] = clampf(nv, MIN_SCALE, MAX_SCALE)
	_apply_handle_rect(_selected_key)
	if _size_val_lbl:
		_size_val_lbl.text = "%d%%" % int(round(nv * 100.0))


func _step_selected_scale(delta: float) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -6.0, 0.96, 1.04, 30)
	if _selected_key.is_empty() or not _working.has(_selected_key):
		return
	var wk: Dictionary = _working[_selected_key] as Dictionary
	var nv: float = clampf(float(wk.get("scale", 1.0)) + delta, MIN_SCALE, MAX_SCALE)
	wk["scale"] = nv
	_apply_handle_rect(_selected_key)
	_sync_toolbar_to_selected()


func _on_flip_toolbar() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_toolbar_at_bottom = not _toolbar_at_bottom
	_position_toolbar()


func _on_reset_one_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if _selected_key.is_empty() or not _defaults.has(_selected_key):
		return
	var def: Dictionary = _defaults[_selected_key] as Dictionary
	_working[_selected_key] = {
		"nx": float(def.get("nx", 0.5)),
		"ny": float(def.get("ny", 0.5)),
		"scale": 1.0
	}
	_apply_handle_rect(_selected_key)
	_sync_toolbar_to_selected()


func _on_reset_all_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	for k in _defaults.keys():
		var def: Dictionary = _defaults[k] as Dictionary
		_working[k] = {
			"nx": float(def.get("nx", 0.5)),
			"ny": float(def.get("ny", 0.5)),
			"scale": 1.0
		}
		_apply_handle_rect(k)
	_sync_toolbar_to_selected()


func _on_cancel_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	close_editor()
	editor_cancelled.emit()


func _on_save_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -4.5, 0.96, 1.04, 40)
	var out: Dictionary = _working.duplicate(true)
	close_editor()
	editor_saved.emit(out)
