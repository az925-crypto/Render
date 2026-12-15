extends Control
class_name SabronisTetrisGridView

## True 2D Square Tetris Grid Widget (Arena Breakout style).
## Renders crisp 1x1 square grid lines, multi-cell (w x h) item buttons with
## rotated PNG thumbnails (-90 deg), rarity tints/bars, and progressive search masking.

signal item_tapped(grid_name: String, uid: String)
signal empty_cell_tapped(grid_name: String, cx: int, cy: int)
signal item_drag_started(grid_name: String, uid: String, pointer_global_pos: Vector2)
signal item_drag_moved(pointer_global_pos: Vector2)
signal item_drag_ended(pointer_global_pos: Vector2)

@export var grid_name: String = ""
@export var cell_size: float = 68.0
@export var show_value: bool = false

var selected_uid: String = ""
var hidden_uids: Dictionary = {}
var grid_data: Dictionary = {}

var _cols: int = 4
var _rows: int = 4

var _empty_down: bool = false
var _empty_dragged: bool = false
var _empty_idx: int = -1
var _empty_start_pos: Vector2 = Vector2.ZERO
var _empty_local_pos: Vector2 = Vector2.ZERO
var _empty_start_sv: int = 0
var _empty_start_sh: int = 0

var _tile_down: bool = false
var _tile_dragging: bool = false
var _tile_idx: int = -1
var _tile_uid: String = ""
var _tile_start_pos: Vector2 = Vector2.ZERO

var _preview_rect := Rect2i(-1, -1, 0, 0)
var _preview_valid: bool = false


func set_grid_drag_preview(cx: int, cy: int, w: int, h: int, valid: bool) -> void:
	var nr := Rect2i(cx, cy, w, h)
	if _preview_rect == nr and _preview_valid == valid:
		return
	_preview_rect = nr
	_preview_valid = valid
	queue_redraw()


func clear_drag_preview() -> void:
	if _preview_rect.size.x == 0:
		return
	_preview_rect = Rect2i(-1, -1, 0, 0)
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_NONE
	clip_contents = true


func set_selected_uid(uid: String) -> void:
	if selected_uid == uid:
		return
	selected_uid = uid
	_rebuild_items()


func set_grid(data: Dictionary, name_override: String = "", hidden: Dictionary = {}) -> void:
	grid_data = data if data != null else {}
	if not name_override.is_empty():
		grid_name = name_override
	hidden_uids = hidden if hidden != null else {}
	_cols = maxi(1, int(grid_data.get("cols", 4)))
	_rows = maxi(1, int(grid_data.get("rows", 4)))
	custom_minimum_size = Vector2(float(_cols) * cell_size, float(_rows) * cell_size)
	size = custom_minimum_size
	_rebuild_items()
	queue_redraw()


func _rebuild_items() -> void:
	for ch in get_children():
		ch.queue_free()

	if grid_data.is_empty() or not grid_data.has("items"):
		return
	var items_arr = grid_data.get("items", [])
	if not (items_arr is Array):
		return

	var f_reg := SabronisUITheme.font_regular()
	var f_bold := SabronisUITheme.font_bold()

	for entry in items_arr:
		if not (entry is Dictionary):
			continue
		var uid: String = str(entry.get("uid", ""))
		var item_id: String = str(entry.get("item_id", ""))
		if uid.is_empty() or item_id.is_empty():
			continue
		if hidden_uids.has(uid):
			continue

		var cx: int = int(entry.get("x", 0))
		var cy: int = int(entry.get("y", 0))
		var w: int = maxi(1, int(entry.get("w", 1)))
		var h: int = maxi(1, int(entry.get("h", 1)))
		var qty: int = maxi(1, int(entry.get("quantity", 1)))
		var rotated: bool = bool(entry.get("rotated", false))
		var attachments: Dictionary = entry.get("attachments", {}) if entry.get("attachments", {}) is Dictionary else {}

		var px_pos := Vector2(float(cx) * cell_size, float(cy) * cell_size)
		var px_size := Vector2(float(w) * cell_size, float(h) * cell_size)
		var is_sel: bool = (not selected_uid.is_empty() and uid == selected_uid)

		var tile := Panel.new()
		tile.focus_mode = Control.FOCUS_NONE
		tile.clip_contents = true
		tile.position = px_pos
		tile.size = px_size
		tile.mouse_filter = Control.MOUSE_FILTER_PASS

		var rarity_col: Color = ItemCatalog.get_rarity_color(item_id)
		var sb_norm := SabronisUITheme.make_slot_style(rarity_col, is_sel)
		tile.add_theme_stylebox_override("panel", sb_norm)

		# Sharp 2px bottom rarity bar + 2px left accent bar
		var bot_bar := ColorRect.new()
		bot_bar.color = SabronisUITheme.COL_ACCENT if is_sel else rarity_col
		bot_bar.anchor_left = 0.0
		bot_bar.anchor_right = 1.0
		bot_bar.anchor_top = 1.0
		bot_bar.anchor_bottom = 1.0
		bot_bar.offset_left = 1.0
		bot_bar.offset_right = -1.0
		bot_bar.offset_top = -3.0
		bot_bar.offset_bottom = -1.0
		bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(bot_bar)

		var left_bar := ColorRect.new()
		left_bar.color = SabronisUITheme.COL_ACCENT if is_sel else rarity_col
		left_bar.anchor_left = 0.0
		left_bar.anchor_right = 0.0
		left_bar.anchor_top = 0.0
		left_bar.anchor_bottom = 1.0
		left_bar.offset_left = 1.0
		left_bar.offset_right = 3.0
		left_bar.offset_top = 1.0
		left_bar.offset_bottom = -1.0
		left_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(left_bar)

		# PNG Thumbnail (~82% of cell; rotated -90 deg when rotated == true)
		var tex: Texture2D = ItemCatalog.get_icon(item_id)
		if tex:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var pad_x: float = maxf(4.0, px_size.x * 0.09)
			var pad_y: float = maxf(6.0, px_size.y * 0.09)
			if rotated:
				var pre_w: float = maxf(20.0, px_size.y - pad_y * 2.0)
				var pre_h: float = maxf(20.0, px_size.x - pad_x * 2.0)
				tr.size = Vector2(pre_w, pre_h)
				tr.position = px_size * 0.5 - tr.size * 0.5
				tr.pivot_offset = tr.size * 0.5
				tr.rotation_degrees = -90.0
			else:
				tr.position = Vector2(pad_x, pad_y)
				tr.size = Vector2(maxf(20.0, px_size.x - pad_x * 2.0), maxf(20.0, px_size.y - pad_y * 2.0))
			tile.add_child(tr)

		var item: ItemData = ItemCatalog.get_item(item_id)
		var short_name: String = _short_item_name(item, item_id, w)

		# Top-Right condensed label: item name (13-14px, #DCE2E8)
		var name_lbl := Label.new()
		name_lbl.text = short_name
		name_lbl.anchor_left = 0.0
		name_lbl.anchor_right = 1.0
		name_lbl.anchor_top = 0.0
		name_lbl.offset_left = 5.0
		name_lbl.offset_right = -4.0
		name_lbl.offset_top = 2.0
		name_lbl.offset_bottom = 20.0
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override("font_size", 15 if w >= 2 else 14)
		name_lbl.add_theme_color_override("font_color", Color("#DCE2E8"))
		name_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
		name_lbl.add_theme_constant_override("outline_size", 3)
		if f_reg:
			name_lbl.add_theme_font_override("font", f_reg)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(name_lbl)

		# Bottom-Left micro label: caliber (for weapons) or slot weight (12px, #8D98A5)
		var bl_text: String = ""
		if item and item.item_type == "weapon":
			bl_text = item.caliber.replace("mm", "")
		elif item and w >= 2:
			bl_text = "%.1fkg" % (item.weight_kg * float(qty))

		if not bl_text.is_empty():
			var bl_lbl := Label.new()
			bl_lbl.text = bl_text
			bl_lbl.anchor_left = 0.0
			bl_lbl.anchor_right = 0.65
			bl_lbl.anchor_top = 1.0
			bl_lbl.anchor_bottom = 1.0
			bl_lbl.offset_left = 5.0
			bl_lbl.offset_top = -19.0
			bl_lbl.offset_bottom = -3.0
			bl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			bl_lbl.clip_text = true
			bl_lbl.add_theme_font_size_override("font_size", 14)
			bl_lbl.add_theme_color_override("font_color", Color("#8D98A5"))
			bl_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
			bl_lbl.add_theme_constant_override("outline_size", 2)
			if f_reg:
				bl_lbl.add_theme_font_override("font", f_reg)
			bl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(bl_lbl)

		# Bottom-Right label: weapon mag cap, xN qty, or ₽ value (13-14px; #E04F5F if 0)
		var br_text: String = ""
		var br_col: Color = Color("#DCE2E8")
		if item and item.item_type == "weapon":
			var mag_cap: int = _compute_weapon_mag_cap(item_id, attachments)
			var cur_ammo: int = int(entry.get("ammo", mag_cap))
			br_text = "%d/%d" % [cur_ammo, mag_cap]
			br_col = Color("#E04F5F") if cur_ammo <= 0 else Color("#DCE2E8")
		elif qty > 1:
			br_text = "x%d" % qty
			br_col = Color("#DCE2E8")
		elif show_value and item:
			var val: int = (item.sell_price if item.sell_price > 0 else item.base_value) * qty
			br_text = SabronisUITheme.format_rub(val)
			br_col = SabronisUITheme.COL_WARN

		if not br_text.is_empty():
			var br_lbl := Label.new()
			br_lbl.text = br_text
			br_lbl.anchor_left = 0.30
			br_lbl.anchor_right = 1.0
			br_lbl.anchor_top = 1.0
			br_lbl.anchor_bottom = 1.0
			br_lbl.offset_right = -4.0
			br_lbl.offset_top = -20.0
			br_lbl.offset_bottom = -3.0
			br_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			br_lbl.clip_text = true
			br_lbl.add_theme_font_size_override("font_size", 15 if w >= 2 else 14)
			br_lbl.add_theme_color_override("font_color", br_col)
			br_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
			br_lbl.add_theme_constant_override("outline_size", 3)
			if f_bold:
				br_lbl.add_theme_font_override("font", f_bold)
			br_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(br_lbl)

		tile.gui_input.connect(_on_tile_gui_input.bind(tile, uid))
		add_child(tile)


func _short_item_name(item: ItemData, item_id: String, w: int) -> String:
	if not item:
		return item_id
	var dn: String = item.display_name
	if w == 1:
		dn = dn.replace("Magazine", "Mag").replace("Sterile ", "").replace("Tactical ", "Tac ").replace("Combat ", "")
	return dn


func _compute_weapon_mag_cap(weapon_id: String, attachments: Dictionary) -> int:
	if not WeaponCatalog:
		return 30
	var wd: WeaponBaseData = WeaponCatalog.get_weapon(weapon_id)
	var cap: int = wd.base_mag_capacity if wd else 30
	var mag_id: String = str(attachments.get("mag", ""))
	if not mag_id.is_empty():
		var att: WeaponAttachmentData = WeaponCatalog.get_attachment(mag_id)
		if att and att.mag_capacity_override > 0:
			cap = att.mag_capacity_override
	return cap


func _on_item_btn_pressed(uid: String) -> void:
	item_tapped.emit(grid_name, uid)


func _on_tile_gui_input(event: InputEvent, tile: Control, uid: String) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not st.canceled and not _tile_down:
			_tile_down = true
			_tile_dragging = false
			_tile_idx = st.index
			_tile_uid = uid
			_tile_start_pos = tile.get_global_transform_with_canvas() * st.position
			accept_event()
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not _tile_down:
			_tile_down = true
			_tile_dragging = false
			_tile_idx = -2
			_tile_uid = uid
			_tile_start_pos = mb.global_position
			accept_event()


func _find_ancestor_scroll() -> ScrollContainer:
	var cur: Node = get_parent()
	while cur:
		if cur is ScrollContainer:
			return cur as ScrollContainer
		cur = cur.get_parent()
	return null


func _is_point_on_item_tile(local_pos: Vector2) -> bool:
	for ch in get_children():
		if ch is Control:
			var ctrl := ch as Control
			if ctrl.visible and Rect2(ctrl.position, ctrl.size).has_point(local_pos):
				return true
	return false


func _gui_input(event: InputEvent) -> void:
	var sc: ScrollContainer = _find_ancestor_scroll()
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not st.canceled and not _empty_down:
			if _is_point_on_item_tile(st.position):
				return
			_empty_down = true
			_empty_dragged = false
			_empty_idx = st.index
			_empty_local_pos = st.position
			_empty_start_pos = get_global_transform_with_canvas() * st.position
			_empty_start_sv = sc.scroll_vertical if sc else 0
			_empty_start_sh = sc.scroll_horizontal if sc else 0
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not _empty_down:
			if _is_point_on_item_tile(mb.position):
				return
			_empty_down = true
			_empty_dragged = false
			_empty_idx = -2
			_empty_local_pos = mb.position
			_empty_start_pos = mb.global_position
			_empty_start_sv = sc.scroll_vertical if sc else 0
			_empty_start_sh = sc.scroll_horizontal if sc else 0


func _input(event: InputEvent) -> void:
	if _tile_down:
		if not is_visible_in_tree():
			_tile_down = false
			_tile_dragging = false
			_tile_uid = ""
			_tile_idx = -1
			return
		if event is InputEventScreenDrag:
			var sd := event as InputEventScreenDrag
			if sd.index == _tile_idx:
				if not _tile_dragging and (sd.position - _tile_start_pos).length() > 14.0:
					_tile_dragging = true
					item_drag_started.emit(grid_name, _tile_uid, sd.position)
				elif _tile_dragging:
					item_drag_moved.emit(sd.position)
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if (not st.pressed or st.canceled) and st.index == _tile_idx:
				var was_drag: bool = _tile_dragging
				var uid_copy: String = _tile_uid
				_tile_down = false
				_tile_dragging = false
				_tile_uid = ""
				_tile_idx = -1
				if was_drag:
					item_drag_ended.emit(st.position)
				elif not st.canceled:
					item_tapped.emit(grid_name, uid_copy)
		elif event is InputEventMouseMotion:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if _tile_idx == -2:
				var mm := event as InputEventMouseMotion
				if not _tile_dragging and (mm.global_position - _tile_start_pos).length() > 14.0:
					_tile_dragging = true
					item_drag_started.emit(grid_name, _tile_uid, mm.global_position)
				elif _tile_dragging:
					item_drag_moved.emit(mm.global_position)
		elif event is InputEventMouseButton:
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				return
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _tile_idx == -2:
				var was_drag: bool = _tile_dragging
				var uid_copy: String = _tile_uid
				_tile_down = false
				_tile_dragging = false
				_tile_uid = ""
				_tile_idx = -1
				if was_drag:
					item_drag_ended.emit(mb.global_position)
				else:
					item_tapped.emit(grid_name, uid_copy)
		return

	if not _empty_down or not is_visible_in_tree():
		_empty_down = false
		return
	var sc: ScrollContainer = _find_ancestor_scroll()
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _empty_idx and (sd.position - _empty_start_pos).length() > 12.0:
			_empty_dragged = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if (not st.pressed or st.canceled) and st.index == _empty_idx:
			var scroll_moved: bool = sc != null and (absi(sc.scroll_vertical - _empty_start_sv) > 6 or absi(sc.scroll_horizontal - _empty_start_sh) > 6)
			var moved: bool = _empty_dragged or scroll_moved or (st.position - _empty_start_pos).length() > 12.0
			_empty_down = false
			_empty_dragged = false
			_empty_idx = -1
			if not st.canceled and not moved:
				var cx: int = int(floor(_empty_local_pos.x / cell_size))
				var cy: int = int(floor(_empty_local_pos.y / cell_size))
				if cx >= 0 and cx < _cols and cy >= 0 and cy < _rows:
					empty_cell_tapped.emit(grid_name, cx, cy)
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _empty_idx == -2:
			var mm := event as InputEventMouseMotion
			if (mm.global_position - _empty_start_pos).length() > 12.0:
				_empty_dragged = true
	elif event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _empty_idx == -2:
			var scroll_moved: bool = sc != null and (absi(sc.scroll_vertical - _empty_start_sv) > 6 or absi(sc.scroll_horizontal - _empty_start_sh) > 6)
			var moved: bool = _empty_dragged or scroll_moved or (mb.global_position - _empty_start_pos).length() > 12.0
			_empty_down = false
			_empty_dragged = false
			_empty_idx = -1
			if not moved:
				var cx: int = int(floor(_empty_local_pos.x / cell_size))
				var cy: int = int(floor(_empty_local_pos.y / cell_size))
				if cx >= 0 and cx < _cols and cy >= 0 and cy < _rows:
					empty_cell_tapped.emit(grid_name, cx, cy)


func _draw() -> void:
	var total_w: float = float(_cols) * cell_size
	var total_h: float = float(_rows) * cell_size
	draw_rect(Rect2(Vector2.ZERO, Vector2(total_w, total_h)), SabronisUITheme.COL_SLOT, true)
	var cell_skin: Texture2D = SabronisUITheme.skin("slot_empty")
	if cell_skin:
		for cy_i in range(_rows):
			for cx_i in range(_cols):
				var crect := Rect2(Vector2(float(cx_i) * cell_size, float(cy_i) * cell_size), Vector2(cell_size, cell_size))
				draw_texture_rect(cell_skin, crect, false, Color.WHITE)

	# Crisp grid lines (>= 1.5px avoids GLES3 subpixel line dropout)
	for x in range(_cols + 1):
		var px: float = float(x) * cell_size
		draw_line(Vector2(px, 0.0), Vector2(px, total_h), SabronisUITheme.COL_SLOT_BORDER, 1.5)
	for y in range(_rows + 1):
		var py: float = float(y) * cell_size
		draw_line(Vector2(0.0, py), Vector2(total_w, py), SabronisUITheme.COL_SLOT_BORDER, 1.5)

	# Hidden search masks (progressive container search)
	if not hidden_uids.is_empty() and grid_data.has("items"):
		var search_tex: Texture2D = SabronisUITheme.icon("ic_search")
		var items_arr = grid_data.get("items", [])
		if items_arr is Array:
			for entry in items_arr:
				if not (entry is Dictionary):
					continue
				var uid: String = str(entry.get("uid", ""))
				if not hidden_uids.has(uid):
					continue
				var cx: float = float(entry.get("x", 0)) * cell_size
				var cy: float = float(entry.get("y", 0)) * cell_size
				var cw: float = float(maxi(1, int(entry.get("w", 1)))) * cell_size
				var ch: float = float(maxi(1, int(entry.get("h", 1)))) * cell_size
				var r := Rect2(Vector2(cx + 1.0, cy + 1.0), Vector2(cw - 2.0, ch - 2.0))
				draw_rect(r, Color(0.075, 0.09, 0.11, 0.96), true)
				draw_rect(r, SabronisUITheme.COL_SLOT_BORDER, false, 1.0)
				if search_tex:
					var ic_dim: float = minf(28.0, minf(cw, ch) * 0.52)
					var center: Vector2 = r.get_center()
					var ic_rect := Rect2(center - Vector2(ic_dim, ic_dim) * 0.5, Vector2(ic_dim, ic_dim))
					draw_texture_rect(search_tex, ic_rect, false, Color(SabronisUITheme.COL_ACCENT, 0.78))

	# Real-time drag-and-drop cell highlight (GREEN = valid, RED = invalid)
	if _preview_rect.size.x > 0 and _preview_rect.size.y > 0:
		var pr := Rect2(
			Vector2(float(_preview_rect.position.x) * cell_size + 1.5, float(_preview_rect.position.y) * cell_size + 1.5),
			Vector2(float(_preview_rect.size.x) * cell_size - 3.0, float(_preview_rect.size.y) * cell_size - 3.0)
		)
		var fill_col := Color(0.18, 0.88, 0.42, 0.34) if _preview_valid else Color(0.92, 0.24, 0.24, 0.34)
		var border_col := Color(0.28, 0.98, 0.50, 0.96) if _preview_valid else Color(0.98, 0.32, 0.32, 0.96)
		draw_rect(pr, fill_col, true)
		draw_rect(pr, border_col, false, 2.5)
