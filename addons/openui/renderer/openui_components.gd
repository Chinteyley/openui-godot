class_name OpenUIComponents
extends RefCounted

static func create_default_library() -> OpenUILibrary:
	var lib := OpenUILibrary.new("Stack")
	var any_arr := {"type": "array"}

	lib.define_component("Stack", "Flex container laying out children vertically or horizontally.", {
		"children": any_arr,
		"direction": {"type": "string", "enum": ["column", "row"]},
		"gap": {"type": "number"},
	}, ["children"])

	lib.define_component("Card", "Elevated glass container with optional title and children.", {
		"children": any_arr,
		"title": {"type": "string"},
		"variant": {"type": "string"},
	}, ["children"])

	lib.define_component("CardHeader", "Header title and optional subtitle for a card.", {
		"title": {"type": "string"},
		"subtitle": {"type": "string"},
	}, ["title"])

	lib.define_component("Grid", "Multi-column grid container.", {
		"children": any_arr,
		"columns": {"type": "number"},
	}, ["children"])

	lib.define_component("TextContent", "Formatted text block with semantic size.", {
		"text": {"type": "string"},
		"size": {"type": "string"},
	}, ["text"])

	lib.define_component("Text", "A run of text.", {
		"text": {"type": "string"},
		"variant": {"type": "string"},
	}, ["text"])

	lib.define_component("Metric", "KPI metric tile with label, value, and optional delta/color.", {
		"label": {"type": "string"},
		"value": {},
		"delta": {"type": "string"},
		"color": {"type": "string"},
	}, ["label", "value"])

	lib.define_component("Stat", "Compact KPI stat block.", {
		"label": {"type": "string"},
		"value": {},
		"color": {"type": "string"},
	}, ["label", "value"])

	lib.define_component("Tag", "Semantic status pill badge.", {
		"text": {"type": "string"},
		"color": {"type": "string"},
	}, ["text"])

	lib.define_component("Callout", "Highlighted alert or advisory banner.", {
		"title": {"type": "string"},
		"body": {"type": "string"},
		"variant": {"type": "string"},
	}, ["title"])

	lib.define_component("Button", "Clickable action button.", {
		"label": {"type": "string"},
		"action": {"$ref": "#/$defs/ActionExpression"},
		"variant": {"type": "string"},
	}, ["label"])

	lib.define_component("Buttons", "Row or column of buttons.", {
		"buttons": any_arr,
		"direction": {"type": "string"},
	}, ["buttons"])

	lib.define_component("Progress", "Linear progress bar with label.", {
		"label": {"type": "string"},
		"value": {"type": "number"},
		"max": {"type": "number"},
		"color": {"type": "string"},
	}, ["label", "value"])

	lib.define_component("RadialGauge", "Circular telemetry gauge drawn natively.", {
		"label": {"type": "string"},
		"value": {"type": "number"},
		"max": {"type": "number"},
		"color": {"type": "string"},
	}, ["label", "value"])

	lib.define_component("BarChart", "Native anti-aliased bar chart.", {
		"labels": any_arr,
		"series": any_arr,
		"title": {"type": "string"},
	}, ["labels", "series"])

	lib.define_component("LineChart", "Native anti-aliased line/area chart.", {
		"labels": any_arr,
		"series": any_arr,
		"title": {"type": "string"},
	}, ["labels", "series"])

	lib.define_component("Sparkline", "Compact inline sparkline.", {
		"values": any_arr,
		"color": {"type": "string"},
	}, ["values"])

	lib.define_component("Table", "Data table built from Col definitions.", {
		"columns": any_arr,
	}, ["columns"])

	lib.define_component("Col", "One column of a Table.", {
		"label": {"type": "string"},
		"data": any_arr,
	}, ["label"])

	lib.define_component("Tabs", "Native Godot TabContainer.", {
		"items": any_arr,
	}, ["items"])

	lib.define_component("TabItem", "Single tab panel inside Tabs.", {
		"value": {"type": "string"},
		"trigger": {"type": "string"},
		"content": any_arr,
	}, ["value", "trigger", "content"])

	lib.define_component("Form", "Interactive form container.", {
		"name": {"type": "string"},
		"children": any_arr,
	}, ["name", "children"])

	lib.define_component("FormControl", "Labeled form field wrapper.", {
		"label": {"type": "string"},
		"input": {},
		"hint": {"type": "string"},
	}, ["label", "input"])

	lib.define_component("Input", "Reactive text input bound to $state.", {
		"name": {"type": "string"},
		"placeholder": {"type": "string"},
		"value": {"type": "string"},
		"rules": {"type": "object"},
	}, ["name"], ["value"])

	lib.define_component("Select", "Reactive dropdown selector.", {
		"name": {"type": "string"},
		"items": any_arr,
		"value": {"type": "string"},
	}, ["name", "items"], ["value"])

	lib.define_component("SelectItem", "Option entry inside Select.", {
		"value": {"type": "string"},
		"label": {"type": "string"},
	}, ["value", "label"])

	lib.define_component("Slider", "Reactive numeric slider bound to $state.", {
		"name": {"type": "string"},
		"label": {"type": "string"},
		"min": {"type": "number"},
		"max": {"type": "number"},
		"value": {"type": "number"},
	}, ["name", "label", "min", "max"], ["value"])

	lib.define_component("CheckBox", "Reactive boolean toggle.", {
		"name": {"type": "string"},
		"label": {"type": "string"},
		"checked": {"type": "boolean"},
	}, ["name", "label"], ["checked"])

	lib.define_component("Divider", "Horizontal hairline separator.", {}, [])

	lib.define_component("List", "Bullet or key-value list.", {
		"items": any_arr,
	}, ["items"])

	return lib

static func build_control(node: Dictionary, runtime: OpenUIRuntime, form_name = null) -> Control:
	var tname: String = node.get("typeName", "")
	var props: Dictionary = node.get("props", {})

	match tname:
		"Stack":
			var dir: String = str(props.get("direction", "column"))
			var box: BoxContainer = HBoxContainer.new() if dir == "row" else VBoxContainer.new()
			var gap := int(OpenUIBuiltins.to_number(props.get("gap", 10)))
			box.add_theme_constant_override("separation", gap)
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for child in props.get("children", []):
				if OpenUIValidation.is_element_node(child):
					var c := build_control(child, runtime, form_name)
					if dir == "row":
						c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					box.add_child(c)
			return box

		"Grid":
			var grid := GridContainer.new()
			grid.columns = maxi(1, int(OpenUIBuiltins.to_number(props.get("columns", 2))))
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 10)
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for child in props.get("children", []):
				if OpenUIValidation.is_element_node(child):
					var c := build_control(child, runtime, form_name)
					c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					grid.add_child(c)
			return grid

		"Card":
			var panel := PanelContainer.new()
			var variant := str(props.get("variant", "default"))
			var border := OpenUITheme.semantic_color(variant) if variant != "default" else OpenUITheme.BORDER_SUBTLE
			panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(OpenUITheme.BG_PANEL, border, 12, 16, 14, 1))
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 10)
			if props.has("title") and props["title"] != null:
				var tl := Label.new()
				tl.text = OpenUIBuiltins.js_string(props["title"])
				tl.add_theme_font_size_override("font_size", 15)
				tl.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
				vb.add_child(tl)
			for child in props.get("children", []):
				if OpenUIValidation.is_element_node(child):
					vb.add_child(build_control(child, runtime, form_name))
			panel.add_child(vb)
			return panel

		"CardHeader":
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 2)
			var t := Label.new()
			t.text = OpenUIBuiltins.js_string(props.get("title", ""))
			t.add_theme_font_size_override("font_size", 16)
			t.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
			vb.add_child(t)
			if props.has("subtitle") and props["subtitle"] != null:
				var s := Label.new()
				s.text = OpenUIBuiltins.js_string(props["subtitle"])
				s.add_theme_font_size_override("font_size", 12)
				s.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
				s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				vb.add_child(s)
			return vb

		"TextContent", "Text":
			var lbl := Label.new()
			lbl.text = OpenUIBuiltins.js_string(props.get("text", ""))
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var sz_key := str(props.get("size", props.get("variant", "body"))).to_lower()
			var fsize := 13
			var col := OpenUITheme.TEXT_PRIMARY
			if sz_key in ["large-heavy", "heading", "h1", "large"]:
				fsize = 18
			elif sz_key in ["medium-heavy", "h2", "subtitle"]:
				fsize = 15
			elif sz_key in ["small", "caption", "muted"]:
				fsize = 11
				col = OpenUITheme.TEXT_MUTED
			lbl.add_theme_font_size_override("font_size", fsize)
			lbl.add_theme_color_override("font_color", col)
			return lbl

		"Metric", "Stat":
			var panel := PanelContainer.new()
			var accent := OpenUITheme.semantic_color(str(props.get("color", "cyan")))
			panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(OpenUITheme.BG_ELEVATED, Color(accent.r, accent.g, accent.b, 0.35), 10, 12, 10, 1))
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 3)
			var l := Label.new()
			l.text = OpenUIBuiltins.js_string(props.get("label", "")).to_upper()
			l.add_theme_font_size_override("font_size", 10)
			l.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
			vb.add_child(l)
			var v := Label.new()
			v.text = OpenUIBuiltins.js_string(props.get("value", ""))
			v.add_theme_font_size_override("font_size", 20)
			v.add_theme_color_override("font_color", accent.lightened(0.2))
			vb.add_child(v)
			if props.has("delta") and props["delta"] != null:
				var d := Label.new()
				d.text = OpenUIBuiltins.js_string(props["delta"])
				d.add_theme_font_size_override("font_size", 11)
				d.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
				vb.add_child(d)
			panel.add_child(vb)
			return panel

		"Tag":
			var panel := PanelContainer.new()
			var accent := OpenUITheme.semantic_color(str(props.get("color", "cyan")))
			panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(Color(accent.r, accent.g, accent.b, 0.16), Color(accent.r, accent.g, accent.b, 0.55), 99, 10, 3, 1))
			panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			var lbl := Label.new()
			lbl.text = OpenUIBuiltins.js_string(props.get("text", ""))
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.add_theme_color_override("font_color", accent.lightened(0.3))
			panel.add_child(lbl)
			return panel

		"Callout":
			var panel := PanelContainer.new()
			var accent := OpenUITheme.semantic_color(str(props.get("variant", "info")))
			var sb := OpenUITheme.make_box(Color(accent.r, accent.g, accent.b, 0.12), Color(accent.r, accent.g, accent.b, 0.55), 8, 12, 10, 1)
			sb.border_width_left = 4
			panel.add_theme_stylebox_override("panel", sb)
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 3)
			var t := Label.new()
			t.text = OpenUIBuiltins.js_string(props.get("title", ""))
			t.add_theme_font_size_override("font_size", 13)
			t.add_theme_color_override("font_color", accent.lightened(0.35))
			vb.add_child(t)
			if props.has("body") and props["body"] != null:
				var b := Label.new()
				b.text = OpenUIBuiltins.js_string(props["body"])
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.add_theme_font_size_override("font_size", 12)
				b.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
				vb.add_child(b)
			panel.add_child(vb)
			return panel

		"Button":
			var btn := Button.new()
			var lbl := OpenUIBuiltins.js_string(props.get("label", "Action"))
			btn.text = lbl
			OpenUITheme.style_button(btn, str(props.get("variant", "secondary")))
			var action_plan = props.get("action", null)
			btn.pressed.connect(func():
				runtime.trigger_action(lbl, action_plan, form_name)
			)
			return btn

		"Buttons":
			var dir := str(props.get("direction", "row"))
			var box: BoxContainer = HBoxContainer.new() if dir == "row" else VBoxContainer.new()
			box.add_theme_constant_override("separation", 8)
			for b in props.get("buttons", []):
				if OpenUIValidation.is_element_node(b):
					var bc := build_control(b, runtime, form_name)
					if dir == "row":
						bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					box.add_child(bc)
			return box

		"Progress":
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 4)
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var hb := HBoxContainer.new()
			var lbl := Label.new()
			lbl.text = OpenUIBuiltins.js_string(props.get("label", ""))
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(lbl)
			var val := OpenUIBuiltins.to_number(props.get("value", 0))
			var mx := maxf(0.001, OpenUIBuiltins.to_number(props.get("max", 100)))
			var pct_lbl := Label.new()
			pct_lbl.text = "%d%%" % int(round((val / mx) * 100.0))
			pct_lbl.add_theme_font_size_override("font_size", 12)
			pct_lbl.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
			hb.add_child(pct_lbl)
			vb.add_child(hb)
			var bar := ProgressBar.new()
			bar.min_value = 0.0
			bar.max_value = mx
			bar.value = clampf(val, 0.0, mx)
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0, 10)
			var accent := OpenUITheme.semantic_color(str(props.get("color", "cyan")))
			bar.add_theme_stylebox_override("background", OpenUITheme.make_box(Color(0.12, 0.16, 0.24, 0.9), Color(0, 0, 0, 0), 5, 0, 0, 0))
			bar.add_theme_stylebox_override("fill", OpenUITheme.make_box(accent, Color(0, 0, 0, 0), 5, 0, 0, 0))
			vb.add_child(bar)
			return vb

		"RadialGauge":
			var g := OpenUICharts.RadialGaugeControl.new()
			g.label_text = OpenUIBuiltins.js_string(props.get("label", ""))
			g.value = OpenUIBuiltins.to_number(props.get("value", 0))
			g.max_value = OpenUIBuiltins.to_number(props.get("max", 100))
			g.accent = OpenUITheme.semantic_color(str(props.get("color", "cyan")))
			return g

		"BarChart":
			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if props.has("title") and props["title"] != null:
				var tl := Label.new()
				tl.text = OpenUIBuiltins.js_string(props["title"])
				tl.add_theme_font_size_override("font_size", 12)
				tl.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
				vb.add_child(tl)
			var chart := OpenUICharts.BarChartControl.new()
			chart.labels = props.get("labels", []) if typeof(props.get("labels")) == TYPE_ARRAY else []
			chart.series = props.get("series", []) if typeof(props.get("series")) == TYPE_ARRAY else []
			vb.add_child(chart)
			return vb

		"LineChart":
			var vb := VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if props.has("title") and props["title"] != null:
				var tl := Label.new()
				tl.text = OpenUIBuiltins.js_string(props["title"])
				tl.add_theme_font_size_override("font_size", 12)
				tl.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
				vb.add_child(tl)
			var chart := OpenUICharts.LineChartControl.new()
			chart.labels = props.get("labels", []) if typeof(props.get("labels")) == TYPE_ARRAY else []
			chart.series = props.get("series", []) if typeof(props.get("series")) == TYPE_ARRAY else []
			vb.add_child(chart)
			return vb

		"Sparkline":
			var sp := OpenUICharts.SparklineControl.new()
			sp.values = props.get("values", []) if typeof(props.get("values")) == TYPE_ARRAY else []
			sp.accent = OpenUITheme.semantic_color(str(props.get("color", "cyan")))
			return sp

		"Table":
			var cols: Array = props.get("columns", [])
			var panel := PanelContainer.new()
			panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(OpenUITheme.BG_ELEVATED, OpenUITheme.BORDER_SUBTLE, 8, 10, 8, 1))
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var valid_cols: Array = []
			for c in cols:
				if OpenUIValidation.is_element_node(c) and c["typeName"] == "Col":
					valid_cols.append(c)
			if valid_cols.is_empty():
				return panel
			var grid := GridContainer.new()
			grid.columns = valid_cols.size()
			grid.add_theme_constant_override("h_separation", 12)
			grid.add_theme_constant_override("v_separation", 6)
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var max_rows: int = 0
			for col in valid_cols:
				var hl := Label.new()
				hl.text = OpenUIBuiltins.js_string(col["props"].get("label", "")).to_upper()
				hl.add_theme_font_size_override("font_size", 10)
				hl.add_theme_color_override("font_color", OpenUITheme.ACCENT_CYAN)
				hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.add_child(hl)
				var d = col["props"].get("data", [])
				if typeof(d) == TYPE_ARRAY:
					max_rows = maxi(max_rows, d.size())
			for r in range(max_rows):
				for col in valid_cols:
					var d = col["props"].get("data", [])
					var cell = d[r] if (typeof(d) == TYPE_ARRAY and r < d.size()) else ""
					if OpenUIValidation.is_element_node(cell):
						grid.add_child(build_control(cell, runtime, form_name))
					else:
						var cl := Label.new()
						cl.text = OpenUIBuiltins.js_string(cell)
						cl.add_theme_font_size_override("font_size", 12)
						cl.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
						cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						grid.add_child(cl)
			panel.add_child(grid)
			return panel

		"Tabs":
			var tc := TabContainer.new()
			tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tc.add_theme_stylebox_override("panel", OpenUITheme.make_box(OpenUITheme.BG_ELEVATED, OpenUITheme.BORDER_SUBTLE, 8, 12, 10, 1))
			for item in props.get("items", []):
				if OpenUIValidation.is_element_node(item) and item["typeName"] == "TabItem":
					var vb := VBoxContainer.new()
					vb.name = OpenUIBuiltins.js_string(item["props"].get("trigger", "Tab"))
					vb.add_theme_constant_override("separation", 8)
					for ch in item["props"].get("content", []):
						if OpenUIValidation.is_element_node(ch):
							vb.add_child(build_control(ch, runtime, form_name))
					tc.add_child(vb)
			return tc

		"Form":
			var fname := OpenUIBuiltins.js_string(props.get("name", "form"))
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 10)
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for ch in props.get("children", []):
				if OpenUIValidation.is_element_node(ch):
					vb.add_child(build_control(ch, runtime, fname))
			return vb

		"FormControl":
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 4)
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var l := Label.new()
			l.text = OpenUIBuiltins.js_string(props.get("label", ""))
			l.add_theme_font_size_override("font_size", 12)
			l.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
			vb.add_child(l)
			var inp = props.get("input", null)
			if OpenUIValidation.is_element_node(inp):
				vb.add_child(build_control(inp, runtime, form_name))
			if props.has("hint") and props["hint"] != null:
				var h := Label.new()
				h.text = OpenUIBuiltins.js_string(props["hint"])
				h.add_theme_font_size_override("font_size", 10)
				h.add_theme_color_override("font_color", OpenUITheme.TEXT_DIM)
				vb.add_child(h)
			return vb

		"Input":
			var le := LineEdit.new()
			var field_name := OpenUIBuiltins.js_string(props.get("name", "input"))
			le.placeholder_text = OpenUIBuiltins.js_string(props.get("placeholder", ""))
			le.add_theme_stylebox_override("normal", OpenUITheme.make_box(OpenUITheme.BG_INPUT, OpenUITheme.BORDER_SUBTLE, 6, 10, 7, 1))
			le.add_theme_stylebox_override("focus", OpenUITheme.make_box(OpenUITheme.BG_INPUT, OpenUITheme.ACCENT_CYAN, 6, 10, 7, 1))
			le.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
			le.add_theme_font_size_override("font_size", 13)
			var binding_target := ""
			var vprop = props.get("value", null)
			if OpenUIEvaluator.is_reactive_assign(vprop):
				binding_target = vprop["target"]
				le.text = OpenUIBuiltins.js_string(runtime.store.get_var(binding_target))
			elif vprop != null:
				le.text = OpenUIBuiltins.js_string(vprop)
			le.text_submitted.connect(func(new_text: String):
				runtime.set_field_value(field_name, new_text, "input", form_name, binding_target)
			)
			le.focus_exited.connect(func():
				runtime.set_field_value(field_name, le.text, "input", form_name, binding_target)
			)
			return le

		"Select":
			var ob := OptionButton.new()
			var field_name := OpenUIBuiltins.js_string(props.get("name", "select"))
			OpenUITheme.style_button(ob, "secondary")
			var binding_target := ""
			var cur_val := ""
			var vprop = props.get("value", null)
			if OpenUIEvaluator.is_reactive_assign(vprop):
				binding_target = vprop["target"]
				cur_val = OpenUIBuiltins.js_string(runtime.store.get_var(binding_target))
			elif vprop != null:
				cur_val = OpenUIBuiltins.js_string(vprop)
			var values: Array = []
			var sel_idx := 0
			for item in props.get("items", []):
				if OpenUIValidation.is_element_node(item) and item["typeName"] == "SelectItem":
					var val_s := OpenUIBuiltins.js_string(item["props"].get("value", ""))
					var lbl_s := OpenUIBuiltins.js_string(item["props"].get("label", val_s))
					if val_s == cur_val:
						sel_idx = values.size()
					values.append(val_s)
					ob.add_item(lbl_s)
			if values.size() > 0:
				ob.select(sel_idx)
			ob.item_selected.connect(func(idx: int):
				if idx >= 0 and idx < values.size():
					runtime.set_field_value(field_name, values[idx], "select", form_name, binding_target)
			)
			return ob

		"Slider":
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 4)
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var field_name := OpenUIBuiltins.js_string(props.get("name", "slider"))
			var binding_target := ""
			var cur_num: float = OpenUIBuiltins.to_number(props.get("min", 0))
			var vprop = props.get("value", null)
			if OpenUIEvaluator.is_reactive_assign(vprop):
				binding_target = vprop["target"]
				cur_num = OpenUIBuiltins.to_number(runtime.store.get_var(binding_target))
			elif vprop != null:
				cur_num = OpenUIBuiltins.to_number(vprop)
			var hb := HBoxContainer.new()
			var lbl := Label.new()
			lbl.text = OpenUIBuiltins.js_string(props.get("label", field_name))
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(lbl)
			var val_lbl := Label.new()
			val_lbl.text = OpenUIBuiltins.js_string(round(cur_num))
			val_lbl.add_theme_font_size_override("font_size", 12)
			val_lbl.add_theme_color_override("font_color", OpenUITheme.ACCENT_CYAN)
			hb.add_child(val_lbl)
			vb.add_child(hb)
			var sl := HSlider.new()
			sl.min_value = OpenUIBuiltins.to_number(props.get("min", 0))
			sl.max_value = OpenUIBuiltins.to_number(props.get("max", 100))
			sl.step = 1.0
			sl.value = cur_num
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.value_changed.connect(func(nv: float):
				val_lbl.text = OpenUIBuiltins.js_string(round(nv))
			)
			sl.drag_ended.connect(func(changed: bool):
				if changed:
					runtime.set_field_value(field_name, sl.value, "slider", form_name, binding_target)
			)
			vb.add_child(sl)
			return vb

		"CheckBox":
			var cb := CheckBox.new()
			var field_name := OpenUIBuiltins.js_string(props.get("name", "checkbox"))
			cb.text = OpenUIBuiltins.js_string(props.get("label", ""))
			cb.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
			cb.add_theme_font_size_override("font_size", 13)
			var binding_target := ""
			var vprop = props.get("checked", false)
			if OpenUIEvaluator.is_reactive_assign(vprop):
				binding_target = vprop["target"]
				cb.button_pressed = OpenUIBuiltins.is_truthy(runtime.store.get_var(binding_target))
			else:
				cb.button_pressed = OpenUIBuiltins.is_truthy(vprop)
			cb.toggled.connect(func(pressed: bool):
				runtime.set_field_value(field_name, pressed, "checkbox", form_name, binding_target)
			)
			return cb

		"Divider":
			var sep := HSeparator.new()
			sep.add_theme_stylebox_override("separator", OpenUITheme.make_box(OpenUITheme.BORDER_SUBTLE, Color(0, 0, 0, 0), 0, 0, 0, 0))
			return sep

		"List":
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 6)
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for it in props.get("items", []):
				if OpenUIValidation.is_element_node(it):
					vb.add_child(build_control(it, runtime, form_name))
				else:
					var l := Label.new()
					l.text = "• " + OpenUIBuiltins.js_string(it)
					l.add_theme_font_size_override("font_size", 12)
					l.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					vb.add_child(l)
			return vb

		_:
			var fallback := Label.new()
			fallback.text = "[%s]" % tname
			fallback.add_theme_color_override("font_color", OpenUITheme.TEXT_DIM)
			return fallback
