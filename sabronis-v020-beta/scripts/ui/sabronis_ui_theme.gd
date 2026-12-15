extends RefCounted
class_name SabronisUITheme

## Shared Arena Breakout-inspired tactical UI palette, condensed typography
## (with ₽ Ruble fallback), 9-slice StyleBoxTexture skin builders, and item cell helpers.

const COL_BG := Color("#16191D")
const COL_HEADER := Color("#101317")
const COL_HEADER_BORDER := Color("#282E36")
const COL_PANEL := Color(0.0863, 0.0980, 0.1137, 0.94) # #16191D @ 0.94
const COL_PANEL_SOLID := Color("#16191D")
const COL_CARD := Color(0.1098, 0.1255, 0.1451, 0.96) # #1C2025 @ 0.96
const COL_SLOT := Color("#121519")
const COL_SLOT_BORDER := Color("#262C34")
const COL_ACCENT := Color("#D45526")
const COL_ACCENT_HOVER := Color("#E86B3A")
const COL_SAFE := Color("#58C769")
const COL_WARN := Color("#D99B26")
const COL_DANGER := Color("#D9383A")
const COL_TEXT := Color("#DCE2E8")
const COL_MUTED := Color("#8D98A5")

const RARITY_MATTE := {
	"red": {"fill": Color("#3A191B"), "border": Color("#D9383A"), "skin": "slot_rarity_red"},
	"gold": {"fill": Color("#382B16"), "border": Color("#D99B26"), "skin": "slot_rarity_gold"},
	"purple": {"fill": Color("#261D35"), "border": Color("#8C52C7"), "skin": "slot_rarity_purple"},
	"white": {"fill": Color("#181C21"), "border": Color("#4A535E"), "skin": "slot_rarity_white"}
}

const ICON_DIR := "res://assets/ui/icons/"
const SKIN_DIR := "res://assets/ui/skin/"
const FONT_REG_PATH := "res://assets/ui/fonts/TacticalCondensed-Regular.otf"
const FONT_BOLD_PATH := "res://assets/ui/fonts/TacticalCondensed-Bold.otf"
const FONT_FALLBACK_REG_PATH := "res://assets/ui/fonts/TacticalFallback-Regular.ttf"
const FONT_FALLBACK_BOLD_PATH := "res://assets/ui/fonts/TacticalFallback-Bold.ttf"

static var _icon_cache: Dictionary = {}
static var _skin_cache: Dictionary = {}
static var _font_reg_cache: Font = null
static var _font_bold_cache: Font = null
static var _theme_cache: Theme = null


static func font_regular() -> Font:
	if _font_reg_cache:
		return _font_reg_cache
	_font_reg_cache = _load_font_with_fallback(FONT_REG_PATH, FONT_FALLBACK_REG_PATH)
	return _font_reg_cache


static func font_bold() -> Font:
	if _font_bold_cache:
		return _font_bold_cache
	_font_bold_cache = _load_font_with_fallback(FONT_BOLD_PATH, FONT_FALLBACK_BOLD_PATH)
	return _font_bold_cache


static func _load_font_with_fallback(primary_path: String, fallback_path: String) -> Font:
	var primary: FontFile = null
	var fb: FontFile = null
	if ResourceLoader.exists(primary_path):
		var res := load(primary_path)
		if res is FontFile:
			primary = (res as FontFile).duplicate() as FontFile
	if ResourceLoader.exists(fallback_path):
		var fb_res := load(fallback_path)
		if fb_res is FontFile:
			fb = fb_res as FontFile
	if primary:
		if fb:
			primary.fallbacks = [fb]
		return primary
	if fb:
		return fb
	return ThemeDB.fallback_font


static func skin(skin_name: String) -> Texture2D:
	if skin_name.is_empty():
		return null
	var normalized: String = skin_name.trim_suffix(".png")
	if _skin_cache.has(normalized):
		return _skin_cache[normalized] as Texture2D
	var path: String = "%s%s.png" % [SKIN_DIR, normalized]
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path) as Texture2D
		if tex:
			_skin_cache[normalized] = tex
			return tex
	return null


static func make_skin_box(
	skin_name: String,
	m_l: float = 12.0,
	m_t: float = 12.0,
	m_r: float = 12.0,
	m_b: float = 12.0,
	pad_h: float = 0.0,
	pad_v: float = 0.0,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	var tex: Texture2D = skin(skin_name)
	if not tex:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = m_l
	sb.texture_margin_top = m_t
	sb.texture_margin_right = m_r
	sb.texture_margin_bottom = m_b
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.modulate_color = modulate
	if pad_h > 0.0 or pad_v > 0.0:
		sb.content_margin_left = pad_h
		sb.content_margin_right = pad_h
		sb.content_margin_top = pad_v
		sb.content_margin_bottom = pad_v
	return sb


static func build_theme() -> Theme:
	if _theme_cache:
		return _theme_cache
	var t := Theme.new()
	var reg := font_regular()
	var bold := font_bold()
	if reg:
		t.default_font = reg
		t.default_font_size = 16
	if bold:
		t.set_font("font", "Button", bold)
		t.set_font("font", "TabBar", bold)
	t.set_font_size("font_size", "Label", 16)
	t.set_font_size("font_size", "Button", 16)
	t.set_font_size("font_size", "TabBar", 16)
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", COL_MUTED)
	t.set_stylebox("panel", "PanelContainer", make_panel(COL_PANEL, COL_SLOT_BORDER, 0, 1))
	var btn_norm := make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color.WHITE)
	var btn_hov := make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color(1.18, 1.12, 1.08, 1.0))
	var btn_prs := make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color(0.85, 0.85, 0.88, 1.0))
	var btn_dis := make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color(0.65, 0.65, 0.68, 0.55))
	t.set_stylebox("normal", "Button", btn_norm if btn_norm else make_panel(COL_CARD, COL_SLOT_BORDER, 1, 1, 12, 8))
	t.set_stylebox("hover", "Button", btn_hov if btn_hov else make_panel(Color(0.145, 0.173, 0.212, 0.98), COL_ACCENT, 1, 1, 12, 8))
	t.set_stylebox("pressed", "Button", btn_prs if btn_prs else make_panel(Color(0.11, 0.13, 0.16, 0.98), COL_ACCENT_HOVER, 1, 2, 12, 8))
	t.set_stylebox("disabled", "Button", btn_dis if btn_dis else make_panel(Color(COL_SLOT, 0.6), Color(COL_SLOT_BORDER, 0.5), 1, 1, 12, 8))
	t.set_stylebox("background", "ProgressBar", make_hp_bar_frame_style())
	t.set_stylebox("fill", "ProgressBar", _make_flat_box(COL_ACCENT, Color.TRANSPARENT, 0, 0, 0, 0))
	_theme_cache = t
	return t


static func apply_theme(root: Control) -> void:
	if not root:
		return
	root.theme = build_theme()


static func icon(icon_name: String) -> Texture2D:
	if icon_name.is_empty():
		return null
	var normalized: String = icon_name
	if not normalized.begins_with("ic_"):
		normalized = "ic_" + normalized
	if _icon_cache.has(normalized):
		return _icon_cache[normalized] as Texture2D
	var path: String = "%s%s.png" % [ICON_DIR, normalized]
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path) as Texture2D
		if tex:
			_icon_cache[normalized] = tex
			return tex
	return null


static func _make_flat_box(
	bg: Color,
	border: Color,
	radius: int,
	border_w: int,
	pad_h: int,
	pad_v: int
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(mini(2, maxi(0, radius)))
	if pad_h > 0 or pad_v > 0:
		sb.content_margin_left = pad_h
		sb.content_margin_right = pad_h
		sb.content_margin_top = pad_v
		sb.content_margin_bottom = pad_v
	return sb


static func make_panel(
	bg: Color = COL_PANEL,
	border: Color = COL_SLOT_BORDER,
	radius: int = 0,
	border_w: int = 1,
	pad_h: int = 0,
	pad_v: int = 0
) -> StyleBox:
	# Bright or saturated accent fills (e.g. ProgressBar fill, orange badges) stay crisp flat fills
	var max_rgb: float = maxf(bg.r, maxf(bg.g, bg.b))
	var min_rgb: float = minf(bg.r, minf(bg.g, bg.b))
	var is_vivid: bool = (max_rgb - min_rgb) > 0.16 or max_rgb > 0.38
	if not is_vivid and border_w > 0 and bg.a > 0.45:
		var skin_name: String = "slot_empty" if (bg.r < 0.085 and bg.g < 0.095) else "panel_bg_dark"
		var mod := Color(1.0, 1.0, 1.0, clampf(bg.a / 0.94, 0.55, 1.0))
		var tbox := make_skin_box(skin_name, 12, 12, 12, 12, float(pad_h), float(pad_v), mod)
		if tbox:
			return tbox
	return _make_flat_box(bg, border, radius, border_w, pad_h, pad_v)


static func make_header_bar_style() -> StyleBox:
	var tbox := make_skin_box("panel_header_bar", 10, 8, 10, 8, 14, 6, Color.WHITE)
	if tbox:
		return tbox
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_HEADER
	sb.border_color = COL_HEADER_BORDER
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func make_footer_bar_style() -> StyleBox:
	var tbox := make_skin_box("panel_header_bar", 10, 8, 10, 8, 14, 6, Color.WHITE)
	if tbox:
		return tbox
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_HEADER
	sb.border_color = COL_HEADER_BORDER
	sb.border_width_top = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func make_empty_slot_style() -> StyleBox:
	var tbox := make_skin_box("slot_empty", 10, 10, 10, 10, 0, 0, Color.WHITE)
	if tbox:
		return tbox
	return _make_flat_box(COL_SLOT, COL_SLOT_BORDER, 0, 1, 0, 0)


static func make_gear_frame_style(selected: bool = false) -> StyleBox:
	var mod := Color(1.22, 1.12, 1.05, 1.0) if selected else Color.WHITE
	var tbox := make_skin_box("slot_gear_frame", 14, 14, 14, 14, 0, 0, mod)
	if tbox:
		return tbox
	return _make_flat_box(COL_SLOT, COL_ACCENT if selected else COL_SLOT_BORDER, 1, 2 if selected else 1, 0, 0)


static func make_hp_bar_frame_style() -> StyleBox:
	var tbox := make_skin_box("hp_bar_frame", 8, 6, 8, 6, 0, 0, Color.WHITE)
	if tbox:
		return tbox
	return _make_flat_box(Color(0.05, 0.06, 0.08, 0.85), Color(1, 1, 1, 0.18), 0, 1, 0, 0)


static func get_rarity_matte_pair(rarity_color: Color) -> Dictionary:
	# Map rarity color to exact matte AB fill + border + 9-slice skin pair
	if rarity_color.r > 0.72 and rarity_color.g < 0.35 and rarity_color.b < 0.35:
		return RARITY_MATTE["red"]
	if rarity_color.r > 0.70 and rarity_color.g > 0.45 and rarity_color.b < 0.38:
		return RARITY_MATTE["gold"]
	if rarity_color.b > 0.55 and rarity_color.r > 0.40:
		return RARITY_MATTE["purple"]
	return RARITY_MATTE["white"]


static func make_slot_style(rarity_color: Color, selected: bool = false) -> StyleBox:
	var pair: Dictionary = get_rarity_matte_pair(rarity_color)
	var skin_name: String = str(pair.get("skin", "slot_rarity_white"))
	var mod := Color(1.26, 1.16, 1.08, 1.0) if selected else Color.WHITE
	var tbox := make_skin_box(skin_name, 12, 12, 12, 12, 0, 0, mod)
	if tbox:
		return tbox
	var fill_col: Color = pair.get("fill", Color("#181C21"))
	var border_col: Color = pair.get("border", Color("#4A535E"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_col.lightened(0.08) if selected else fill_col
	sb.bg_color.a = 0.96
	sb.border_color = COL_ACCENT if selected else border_col
	sb.set_border_width_all(2 if selected else 1)
	sb.set_corner_radius_all(1)
	return sb


static func make_green_highlight_style() -> StyleBox:
	var tbox := make_skin_box("slot_compat_green", 12, 12, 12, 12, 0, 0, Color.WHITE)
	if tbox:
		return tbox
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(COL_SAFE.r, COL_SAFE.g, COL_SAFE.b, 0.16)
	sb.border_color = COL_SAFE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(1)
	return sb


class _TouchTapTracker extends Node:
	var target: Control
	var on_tap: Callable
	var is_down: bool = false
	var dragged: bool = false
	var touch_idx: int = -1
	var start_pos: Vector2 = Vector2.ZERO
	var start_sv: int = 0
	var start_sh: int = 0

	func _find_scroll() -> ScrollContainer:
		if not is_instance_valid(target):
			return null
		var cur: Node = target.get_parent()
		while cur:
			if cur is ScrollContainer:
				return cur as ScrollContainer
			cur = cur.get_parent()
		return null

	func on_target_gui_input(event: InputEvent) -> void:
		if not is_instance_valid(target) or not target.is_visible_in_tree():
			return
		var sc := _find_scroll()
		if event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed and not st.canceled and not is_down:
				is_down = true
				dragged = false
				touch_idx = st.index
				start_pos = target.get_global_transform_with_canvas() * st.position
				start_sv = sc.scroll_vertical if sc else 0
				start_sh = sc.scroll_horizontal if sc else 0
		elif event is InputEventMouseButton:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not is_down:
				is_down = true
				dragged = false
				touch_idx = -2
				start_pos = mb.global_position
				start_sv = sc.scroll_vertical if sc else 0
				start_sh = sc.scroll_horizontal if sc else 0

	func _input(event: InputEvent) -> void:
		if not is_down or not is_instance_valid(target) or not target.is_visible_in_tree():
			is_down = false
			return
		var sc := _find_scroll()
		if event is InputEventScreenDrag:
			var sd := event as InputEventScreenDrag
			if sd.index == touch_idx and (sd.position - start_pos).length() > 12.0:
				dragged = true
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if (not st.pressed or st.canceled) and st.index == touch_idx:
				var scroll_moved: bool = sc != null and (absi(sc.scroll_vertical - start_sv) > 6 or absi(sc.scroll_horizontal - start_sh) > 6)
				var moved: bool = dragged or scroll_moved or (st.position - start_pos).length() > 12.0
				is_down = false
				dragged = false
				touch_idx = -1
				if not st.canceled and not moved and on_tap.is_valid():
					on_tap.call()
		elif event is InputEventMouseMotion:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if touch_idx == -2:
				var mm := event as InputEventMouseMotion
				if (mm.global_position - start_pos).length() > 12.0:
					dragged = true
		elif event is InputEventMouseButton:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and touch_idx == -2:
				var scroll_moved: bool = sc != null and (absi(sc.scroll_vertical - start_sv) > 6 or absi(sc.scroll_horizontal - start_sh) > 6)
				var moved: bool = dragged or scroll_moved or (mb.global_position - start_pos).length() > 12.0
				is_down = false
				dragged = false
				touch_idx = -1
				if not moved and on_tap.is_valid():
					on_tap.call()


class _DragScrollTracker extends Node:
	var scroll: ScrollContainer
	var is_down: bool = false
	var dragging: bool = false
	var start_pos: Vector2 = Vector2.ZERO
	var last_pos: Vector2 = Vector2.ZERO

	func on_scroll_gui_input(event: InputEvent) -> void:
		if not is_instance_valid(scroll) or not scroll.is_visible_in_tree():
			return
		if event is InputEventMouseButton:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				is_down = true
				dragging = false
				start_pos = mb.global_position
				last_pos = mb.global_position

	func _input(event: InputEvent) -> void:
		if not is_down or not is_instance_valid(scroll) or not scroll.is_visible_in_tree():
			is_down = false
			return
		if event is InputEventMouseMotion:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			var mm := event as InputEventMouseMotion
			var delta: Vector2 = mm.global_position - last_pos
			last_pos = mm.global_position
			if (mm.global_position - start_pos).length() > 12.0:
				dragging = true
			if dragging:
				if scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
					scroll.scroll_vertical -= int(round(delta.y))
				if scroll.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
					scroll.scroll_horizontal -= int(round(delta.x))
		elif event is InputEventMouseButton:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				is_down = false
				dragging = false


static func bind_touch_scroll_tap(ctrl: Control, on_tap: Callable) -> void:
	if not ctrl:
		return
	ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
	ctrl.focus_mode = Control.FOCUS_NONE
	var tracker := _TouchTapTracker.new()
	tracker.target = ctrl
	tracker.on_tap = on_tap
	ctrl.add_child(tracker)
	ctrl.gui_input.connect(tracker.on_target_gui_input)


static func enable_touch_drag_scroll(sc: ScrollContainer) -> void:
	if not sc:
		return
	sc.follow_focus = false
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	if sc.has_meta("_sab_drag_scroll"):
		return
	sc.set_meta("_sab_drag_scroll", true)
	var tracker := _DragScrollTracker.new()
	tracker.scroll = sc
	sc.add_child(tracker)
	sc.gui_input.connect(tracker.on_scroll_gui_input)


static func style_button(
	btn: Button,
	bg: Color = COL_CARD,
	border: Color = COL_SLOT_BORDER,
	hover_bg: Color = Color(0.145, 0.173, 0.212, 0.98),
	radius: int = 1
) -> void:
	if not btn:
		return
	var r: int = mini(2, maxi(0, radius))
	btn.focus_mode = Control.FOCUS_NONE
	var normal: StyleBox = make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color.WHITE)
	var hover: StyleBox = make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color(1.22, 1.15, 1.10, 1.0))
	var pressed: StyleBox = make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color(0.84, 0.84, 0.88, 1.0))
	var disabled: StyleBox = make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color(0.65, 0.65, 0.68, 0.55))
	# Respect special red/green tinted secondary buttons (e.g. Drop/Danger buttons)
	if bg.r > bg.b + 0.08:
		normal = make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 12, 8, Color(1.15, 0.80, 0.80, 1.0))
	if not normal:
		normal = _make_flat_box(bg, border, r, 1, 12, 8)
		hover = _make_flat_box(hover_bg, COL_ACCENT, r, 1, 12, 8)
		pressed = _make_flat_box(hover_bg.darkened(0.12), COL_ACCENT_HOVER, r, 2, 12, 8)
		disabled = _make_flat_box(Color(COL_SLOT, 0.6), Color(COL_SLOT_BORDER, 0.5), r, 1, 12, 8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", COL_MUTED)
	var f_b := font_bold()
	if f_b:
		btn.add_theme_font_override("font", f_b)


static func make_cta_button(btn: Button, label_text: String = "") -> void:
	if not btn:
		return
	if not label_text.is_empty():
		btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, 52.0)
	var normal: StyleBox = make_skin_box("btn_primary_orange", 14, 10, 14, 10, 16, 8, Color.WHITE)
	var hover: StyleBox = make_skin_box("btn_primary_orange", 14, 10, 14, 10, 16, 8, Color(1.10, 1.06, 1.03, 1.0))
	var pressed: StyleBox = make_skin_box("btn_primary_orange_pressed", 14, 10, 14, 10, 16, 8, Color.WHITE)
	var disabled: StyleBox = make_skin_box("btn_secondary_dark", 10, 10, 10, 10, 16, 8, Color(0.60, 0.58, 0.58, 0.65))
	if not normal:
		normal = _make_flat_box(COL_ACCENT, COL_ACCENT_HOVER, 1, 1, 16, 8)
		hover = _make_flat_box(COL_ACCENT_HOVER, Color(1.0, 0.65, 0.45), 1, 1, 16, 8)
		pressed = _make_flat_box(COL_ACCENT.darkened(0.15), Color.WHITE, 1, 2, 16, 8)
		disabled = _make_flat_box(Color(0.20, 0.17, 0.16, 0.75), COL_SLOT_BORDER, 1, 1, 16, 8)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", COL_MUTED)
	var f_b := font_bold()
	if f_b:
		btn.add_theme_font_override("font", f_b)
	btn.add_theme_font_size_override("font_size", 17)


static func style_tab_button(btn: Button, active: bool) -> void:
	if not btn:
		return
	btn.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1098, 0.1255, 0.1451, 0.96) if active else COL_HEADER
	sb.border_color = COL_ACCENT if active else COL_HEADER_BORDER
	sb.border_width_left = 0
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 3 if active else 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7

	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(0.14, 0.16, 0.19, 0.98)
	hov.border_color = COL_ACCENT
	hov.border_width_bottom = 3
	hov.set_corner_radius_all(0)
	hov.content_margin_left = 16
	hov.content_margin_right = 16
	hov.content_margin_top = 7
	hov.content_margin_bottom = 7

	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color.WHITE if active else COL_MUTED)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	var f_b := font_bold()
	if f_b:
		btn.add_theme_font_override("font", f_b)
	btn.add_theme_font_size_override("font_size", 16)


static func style_sidebar_button(btn: Button, active: bool) -> void:
	if not btn:
		return
	btn.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_CARD if active else Color(0.0667, 0.0784, 0.0941, 0.95)
	sb.border_color = COL_ACCENT if active else COL_HEADER_BORDER
	sb.border_width_left = 3 if active else 0
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 14
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", _make_flat_box(Color(0.14, 0.16, 0.19, 0.98), COL_ACCENT, 0, 1, 14, 10))
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", COL_ACCENT if active else COL_MUTED)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	var f_b := font_bold()
	if f_b:
		btn.add_theme_font_override("font", f_b)
	btn.add_theme_font_size_override("font_size", 17)


static func format_num(amount: int) -> String:
	var neg: bool = amount < 0
	var s: String = str(absi(amount))
	var out: String = ""
	var count: int = 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "." + out
		out = s[i] + out
		count += 1
	return "%s%s" % ["-" if neg else "", out]


static func format_rub(amount: int) -> String:
	var sym: String = DataManager.currency_symbol if DataManager else "₽"
	return "%s %s" % [sym, format_num(amount)]


static func make_icon_rect(icon_name: String, size_px: Vector2 = Vector2(20, 20), tint: Color = COL_TEXT) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = icon(icon_name)
	tr.custom_minimum_size = size_px
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func apply_close_icon(btn: Button) -> void:
	if not btn:
		return
	style_button(btn, COL_CARD, COL_SLOT_BORDER, Color(0.24, 0.12, 0.14, 0.96), 0)
	var tex: Texture2D = icon("ic_close")
	if tex:
		btn.icon = tex
		btn.expand_icon = true
		btn.add_theme_color_override("icon_normal_color", COL_TEXT)
		btn.add_theme_color_override("icon_hover_color", COL_DANGER)
		btn.text = ""
		btn.custom_minimum_size = Vector2(46, 42)


static func make_item_cell(
	item_id: String,
	qty: int,
	selected: bool = false,
	show_value: bool = false,
	min_size: Vector2 = Vector2(96, 86),
	hidden_search: bool = false
) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = min_size
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.text = ""

	if item_id.is_empty():
		var empty_sb := make_empty_slot_style()
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)
		return btn

	if hidden_search:
		var search_sb := make_empty_slot_style()
		btn.add_theme_stylebox_override("normal", search_sb)
		btn.add_theme_stylebox_override("hover", search_sb)
		btn.add_theme_stylebox_override("pressed", search_sb)
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := make_icon_rect("ic_search", Vector2(28, 28), Color(COL_ACCENT, 0.86))
		center.add_child(ic)
		btn.add_child(center)
		return btn

	var item: ItemData = ItemCatalog.get_item(item_id)
	var rarity_col: Color = ItemCatalog.get_rarity_color(item_id)
	var sb_norm := make_slot_style(rarity_col, selected)
	var sb_hov := make_slot_style(rarity_col, true)
	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hov)
	btn.add_theme_stylebox_override("pressed", sb_hov)

	# Thumbnail PNG
	var tex_rect := TextureRect.new()
	tex_rect.texture = ItemCatalog.get_icon(item_id)
	tex_rect.anchor_left = 0.0
	tex_rect.anchor_top = 0.0
	tex_rect.anchor_right = 1.0
	tex_rect.anchor_bottom = 1.0
	tex_rect.offset_left = 6.0
	tex_rect.offset_top = 6.0
	tex_rect.offset_right = -6.0
	tex_rect.offset_bottom = -22.0
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(tex_rect)

	var f_reg := font_regular()
	var f_bold := font_bold()
	if qty > 1:
		var qty_lbl := Label.new()
		qty_lbl.text = "x%d" % qty
		qty_lbl.anchor_left = 0.45
		qty_lbl.anchor_right = 1.0
		qty_lbl.anchor_top = 0.0
		qty_lbl.offset_top = 3.0
		qty_lbl.offset_right = -5.0
		qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty_lbl.add_theme_font_size_override("font_size", 15)
		qty_lbl.add_theme_color_override("font_color", COL_TEXT)
		qty_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		qty_lbl.add_theme_constant_override("outline_size", 2)
		if f_bold:
			qty_lbl.add_theme_font_override("font", f_bold)
		qty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(qty_lbl)

	var name_lbl := Label.new()
	var disp: String = item.display_name if item else item_id
	if show_value and item:
		var val: int = (item.sell_price if item.sell_price > 0 else item.base_value) * maxi(1, qty)
		name_lbl.text = "%s" % format_rub(val)
		name_lbl.add_theme_color_override("font_color", COL_ACCENT)
	else:
		name_lbl.text = disp
		name_lbl.add_theme_color_override("font_color", COL_TEXT)
	name_lbl.anchor_left = 0.0
	name_lbl.anchor_right = 1.0
	name_lbl.anchor_top = 1.0
	name_lbl.anchor_bottom = 1.0
	name_lbl.offset_left = 4.0
	name_lbl.offset_right = -4.0
	name_lbl.offset_top = -23.0
	name_lbl.offset_bottom = -4.0
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	name_lbl.add_theme_constant_override("outline_size", 2)
	if f_reg:
		name_lbl.add_theme_font_override("font", f_reg)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(name_lbl)

	return btn


# ==============================================================================
# SMOOTH UI TRANSITION HELPERS (Anti-Spam-Tap Safe)
# ==============================================================================

static func animate_overlay_open(overlay: Control, duration: float = 0.18) -> void:
	if not overlay:
		return
	if overlay.has_meta("_sabronis_ui_tween"):
		var prev_tw = overlay.get_meta("_sabronis_ui_tween")
		if prev_tw is Tween and prev_tw.is_valid():
			prev_tw.kill()
	overlay.visible = true
	if overlay.size.length_squared() > 1.0:
		overlay.pivot_offset = overlay.size * 0.5
	if not overlay.is_inside_tree():
		overlay.modulate.a = 1.0
		overlay.scale = Vector2.ONE
		return
	overlay.modulate.a = 0.0
	overlay.scale = Vector2(0.96, 0.96)
	var tw := overlay.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(overlay, "modulate:a", 1.0, duration)
	tw.tween_property(overlay, "scale", Vector2.ONE, duration)
	overlay.set_meta("_sabronis_ui_tween", tw)


static func animate_overlay_close(overlay: Control, on_hidden: Callable = Callable(), duration: float = 0.14) -> void:
	if not overlay:
		if on_hidden.is_valid():
			on_hidden.call()
		return
	if overlay.has_meta("_sabronis_ui_tween"):
		var prev_tw = overlay.get_meta("_sabronis_ui_tween")
		if prev_tw is Tween and prev_tw.is_valid():
			prev_tw.kill()
	if not overlay.is_inside_tree() or not overlay.visible:
		overlay.visible = false
		overlay.modulate.a = 1.0
		overlay.scale = Vector2.ONE
		if on_hidden.is_valid():
			on_hidden.call()
		return
	if overlay.size.length_squared() > 1.0:
		overlay.pivot_offset = overlay.size * 0.5
	var tw := overlay.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(overlay, "modulate:a", 0.0, duration)
	tw.tween_property(overlay, "scale", Vector2(0.96, 0.96), duration)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(overlay):
			overlay.visible = false
			overlay.modulate.a = 1.0
			overlay.scale = Vector2.ONE
		if on_hidden.is_valid():
			on_hidden.call()
	)
	overlay.set_meta("_sabronis_ui_tween", tw)


static func animate_tab_content(content: Control, slide_px: float = 18.0, duration: float = 0.18) -> void:
	if not content:
		return
	var had_active_tween := false
	if content.has_meta("_sabronis_tab_tween"):
		var prev_tw = content.get_meta("_sabronis_tab_tween")
		if prev_tw is Tween and prev_tw.is_valid():
			prev_tw.kill()
			had_active_tween = true
	var base_x: float = float(content.get_meta("_sabronis_base_x", content.position.x))
	if not had_active_tween:
		base_x = content.position.x
		content.set_meta("_sabronis_base_x", base_x)
	if not content.is_inside_tree():
		content.modulate.a = 1.0
		content.position.x = base_x
		return
	content.modulate.a = 0.0
	content.position.x = base_x + slide_px
	var tw := content.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(content, "modulate:a", 1.0, duration)
	tw.tween_property(content, "position:x", base_x, duration)
	content.set_meta("_sabronis_tab_tween", tw)
