extends Control
class_name SabronisTacticalMapOverlay

## 2D Tactical Map Overlay (420m x 180m) displaying Novigrad terraced zones,
## 26 buildings, 6 POI labels, 13 Safes, 15 Weapon Crates, 3 Extractions,
## and live Player position & heading in sharp Arena Breakout styling.

signal closed

@onready var close_btn: Button = $Panel/Margin/VBox/Header/CloseButton
@onready var coords_label: Label = $Panel/Margin/VBox/Header/CoordsLabel
@onready var map_canvas: Control = $Panel/Margin/VBox/MapFrame/MapCanvas

const MAP_MIN_X := -212.0
const MAP_MAX_X := 212.0
const MAP_MIN_Z := -92.0
const MAP_MAX_Z := 92.0

var _player: PlayerController = null
var _map_data: Dictionary = {}
var _active_extractions: Dictionary = {} # id -> bool
var _last_map_pos: Vector3 = Vector3(1e6, 1e6, 1e6)
var _last_map_yaw: float = -9999.0


func _ready() -> void:
	SabronisUITheme.apply_theme(self)
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.offset_left = 0.0
		panel.offset_top = 0.0
		panel.offset_right = 0.0
		panel.offset_bottom = 0.0
		panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_BG, Color.TRANSPARENT, 0, 0))
	var map_frame := get_node_or_null("Panel/Margin/VBox/MapFrame") as PanelContainer
	if map_frame:
		map_frame.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, 0, 1))
	if close_btn:
		SabronisUITheme.apply_close_icon(close_btn)
		close_btn.pressed.connect(close_overlay)
	if coords_label:
		coords_label.add_theme_font_size_override("font_size", 16)
	if map_canvas:
		map_canvas.draw.connect(_on_canvas_draw)
	_map_data = DataManager.load_novigrad_map() if DataManager else {}
	set_process(false)


func setup(player: PlayerController, active_extractions: Dictionary = {}) -> void:
	_player = player
	_active_extractions = active_extractions


func set_active_extractions(active_extractions: Dictionary) -> void:
	_active_extractions = active_extractions
	if visible and map_canvas:
		map_canvas.queue_redraw()


func open_overlay() -> void:
	if _map_data.is_empty() and DataManager:
		_map_data = DataManager.load_novigrad_map()
	if _player:
		_player.external_ui_open = true
		_player.set_firing(false)
		_player.set_ads(false)
		_player.reset_touch_ids()
	SabronisUITheme.animate_overlay_open(self, 0.18)
	_last_map_pos = Vector3(1e6, 1e6, 1e6)
	set_process(true)
	if map_canvas:
		map_canvas.queue_redraw()


func close_overlay() -> void:
	set_process(false)
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if _player:
		_player.external_ui_open = false
	SabronisUITheme.animate_overlay_close(self, Callable(), 0.14)
	closed.emit()


func _process(_delta: float) -> void:
	if not visible:
		set_process(false)
		return
	if _player:
		var p: Vector3 = _player.global_position
		var yaw: float = _player.camera_pivot.global_rotation.y if _player.camera_pivot else 0.0
		if p.distance_squared_to(_last_map_pos) > 0.04 or absf(yaw - _last_map_yaw) > 0.005:
			_last_map_pos = p
			_last_map_yaw = yaw
			if coords_label:
				coords_label.text = "POS: X %.0fm | Z %.0fm | Elev %.1fm" % [p.x, p.z, p.y]
			if map_canvas:
				map_canvas.queue_redraw()


func _world_to_canvas(wx: float, wz: float, rect_size: Vector2) -> Vector2:
	var pad := 16.0
	var avail := Vector2(maxf(10.0, rect_size.x - pad * 2.0), maxf(10.0, rect_size.y - pad * 2.0))
	var map_w := MAP_MAX_X - MAP_MIN_X
	var map_h := MAP_MAX_Z - MAP_MIN_Z
	var sc := minf(avail.x / map_w, avail.y / map_h)
	var drawn_size := Vector2(map_w * sc, map_h * sc)
	var origin := (rect_size - drawn_size) * 0.5
	var nx := (wx - MAP_MIN_X) / map_w
	var nz := (wz - MAP_MIN_Z) / map_h
	return Vector2(origin.x + nx * drawn_size.x, origin.y + nz * drawn_size.y)


func _world_scale(rect_size: Vector2) -> float:
	var pad := 16.0
	var avail := Vector2(maxf(10.0, rect_size.x - pad * 2.0), maxf(10.0, rect_size.y - pad * 2.0))
	return minf(avail.x / (MAP_MAX_X - MAP_MIN_X), avail.y / (MAP_MAX_Z - MAP_MIN_Z))


func _on_canvas_draw() -> void:
	if _map_data.is_empty():
		return
	var rsize: Vector2 = map_canvas.size
	var sc: float = _world_scale(rsize)

	var perim: Array = _map_data.get("perimeter_polygon", [])
	if perim.size() >= 3:
		var pts := PackedVector2Array()
		for p in perim:
			pts.append(_world_to_canvas(float(p[0]), float(p[1]), rsize))
		map_canvas.draw_colored_polygon(pts, Color(0.12, 0.15, 0.14, 0.94))
		pts.append(pts[0])
		map_canvas.draw_polyline(pts, Color(0.45, 0.52, 0.44, 0.9), 2.0)

	for rd in _map_data.get("roads", []):
		var pos: Array = rd["pos"]
		var pt := _world_to_canvas(float(pos[0]), float(pos[2]), rsize)
		var sz := maxf(2.5, 4.0 * sc)
		map_canvas.draw_rect(Rect2(pt - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(0.28, 0.30, 0.32, 0.85))
	for rl in _map_data.get("rails", []):
		var pos: Array = rl["pos"]
		var pt := _world_to_canvas(float(pos[0]), float(pos[2]), rsize)
		var sz := maxf(2.0, 3.2 * sc)
		map_canvas.draw_rect(Rect2(pt - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(0.42, 0.34, 0.26, 0.85))

	for bp in _map_data.get("building_placements", []):
		var aabb: Array = bp.get("world_aabb", [])
		if aabb.size() == 4:
			var p0 := _world_to_canvas(float(aabb[0]), float(aabb[2]), rsize)
			var p1 := _world_to_canvas(float(aabb[1]), float(aabb[3]), rsize)
			var rect := Rect2(minf(p0.x, p1.x), minf(p0.y, p1.y), maxf(3.0, absf(p1.x - p0.x)), maxf(3.0, absf(p1.y - p0.y)))
			map_canvas.draw_rect(rect, Color(0.32, 0.36, 0.38, 0.95))
			map_canvas.draw_rect(rect, Color(0.62, 0.65, 0.62, 0.8), false, 1.0)

	var markers: Dictionary = _map_data.get("tactical_markers", {})
	for sf in markers.get("safes", []):
		var pt := _world_to_canvas(float(sf["x"]), float(sf["z"]), rsize)
		var d := 4.5
		var diamond := PackedVector2Array([pt + Vector2(0, -d), pt + Vector2(d, 0), pt + Vector2(0, d), pt + Vector2(-d, 0)])
		map_canvas.draw_colored_polygon(diamond, Color(0.95, 0.78, 0.28, 0.95))

	for wc in markers.get("weapon_crates", []):
		var pt := _world_to_canvas(float(wc["x"]), float(wc["z"]), rsize)
		map_canvas.draw_rect(Rect2(pt - Vector2(3.2, 3.2), Vector2(6.4, 6.4)), Color(0.92, 0.46, 0.24, 0.95))

	var font := SabronisUITheme.font_bold()
	for ext in markers.get("extractions", []):
		var eid := str(ext.get("id", ""))
		var is_act: bool = _active_extractions.get(eid, false)
		if not is_act:
			continue
		var pt := _world_to_canvas(float(ext["x"]), float(ext["z"]), rsize)
		var col := SabronisUITheme.COL_SAFE
		var tri := PackedVector2Array([pt + Vector2(0, -8), pt + Vector2(7, 6), pt + Vector2(-7, 6)])
		map_canvas.draw_colored_polygon(tri, col)
		if font:
			map_canvas.draw_string(font, pt + Vector2(-14, 18), "EXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)

	if font:
		for poi in _map_data.get("pois", []):
			var pt := _world_to_canvas(float(poi["x"]), float(poi["z"]), rsize)
			var pname := "%d. %s" % [int(poi["num"]), str(poi["name"]).split("(")[0].strip_edges()]
			map_canvas.draw_string(font, pt + Vector2(-46, -10), pname, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.92, 0.90, 0.76))

	if _player:
		var pp := _player.global_position
		var p_pt := _world_to_canvas(pp.x, pp.z, rsize)
		var fwd := -_player.camera_pivot.global_transform.basis.z if _player.camera_pivot else Vector3.FORWARD
		var dir2 := Vector2(fwd.x, fwd.z)
		if dir2.length() < 0.01:
			dir2 = Vector2(1, 0)
		dir2 = dir2.normalized()
		var perp := Vector2(-dir2.y, dir2.x)
		var arrow := PackedVector2Array([
			p_pt + dir2 * 11.0,
			p_pt - dir2 * 6.0 + perp * 6.0,
			p_pt - dir2 * 3.0,
			p_pt - dir2 * 6.0 - perp * 6.0
		])
		map_canvas.draw_circle(p_pt, 12.0, Color(0.25, 0.78, 1.0, 0.25))
		map_canvas.draw_colored_polygon(arrow, Color(0.32, 0.88, 1.0, 1.0))
