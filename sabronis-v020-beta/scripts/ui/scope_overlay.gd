extends Control
class_name SabronisScopeOverlay

## Procedural 2D Tactical Scope Reticle & Vignette for magnified optics (>= 2.0x).

var zoom_factor: float = 4.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_scope_active(active: bool, factor: float = 4.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom_factor = factor
	visible = active
	if active:
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible:
		queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 1.0 or h <= 1.0:
		return

	var center := Vector2(w * 0.5, h * 0.5)
	var radius: float = minf(w, h) * 0.43
	var black := Color(0.02, 0.02, 0.025, 0.98)

	# Outer black mask built from ring-to-edge quad strips so aperture stays circular
	var segments: int = 72
	var outer_r: float = maxf(w, h) * 1.2
	for i in range(segments):
		var a0: float = (float(i) / segments) * TAU
		var a1: float = (float(i + 1) / segments) * TAU
		var p0 := center + Vector2(cos(a0), sin(a0)) * radius
		var p1 := center + Vector2(cos(a1), sin(a1)) * radius
		var o1 := center + Vector2(cos(a1), sin(a1)) * outer_r
		var o0 := center + Vector2(cos(a0), sin(a0)) * outer_r
		draw_colored_polygon(PackedVector2Array([p0, p1, o1, o0]), black)

	# Soft inner tube bevel
	draw_arc(center, radius + 3.0, 0.0, TAU, segments, Color(0.03, 0.03, 0.04, 0.95), 8.0)
	draw_arc(center, radius - 2.0, 0.0, TAU, segments, Color(0.05, 0.06, 0.07, 0.65), 4.0)

	var line_col := Color(0.08, 0.09, 0.10, 0.92)
	var illum_col := Color(0.95, 0.24, 0.18, 0.95)

	if zoom_factor <= 4.5:
		# 4x ACOG Chevron + BDC Stadia
		var chev_s: float = 9.0
		draw_line(center + Vector2(-chev_s, chev_s), center, illum_col, 2.5)
		draw_line(center, center + Vector2(chev_s, chev_s), illum_col, 2.5)
		# Heavy outer posts
		draw_line(center + Vector2(-radius, 0), center + Vector2(-36, 0), line_col, 3.0)
		draw_line(center + Vector2(36, 0), center + Vector2(radius, 0), line_col, 3.0)
		draw_line(center + Vector2(0, 14), center + Vector2(0, radius), line_col, 2.5)
		# BDC hash marks
		for k in range(1, 5):
			var y_off: float = 26.0 * k
			var half_w: float = 12.0 - k * 1.5
			draw_line(center + Vector2(-half_w, y_off), center + Vector2(half_w, y_off), line_col, 2.0)
	else:
		# Precision Mil-Dot Sniper Reticle
		draw_line(center + Vector2(-radius, 0), center + Vector2(-10, 0), line_col, 1.8)
		draw_line(center + Vector2(10, 0), center + Vector2(radius, 0), line_col, 1.8)
		draw_line(center + Vector2(0, -radius), center + Vector2(0, -10), line_col, 1.8)
		draw_line(center + Vector2(0, 10), center + Vector2(0, radius), line_col, 1.8)
		# Thick outer bars
		draw_line(center + Vector2(-radius, 0), center + Vector2(-radius * 0.55, 0), line_col, 4.5)
		draw_line(center + Vector2(radius * 0.55, 0), center + Vector2(radius, 0), line_col, 4.5)
		draw_line(center + Vector2(0, radius * 0.55), center + Vector2(0, radius), line_col, 4.5)
		# Mil-dots
		for k in range(1, 5):
			var d: float = 28.0 * k
			draw_circle(center + Vector2(d, 0), 2.3, line_col)
			draw_circle(center + Vector2(-d, 0), 2.3, line_col)
			draw_circle(center + Vector2(0, d), 2.3, line_col)
			draw_circle(center + Vector2(0, -d), 2.3, line_col)
		draw_circle(center, 2.5, illum_col)
