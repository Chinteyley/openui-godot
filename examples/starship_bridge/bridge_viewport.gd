class_name StarshipViewport
extends Control

var hull: float = 78.0
var shields: float = 82.0
var credits: int = 14200
var sector: String = "Kepler-442"
var alert_mode: bool = false
var warp_active: bool = false
var warp_factor: float = 0.0
var shield_flash: float = 0.0
var repair_flash: float = 0.0
var _time: float = 0.0
var _stars: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 42069
	for i in range(140):
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"z": rng.randf_range(0.25, 1.0),
			"twinkle": rng.randf_range(0.0, TAU),
		})

func _process(delta: float) -> void:
	_time += delta
	var speed := (0.95 + warp_factor * 0.25) if warp_active else 0.035
	for s in _stars:
		s["x"] -= delta * speed * s["z"]
		if s["x"] < 0.0:
			s["x"] += 1.0
	shield_flash = maxf(0.0, shield_flash - delta * 1.4)
	repair_flash = maxf(0.0, repair_flash - delta * 1.1)
	queue_redraw()

func trigger_shield_flare(boost: float) -> void:
	shields = clampf(boost, 0.0, 100.0)
	shield_flash = 1.0

func trigger_repair(amount: float) -> void:
	hull = clampf(hull + amount, 0.0, 100.0)
	repair_flash = 1.0

func trigger_warp(factor: float) -> void:
	warp_active = true
	warp_factor = factor

func stop_warp() -> void:
	warp_active = false
	warp_factor = 0.0

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 10.0 or h <= 10.0:
		return

	# Deep space gradient backdrop
	var top_col := Color(0.11, 0.025, 0.035, 1.0) if alert_mode else Color(0.020, 0.031, 0.059, 1.0)
	var bot_col := Color(0.045, 0.015, 0.025, 1.0) if alert_mode else Color(0.012, 0.018, 0.036, 1.0)
	draw_rect(Rect2(0, 0, w, h), bot_col, true)
	draw_rect(Rect2(0, 0, w, h * 0.55), Color(top_col.r, top_col.g, top_col.b, 0.72), true)

	# Subtle tactical grid
	var grid_col := Color(0.94, 0.27, 0.27, 0.06) if alert_mode else Color(0.22, 0.74, 0.97, 0.055)
	var step := 48.0
	var gx := 0.0
	while gx < w:
		draw_line(Vector2(gx, 0), Vector2(gx, h), grid_col, 1.0)
		gx += step
	var gy := 0.0
	while gy < h:
		draw_line(Vector2(0, gy), Vector2(w, gy), grid_col, 1.0)
		gy += step

	# Parallax stars or hyperspace warp streaks
	for s in _stars:
		var sx: float = s["x"] * w
		var sy: float = s["y"] * h
		var sz: float = s["z"]
		var alpha: float = 0.35 + 0.55 * sz * (0.7 + 0.3 * sin(_time * 2.5 + s["twinkle"]))
		if warp_active:
			var streak := (32.0 + warp_factor * 14.0) * sz
			var col := Color(0.55, 0.88, 1.0, alpha)
			draw_line(Vector2(sx, sy), Vector2(sx + streak, sy), col, 1.2 + sz * 1.4, true)
		else:
			var col := Color(0.85, 0.93, 1.0, alpha)
			draw_circle(Vector2(sx, sy), 0.8 + sz * 1.5, col)

	# Distant ringed exoplanet in upper-left quadrant
	var pcenter := Vector2(w * 0.22, h * 0.26)
	var prad := minf(w, h) * 0.105
	draw_circle(pcenter, prad * 1.32, Color(0.14, 0.45, 0.72, 0.08))
	draw_circle(pcenter, prad, Color(0.08, 0.16, 0.28, 0.95))
	draw_arc(pcenter, prad, -PI * 0.65, PI * 0.35, 36, Color(0.28, 0.78, 0.98, 0.42), 2.5, true)
	# Planet ring ellipse
	var ring_pts := PackedVector2Array()
	for ri in range(49):
		var a := (float(ri) / 48.0) * TAU
		var rx := cos(a) * prad * 1.85
		var ry := sin(a) * prad * 0.36
		var rot := -0.28
		ring_pts.append(pcenter + Vector2(rx * cos(rot) - ry * sin(rot), rx * sin(rot) + ry * cos(rot)))
	draw_polyline(ring_pts, Color(0.45, 0.82, 0.98, 0.32), 1.6, true)

	# Central Starship Hologram & Tactical Radar
	var ship_c := Vector2(w * 0.50, h * 0.53)
	var radar_r := minf(w, h) * 0.28
	var radar_col := Color(0.94, 0.27, 0.27, 0.20) if alert_mode else Color(0.22, 0.74, 0.97, 0.16)
	draw_arc(ship_c, radar_r, 0.0, TAU, 64, radar_col, 1.2, true)
	draw_arc(ship_c, radar_r * 0.66, 0.0, TAU, 48, radar_col, 1.0, true)
	draw_arc(ship_c, radar_r * 0.33, 0.0, TAU, 36, radar_col, 1.0, true)

	# Rotating radar sweep line
	var sweep_a := fmod(_time * (2.6 if alert_mode else 0.85), TAU)
	draw_line(ship_c, ship_c + Vector2(cos(sweep_a), sin(sweep_a)) * radar_r, Color(radar_col.r, radar_col.g, radar_col.b, 0.45), 1.8, true)

	# Starship hull silhouette (gently bobbing)
	var bob := Vector2(0.0, sin(_time * 1.8) * 5.0)
	var sc := ship_c + bob
	var scale_s := minf(w, h) * 0.0022
	var hull_pts := PackedVector2Array([
		sc + Vector2(72, 0) * scale_s,
		sc + Vector2(18, -22) * scale_s,
		sc + Vector2(-46, -48) * scale_s,
		sc + Vector2(-60, -34) * scale_s,
		sc + Vector2(-38, -14) * scale_s,
		sc + Vector2(-56, -8) * scale_s,
		sc + Vector2(-56, 8) * scale_s,
		sc + Vector2(-38, 14) * scale_s,
		sc + Vector2(-60, 34) * scale_s,
		sc + Vector2(-46, 48) * scale_s,
		sc + Vector2(18, 22) * scale_s,
	])
	draw_colored_polygon(hull_pts, Color(0.09, 0.14, 0.22, 0.92))
	var hull_outline := PackedVector2Array(hull_pts)
	hull_outline.append(hull_pts[0])
	var hull_stroke := OpenUITheme.ACCENT_CRIMSON if alert_mode else OpenUITheme.ACCENT_CYAN
	draw_polyline(hull_outline, hull_stroke.lightened(0.25), 2.2, true)
	# Cockpit & spine detail
	draw_line(sc + Vector2(-36, 0) * scale_s, sc + Vector2(54, 0) * scale_s, Color(0.55, 0.88, 1.0, 0.55), 1.5, true)
	draw_circle(sc + Vector2(28, 0) * scale_s, 6.0 * scale_s, OpenUITheme.ACCENT_CYAN)

	# Engine thruster flames
	var flame_len := (48.0 + warp_factor * 8.0 if warp_active else 22.0 + sin(_time * 18.0) * 5.0) * scale_s
	var flame_col := Color(0.35, 0.88, 1.0, 0.85) if warp_active else Color(0.98, 0.62, 0.15, 0.82)
	for ey in [-18.0, 18.0]:
		var ebase := sc + Vector2(-56.0, ey) * scale_s
		draw_colored_polygon(PackedVector2Array([
			ebase + Vector2(0, -5.0 * scale_s),
			ebase + Vector2(-flame_len, 0),
			ebase + Vector2(0, 5.0 * scale_s),
		]), flame_col)

	# Energy Shield Dome (opacity driven by live OpenUI $shieldBoost!)
	var sh_alpha := clampf((shields / 100.0) * 0.45 + shield_flash * 0.48, 0.08, 0.92)
	var sh_col := OpenUITheme.ACCENT_CRIMSON if alert_mode else OpenUITheme.ACCENT_CYAN
	var sh_r := 92.0 * scale_s * (1.0 + shield_flash * 0.08)
	draw_circle(sc, sh_r, Color(sh_col.r, sh_col.g, sh_col.b, sh_alpha * 0.18))
	draw_arc(sc, sh_r, 0.0, TAU, 56, Color(sh_col.r, sh_col.g, sh_col.b, sh_alpha), 2.6 + shield_flash * 2.5, true)

	# Hull repair drone sparkles
	if repair_flash > 0.01:
		for i in range(12):
			var a := float(i) * (TAU / 12.0) + _time * 3.0
			var sp := sc + Vector2(cos(a), sin(a)) * (45.0 * scale_s)
			draw_circle(sp, 3.5 * repair_flash, Color(0.06, 0.88, 0.58, repair_flash))

	# Red Alert corner vignette pulse
	if alert_mode:
		var pulse := 0.10 + 0.08 * sin(_time * 6.0)
		draw_rect(Rect2(0, 0, w, 6.0), Color(0.95, 0.22, 0.22, pulse * 4.0), true)
		draw_rect(Rect2(0, h - 6.0, w, 6.0), Color(0.95, 0.22, 0.22, pulse * 4.0), true)

	# Bottom-left Ship Designation readout
	var font := ThemeDB.fallback_font
	var mode_str := "WARP FACTOR %d" % int(warp_factor) if warp_active else ("RED ALERT" if alert_mode else "SUBLIGHT NOMINAL")
	draw_string(font, Vector2(20, h - 42), "USS OPENUI-01  //  NATIVE GODOT 4 BRIDGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, OpenUITheme.TEXT_PRIMARY)
	draw_string(font, Vector2(20, h - 22), "SECTOR: %s   •   STATE: %s   •   SHIELDS: %d%%   •   HULL: %d%%" % [sector.to_upper(), mode_str, int(shields), int(hull)], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, OpenUITheme.TEXT_MUTED)
