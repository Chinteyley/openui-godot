class_name OpenUICharts
extends RefCounted

const SERIES_PALETTE := [
	Color(0.22, 0.74, 0.97, 1.0),
	Color(0.06, 0.73, 0.51, 1.0),
	Color(0.96, 0.62, 0.04, 1.0),
	Color(0.55, 0.36, 0.96, 1.0),
	Color(0.94, 0.27, 0.27, 1.0),
]

class BarChartControl extends Control:
	var labels: Array = []
	var series: Array = []  # Array of {name: String, data: Array[float]} or Array[float]
	var anim: float = 1.0

	func _ready() -> void:
		custom_minimum_size = Vector2(240, 140)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 10.0 or h <= 10.0:
			return
		var font := ThemeDB.fallback_font
		var pad_l := 36.0
		var pad_r := 12.0
		var pad_t := 22.0
		var pad_b := 28.0
		var plot_w := maxf(10.0, w - pad_l - pad_r)
		var plot_h := maxf(10.0, h - pad_t - pad_b)

		# Normalize series
		var norm_series: Array = []
		if series.size() > 0 and typeof(series[0]) == TYPE_DICTIONARY:
			norm_series = series
		elif series.size() > 0:
			norm_series = [{"name": "Value", "data": series}]
		for i in range(norm_series.size()):
			if typeof(norm_series[i]) != TYPE_DICTIONARY:
				norm_series[i] = {"name": "S%d" % i, "data": []}
			elif typeof(norm_series[i].get("data")) != TYPE_ARRAY:
				norm_series[i] = norm_series[i].duplicate()
				norm_series[i]["data"] = []

		var max_val: float = 1.0
		for s in norm_series:
			for v in s.get("data", []):
				max_val = maxf(max_val, OpenUIBuiltins.to_number(v))
		max_val *= 1.12

		# Gridlines
		for gi in range(5):
			var frac := float(gi) / 4.0
			var gy := pad_t + plot_h * (1.0 - frac)
			draw_line(Vector2(pad_l, gy), Vector2(w - pad_r, gy), Color(0.3, 0.42, 0.58, 0.22), 1.0)
			var val_label := str(int(round(max_val * frac)))
			draw_string(font, Vector2(4.0, gy + 4.0), val_label, HORIZONTAL_ALIGNMENT_LEFT, pad_l - 6.0, 10, OpenUITheme.TEXT_DIM)

		var n_groups: int = maxi(labels.size(), 1)
		for s in norm_series:
			n_groups = maxi(n_groups, s.get("data", []).size())
		var n_series: int = maxi(norm_series.size(), 1)
		var group_w: float = plot_w / float(n_groups)
		var bar_w: float = clampf((group_w * 0.68) / float(n_series), 6.0, 40.0)
		var total_bars_w: float = bar_w * float(n_series) + float(n_series - 1) * 3.0

		for gi in range(n_groups):
			var gx := pad_l + float(gi) * group_w + (group_w - total_bars_w) * 0.5
			for si in range(norm_series.size()):
				var data_arr: Array = norm_series[si].get("data", [])
				var val: float = OpenUIBuiltins.to_number(data_arr[gi]) if gi < data_arr.size() else 0.0
				var bh := clampf((val / max_val) * plot_h * anim, 2.0, plot_h)
				var bx := gx + float(si) * (bar_w + 3.0)
				var by := pad_t + plot_h - bh
				var col: Color = SERIES_PALETTE[si % SERIES_PALETTE.size()]
				# Bar body + top glow cap
				draw_rect(Rect2(bx, by, bar_w, bh), Color(col.r, col.g, col.b, 0.85), true)
				draw_rect(Rect2(bx, by, bar_w, minf(3.0, bh)), col.lightened(0.35), true)
				if n_series == 1:
					draw_string(font, Vector2(bx - 4.0, by - 5.0), OpenUIBuiltins.js_string(round(val)), HORIZONTAL_ALIGNMENT_CENTER, bar_w + 8.0, 10, OpenUITheme.TEXT_PRIMARY)

			if gi < labels.size():
				var lbl := OpenUIBuiltins.js_string(labels[gi])
				draw_string(font, Vector2(pad_l + float(gi) * group_w, h - 8.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, group_w, 11, OpenUITheme.TEXT_MUTED)

		# Legend
		if norm_series.size() > 1:
			var lx := pad_l
			for si in range(norm_series.size()):
				var col: Color = SERIES_PALETTE[si % SERIES_PALETTE.size()]
				draw_rect(Rect2(lx, 4.0, 8.0, 8.0), col, true)
				var sname := str(norm_series[si].get("name", "S%d" % si))
				draw_string(font, Vector2(lx + 12.0, 12.0), sname, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OpenUITheme.TEXT_MUTED)
				lx += 18.0 + float(sname.length()) * 6.5

class LineChartControl extends Control:
	var labels: Array = []
	var series: Array = []
	var anim: float = 1.0

	func _ready() -> void:
		custom_minimum_size = Vector2(240, 165)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 10.0 or h <= 10.0:
			return
		var font := ThemeDB.fallback_font
		var pad_l := 36.0
		var pad_r := 14.0
		var pad_t := 20.0
		var pad_b := 26.0
		var plot_w := maxf(10.0, w - pad_l - pad_r)
		var plot_h := maxf(10.0, h - pad_t - pad_b)

		var norm_series: Array = []
		if series.size() > 0 and typeof(series[0]) == TYPE_DICTIONARY:
			norm_series = series
		elif series.size() > 0:
			norm_series = [{"name": "Series", "data": series}]
		for i in range(norm_series.size()):
			if typeof(norm_series[i]) != TYPE_DICTIONARY:
				norm_series[i] = {"name": "S%d" % i, "data": []}
			elif typeof(norm_series[i].get("data")) != TYPE_ARRAY:
				norm_series[i] = norm_series[i].duplicate()
				norm_series[i]["data"] = []

		var max_val: float = 1.0
		for s in norm_series:
			for v in s.get("data", []):
				max_val = maxf(max_val, OpenUIBuiltins.to_number(v))
		max_val *= 1.12

		for gi in range(5):
			var frac := float(gi) / 4.0
			var gy := pad_t + plot_h * (1.0 - frac)
			draw_line(Vector2(pad_l, gy), Vector2(w - pad_r, gy), Color(0.3, 0.42, 0.58, 0.22), 1.0)
			draw_string(font, Vector2(4.0, gy + 4.0), str(int(round(max_val * frac))), HORIZONTAL_ALIGNMENT_LEFT, pad_l - 6.0, 10, OpenUITheme.TEXT_DIM)

		for si in range(norm_series.size()):
			var data_arr: Array = norm_series[si].get("data", [])
			if data_arr.size() < 2:
				continue
			var col: Color = SERIES_PALETTE[si % SERIES_PALETTE.size()]
			var pts := PackedVector2Array()
			var poly := PackedVector2Array()
			var count := data_arr.size()
			for i in range(count):
				var px := pad_l + (float(i) / float(count - 1)) * plot_w
				var val := OpenUIBuiltins.to_number(data_arr[i]) * anim
				var py := pad_t + plot_h * (1.0 - clampf(val / max_val, 0.0, 1.0))
				pts.append(Vector2(px, py))
				poly.append(Vector2(px, py))
			poly.append(Vector2(pts[pts.size() - 1].x, pad_t + plot_h))
			poly.append(Vector2(pts[0].x, pad_t + plot_h))
			draw_colored_polygon(poly, Color(col.r, col.g, col.b, 0.14))
			draw_polyline(pts, col, 2.2, true)
			for pt in pts:
				draw_circle(pt, 3.8, col.lightened(0.25))
				draw_circle(pt, 2.0, Color(0.05, 0.07, 0.12, 1.0))

		if labels.size() > 1:
			for i in range(labels.size()):
				var px := pad_l + (float(i) / float(labels.size() - 1)) * plot_w
				draw_string(font, Vector2(px - 18.0, h - 8.0), OpenUIBuiltins.js_string(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, 36.0, 10, OpenUITheme.TEXT_MUTED)

class RadialGaugeControl extends Control:
	var label_text: String = ""
	var value: float = 0.0
	var max_value: float = 100.0
	var accent: Color = OpenUITheme.ACCENT_CYAN

	func _ready() -> void:
		custom_minimum_size = Vector2(90, 90)

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.38
		var font := ThemeDB.fallback_font
		var start_a := deg_to_rad(135.0)
		var sweep := deg_to_rad(270.0)
		var pct := clampf(value / maxf(max_value, 0.001), 0.0, 1.0)
		draw_arc(center, radius, start_a, start_a + sweep, 40, Color(0.20, 0.28, 0.40, 0.45), 7.0, true)
		draw_arc(center, radius, start_a, start_a + sweep * pct, 40, accent, 7.0, true)
		var pct_str := "%d%%" % int(round(pct * 100.0))
		draw_string(font, Vector2(0.0, center.y + 4.0), pct_str, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, OpenUITheme.TEXT_PRIMARY)
		if not label_text.is_empty():
			draw_string(font, Vector2(0.0, size.y - 6.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, OpenUITheme.TEXT_MUTED)

class SparklineControl extends Control:
	var values: Array = []
	var accent: Color = OpenUITheme.ACCENT_CYAN

	func _ready() -> void:
		custom_minimum_size = Vector2(120, 32)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		if values.size() < 2:
			return
		var mn: float = OpenUIBuiltins.to_number(values[0])
		var mx: float = mn
		for v in values:
			var n := OpenUIBuiltins.to_number(v)
			mn = minf(mn, n)
			mx = maxf(mx, n)
		var span := maxf(mx - mn, 0.001)
		var pts := PackedVector2Array()
		for i in range(values.size()):
			var x := (float(i) / float(values.size() - 1)) * (size.x - 4.0) + 2.0
			var y := (1.0 - (OpenUIBuiltins.to_number(values[i]) - mn) / span) * (size.y - 8.0) + 4.0
			pts.append(Vector2(x, y))
		draw_polyline(pts, accent, 2.0, true)
		draw_circle(pts[pts.size() - 1], 3.0, accent.lightened(0.3))
