extends Control
class_name SabronisVirtualJoystick

## Multi-touch 360-degree virtual joystick locked to bottom-left corner
## (x <= 0.30 * W, y >= 0.45 * H) with Fixed Anchor (clamp <= 16 px).

signal joystick_updated(vector: Vector2)
signal touch_id_changed(touch_id: int)

@export var max_radius: float = 78.0
@export var deadzone: float = 0.12
@export var max_anchor_shift: float = 16.0

var output_vector: Vector2 = Vector2.ZERO
var _touch_index: int = -1
var _origin: Vector2 = Vector2.ZERO
var _current: Vector2 = Vector2.ZERO
var _is_active: bool = false
var input_enabled: bool = true
var custom_layout_active: bool = false
var custom_scale: float = 1.0
var _base_max_radius: float = 78.0


func _ready() -> void:
	# MOUSE_FILTER_IGNORE prevents GUI touch capture lag; zone & drag are handled directly in _input()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_base_max_radius = max_radius


func apply_custom_layout(active: bool, scale_val: float = 1.0) -> void:
	custom_layout_active = active
	custom_scale = clampf(scale_val, 0.65, 1.65)
	max_radius = _base_max_radius * custom_scale
	queue_redraw()


func get_touch_index() -> int:
	return _touch_index


func reset_touch() -> void:
	_reset_joystick()


func _get_fixed_anchor() -> Vector2:
	if custom_layout_active:
		return size * 0.5
	return Vector2(
		clampf(size.x * 0.36, max_radius + 22.0, maxf(max_radius + 22.0, size.x - max_radius - 16.0)),
		clampf(size.y - max_radius - 30.0, max_radius + 16.0, maxf(max_radius + 16.0, size.y - max_radius - 20.0))
	)


func is_point_in_zone(screen_pos: Vector2) -> bool:
	if custom_layout_active:
		return get_global_rect().has_point(screen_pos)
	var vp_size: Vector2 = get_viewport_rect().size
	return screen_pos.x <= vp_size.x * 0.30 and screen_pos.y >= vp_size.y * 0.45


func _input(event: InputEvent) -> void:
	if not input_enabled or not is_visible_in_tree():
		if _touch_index != -1:
			_reset_joystick()
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled and _touch_index == -1:
			if not is_point_in_zone(touch.position):
				return
			var local_pos: Vector2 = touch.position - global_position
			_touch_index = touch.index
			var anchor: Vector2 = _get_fixed_anchor()
			_origin = anchor + (local_pos - anchor).limit_length(minf(max_anchor_shift, 20.0))
			_current = local_pos
			_is_active = true
			touch_id_changed.emit(_touch_index)
			_update_output()
		elif (not touch.pressed or touch.canceled) and touch.index == _touch_index:
			_reset_joystick()
	elif event is InputEventScreenDrag:
		if _touch_index == -1:
			return
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index and _is_active:
			_current = drag.position - global_position
			_update_output()


func _update_output() -> void:
	var delta: Vector2 = _current - _origin
	var dist: float = delta.length()
	if dist > max_radius:
		delta = delta.normalized() * max_radius
		_current = _origin + delta

	var normalized: Vector2 = delta / max_radius
	if normalized.length() < deadzone:
		output_vector = Vector2.ZERO
	else:
		output_vector = normalized
	joystick_updated.emit(output_vector)
	queue_redraw()


func _reset_joystick() -> void:
	if _touch_index == -1 and not _is_active:
		return
	_touch_index = -1
	_is_active = false
	output_vector = Vector2.ZERO
	touch_id_changed.emit(-1)
	joystick_updated.emit(output_vector)
	queue_redraw()


func _draw() -> void:
	var anchor: Vector2 = _origin if _is_active else _get_fixed_anchor()
	if _is_active:
		var sprinting: bool = (output_vector.y <= -0.92 and absf(output_vector.x) < 0.45)
		var ring_col := Color(0.851, 0.353, 0.169, 0.85) if sprinting else Color(0.165, 0.192, 0.231, 0.72)
		draw_circle(anchor, max_radius, Color(0.071, 0.082, 0.098, 0.42))
		draw_arc(anchor, max_radius, 0.0, TAU, 40, ring_col, 2.0, true)
		draw_circle(anchor, 5.0, Color(0.553, 0.596, 0.647, 0.35))
		draw_circle(_current, 25.0, Color(0.094, 0.110, 0.133, 0.84))
		draw_arc(_current, 25.0, 0.0, TAU, 28, Color(0.910, 0.420, 0.227, 0.96) if sprinting else Color(0.910, 0.925, 0.937, 0.78), 2.0, true)
	else:
		draw_circle(anchor, max_radius * 0.78, Color(0.071, 0.082, 0.098, 0.34))
		draw_arc(anchor, max_radius * 0.78, 0.0, TAU, 36, Color(0.165, 0.192, 0.231, 0.62), 1.6, true)
		draw_circle(anchor, 20.0, Color(0.094, 0.110, 0.133, 0.54))
		draw_arc(anchor, 20.0, 0.0, TAU, 24, Color(0.553, 0.596, 0.647, 0.48), 1.4, true)
