extends Control

var _viewport: StarshipViewport
var _renderer: OpenUIRenderer
var _source_view: TextEdit
var _metrics_label: Label
var _status_label: Label
var _ship_hud_label: Label
var _prompt_input: LineEdit
var _gateway: OpenUIGatewayClient
var _library: OpenUILibrary

var _cargo_rows: Array = [
	{"item": "Helium-3 Cells", "kind": "fuel", "qty": 40, "unitPrice": 120},
	{"item": "Quantum Relays", "kind": "tech", "qty": 12, "unitPrice": 480},
	{"item": "Titanium Plates", "kind": "hull", "qty": 25, "unitPrice": 190},
	{"item": "Cryo Medpacks", "kind": "med", "qty": 18, "unitPrice": 210},
]

var _stream_full: String = ""
var _stream_pos: int = 0
var _streaming: bool = false
var _stream_accum: float = 0.0
var _stream_chars_per_sec: float = 420.0
var _last_parse_ms: float = 0.0
var _scenarios: Dictionary = {}

# Scripted demo run (BRIDGE_AUTOPILOT=1) for captures. It drives the bridge through the
# viewport's real input path (pointer motion, presses, wheel), one step per rendered frame so
# Movie Maker mode (--write-movie) stays deterministic, and logs every press as
# "NAME seconds x y" (x, y scaled to a 1920x1080 frame) to BRIDGE_BEATS for the launch film.
var _autopilot_enabled: bool = false
var _ap_frame: int = 0
var _ap_mouse := Vector2.ZERO
var _ap_mask: int = 0
var _ap_beats: FileAccess
var _scroll: ScrollContainer

func _ready() -> void:
	_scenarios = MissionScenarios.get_scenarios()
	_library = OpenUIComponents.create_default_library()
	_library.define_action(
		"ShipCommand",
		"Sends a live hardware command to the Godot Starship Bridge scene.",
		{"command": {"type": "string"}, "value": {}},
		["command"]
	)

	_gateway = OpenUIGatewayClient.new()
	add_child(_gateway)
	_gateway.chunk_received.connect(_on_gateway_chunk)
	_gateway.stream_completed.connect(_on_gateway_done)
	_gateway.stream_failed.connect(func(err: String): _status_label.text = "Gateway error: " + err)

	_build_layout()
	_update_ship_hud()
	start_scenario("tactical", true)
	if OS.get_environment("BRIDGE_AUTOPILOT") == "1":
		_autopilot_enabled = true
		var beats_path := OS.get_environment("BRIDGE_BEATS")
		if not beats_path.is_empty():
			_ap_beats = FileAccess.open(beats_path, FileAccess.WRITE)
		_run_autopilot()

func _build_layout() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var root_vb := VBoxContainer.new()
	root_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vb.add_theme_constant_override("separation", 0)
	add_child(root_vb)

	# ── Top Bridge Header Bar ──
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(Color(0.035, 0.048, 0.082, 0.98), OpenUITheme.BORDER_SUBTLE, 0, 18, 10, 1))
	root_vb.add_child(top_panel)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 16)
	top_panel.add_child(top_hb)

	var brand := Label.new()
	brand.text = "OPENUI-GODOT  //  NATIVE GDSCRIPT 4 RENDERER"
	brand.add_theme_font_size_override("font_size", 14)
	brand.add_theme_color_override("font_color", OpenUITheme.ACCENT_CYAN)
	top_hb.add_child(brand)

	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", OpenUITheme.make_box(Color(0.06, 0.73, 0.51, 0.16), Color(0.06, 0.73, 0.51, 0.55), 99, 10, 3, 1))
	var blbl := Label.new()
	blbl.text = "59/59 OPENUI 1.0 CONFORMANCE"
	blbl.add_theme_font_size_override("font_size", 11)
	blbl.add_theme_color_override("font_color", OpenUITheme.ACCENT_EMERALD.lightened(0.25))
	badge.add_child(blbl)
	top_hb.add_child(badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(spacer)

	_ship_hud_label = Label.new()
	_ship_hud_label.add_theme_font_size_override("font_size", 12)
	_ship_hud_label.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
	top_hb.add_child(_ship_hud_label)

	# ── Main 3-Column Split: [Live Ship Canvas] | [Native OpenUI Renderer] | [Live OpenUI Lang Inspector] ──
	var main_hb := HBoxContainer.new()
	main_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_hb.add_theme_constant_override("separation", 0)
	root_vb.add_child(main_hb)

	# Col 1: Live Animated Godot Starship Viewport (38%)
	_viewport = StarshipViewport.new()
	_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport.size_flags_stretch_ratio = 1.05
	main_hb.add_child(_viewport)

	# Col 2: Native OpenUIRenderer Panel (38%)
	var center_panel := PanelContainer.new()
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_stretch_ratio = 1.25
	center_panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(Color(0.032, 0.044, 0.074, 0.98), OpenUITheme.BORDER_SUBTLE, 0, 16, 14, 1))
	main_hb.add_child(center_panel)

	var center_vb := VBoxContainer.new()
	center_vb.add_theme_constant_override("separation", 10)
	center_panel.add_child(center_vb)

	var center_hdr := HBoxContainer.new()
	var ch_title := Label.new()
	ch_title.text = "LIVE NATIVE GODOT UI STREAM"
	ch_title.add_theme_font_size_override("font_size", 11)
	ch_title.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
	ch_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_hdr.add_child(ch_title)

	_status_label = Label.new()
	_status_label.text = "READY"
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", OpenUITheme.ACCENT_EMERALD)
	center_hdr.add_child(_status_label)
	center_vb.add_child(center_hdr)

	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center_vb.add_child(scroll)

	_renderer = OpenUIRenderer.new()
	_renderer.setup(_library, _build_tool_provider())
	_renderer.action_triggered.connect(_on_openui_action)
	_renderer.parse_updated.connect(_on_parse_updated)
	scroll.add_child(_renderer)

	# Col 3: Raw OpenUI Lang 1.0 Streaming Inspector (24%)
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.78
	right_panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(Color(0.024, 0.033, 0.056, 0.99), OpenUITheme.BORDER_SUBTLE, 0, 14, 14, 1))
	main_hb.add_child(right_panel)

	var right_vb := VBoxContainer.new()
	right_vb.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_vb)

	var r_title := Label.new()
	r_title.text = "OPENUI LANG 1.0 STREAM INSPECTOR"
	r_title.add_theme_font_size_override("font_size", 11)
	r_title.add_theme_color_override("font_color", OpenUITheme.ACCENT_AMBER)
	right_vb.add_child(r_title)

	_metrics_label = Label.new()
	_metrics_label.text = "Statements: 0  |  Parse: 0.0 ms"
	_metrics_label.add_theme_font_size_override("font_size", 11)
	_metrics_label.add_theme_color_override("font_color", OpenUITheme.TEXT_MUTED)
	right_vb.add_child(_metrics_label)

	_source_view = TextEdit.new()
	_source_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_source_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_source_view.editable = false
	_source_view.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_source_view.add_theme_stylebox_override("normal", OpenUITheme.make_box(Color(0.018, 0.025, 0.043, 1.0), OpenUITheme.BORDER_SUBTLE, 8, 10, 10, 1))
	_source_view.add_theme_stylebox_override("read_only", OpenUITheme.make_box(Color(0.018, 0.025, 0.043, 1.0), OpenUITheme.BORDER_SUBTLE, 8, 10, 10, 1))
	_source_view.add_theme_color_override("font_readonly_color", Color(0.68, 0.88, 0.98, 1.0))
	_source_view.add_theme_font_size_override("font_size", 11)
	right_vb.add_child(_source_view)

	# ── Bottom Mission Selector & Command Bar ──
	var bot_panel := PanelContainer.new()
	bot_panel.add_theme_stylebox_override("panel", OpenUITheme.make_box(Color(0.035, 0.048, 0.082, 0.98), OpenUITheme.BORDER_SUBTLE, 0, 18, 10, 1))
	root_vb.add_child(bot_panel)

	var bot_hb := HBoxContainer.new()
	bot_hb.add_theme_constant_override("separation", 8)
	bot_panel.add_child(bot_hb)

	var scenario_defs := [
		["tactical", "1. Tactical Shields"],
		["trade", "2. Cargo Manifest"],
		["warp", "3. Warp Plotter"],
		["diagnostics", "4. Hull & Crew"],
	]
	for sd in scenario_defs:
		var btn := Button.new()
		btn.text = sd[1]
		OpenUITheme.style_button(btn, "secondary")
		var key: String = sd[0]
		btn.pressed.connect(func(): start_scenario(key, true))
		bot_hb.add_child(btn)

	_prompt_input = LineEdit.new()
	_prompt_input.placeholder_text = "Ask Bridge AI (streams OpenUI Lang 1.0 live; set THESYS_API_KEY env for live LLM)..."
	_prompt_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prompt_input.add_theme_stylebox_override("normal", OpenUITheme.make_box(OpenUITheme.BG_INPUT, OpenUITheme.BORDER_SUBTLE, 8, 12, 8, 1))
	_prompt_input.add_theme_color_override("font_color", OpenUITheme.TEXT_PRIMARY)
	_prompt_input.add_theme_font_size_override("font_size", 12)
	_prompt_input.text_submitted.connect(_on_custom_prompt)
	bot_hb.add_child(_prompt_input)

	var send_btn := Button.new()
	send_btn.text = "Stream UI"
	OpenUITheme.style_button(send_btn, "primary")
	send_btn.pressed.connect(func(): _on_custom_prompt(_prompt_input.text))
	bot_hb.add_child(send_btn)

func _build_tool_provider() -> Dictionary:
	return {
		"get_ship_status": func(_args: Dictionary):
			return {
				"hull": _viewport.hull,
				"shields": _viewport.shields,
				"credits": _viewport.credits,
				"sector": _viewport.sector,
			},
		"apply_shields": func(args: Dictionary):
			_viewport.trigger_shield_flare(OpenUIBuiltins.to_number(args.get("boost", 80)))
			_viewport.alert_mode = OpenUIBuiltins.is_truthy(args.get("alert", false))
			_update_ship_hud()
			return {"ok": true},
		"get_cargo_manifest": func(_args: Dictionary):
			return {"rows": _cargo_rows.duplicate(true)},
		"buy_fuel": func(args: Dictionary):
			var units := int(OpenUIBuiltins.to_number(args.get("units", 10)))
			_viewport.credits = maxi(0, _viewport.credits - units * 120)
			_cargo_rows[0]["qty"] = int(_cargo_rows[0]["qty"]) + units
			_update_ship_hud()
			return {"ok": true},
		"sell_cargo": func(args: Dictionary):
			var item_name := str(args.get("item", ""))
			for row in _cargo_rows:
				if row["item"] == item_name and int(row["qty"]) > 0:
					_viewport.credits += int(row["qty"]) * int(row["unitPrice"])
					row["qty"] = 0
			_update_ship_hud()
			return {"ok": true},
		"engage_warp": func(args: Dictionary):
			var dest := str(args.get("destination", "proxima"))
			var names := {"proxima": "Proxima Centauri", "trappist": "TRAPPIST-1e", "cygnus": "Cygnus X-1"}
			_viewport.sector = names.get(dest, dest)
			_viewport.trigger_warp(OpenUIBuiltins.to_number(args.get("factor", 7)))
			_update_ship_hud()
			return {"ok": true},
		"repair_hull": func(args: Dictionary):
			_viewport.trigger_repair(OpenUIBuiltins.to_number(args.get("amount", 18)))
			_update_ship_hud()
			return {"ok": true},
	}

func start_scenario(key: String, stream_live: bool = true) -> void:
	if not _scenarios.has(key):
		return
	var prog: String = _scenarios[key]["program"].strip_edges()
	_renderer.reset()
	_source_view.text = ""
	if stream_live:
		_stream_full = prog
		_stream_pos = 0
		_streaming = true
		_stream_accum = 0.0
		_status_label.text = "STREAMING TOKENS..."
		_status_label.add_theme_color_override("font_color", OpenUITheme.ACCENT_AMBER)
	else:
		_streaming = false
		_source_view.text = prog
		var t0 := Time.get_ticks_usec()
		_renderer.set_response(prog, true)
		_last_parse_ms = float(Time.get_ticks_usec() - t0) / 1000.0
		_status_label.text = "STREAM COMPLETE"
		_status_label.add_theme_color_override("font_color", OpenUITheme.ACCENT_EMERALD)

func render_partial_ratio(key: String, ratio: float) -> void:
	if not _scenarios.has(key):
		return
	var prog: String = _scenarios[key]["program"].strip_edges()
	var cut := clampi(int(float(prog.length()) * ratio), 1, prog.length())
	var partial := prog.substr(0, cut)
	_streaming = false
	_renderer.reset()
	_source_view.text = partial
	var t0 := Time.get_ticks_usec()
	_renderer.push_chunk(partial, ratio >= 0.999)
	_last_parse_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_status_label.text = "STREAMING %d%%..." % int(round(ratio * 100.0)) if ratio < 0.999 else "STREAM COMPLETE"
	_status_label.add_theme_color_override("font_color", OpenUITheme.ACCENT_AMBER if ratio < 0.999 else OpenUITheme.ACCENT_EMERALD)

func _run_autopilot() -> void:
	_ap_mouse = Vector2(size.x * 0.62, size.y * 0.55)
	await _ap_wait(6.0)
	await _ap_click("CARGO", _ap_find_button("2. Cargo Manifest"))
	await _ap_wait_stream(0.8)
	await _ap_click("TECH", _ap_find_button("Tech"))
	await _ap_wait(1.3)
	await _ap_click("HULL", _ap_find_button("Hull"))
	await _ap_wait(1.2)
	await _ap_click("WARP", _ap_find_button("3. Warp Plotter"))
	await _ap_wait_stream(0.5)
	await _ap_click("ENGAGE", _ap_find_button("ENGAGE HYPERSPACE WARP"))
	await _ap_wait(2.6)
	await _ap_click("ABORT", _ap_find_button("Abort & Drop Sublight"))
	await _ap_wait(0.9)
	await _ap_click("TACTICAL", _ap_find_button("1. Tactical Shields"))
	await _ap_wait_stream(0.6)
	await _ap_click("RED_ALERT", _ap_find_button("Trigger Red Alert"))
	await _ap_wait(1.0)
	await _ap_scroll_to(0.0)
	await _ap_wait(3.5)
	if _ap_beats:
		_ap_beats.close()
	get_tree().quit()

func _ap_wait(seconds: float) -> void:
	for i in int(round(seconds * 60.0)):
		await get_tree().process_frame

func _ap_wait_stream(after: float) -> void:
	while _streaming:
		await get_tree().process_frame
	await _ap_wait(after)

func _ap_find_button(label: String, from: Node = self) -> Button:
	for child in from.get_children():
		if child is Button and (child as Button).text == label and (child as Button).is_visible_in_tree():
			return child
		var found := _ap_find_button(label, child)
		if found:
			return found
	return null

func _ap_log(beat: String, at: Vector2) -> void:
	var k := 1920.0 / size.x
	var line := "%s %.3f %.1f %.1f" % [beat, float(_ap_frame) / 60.0, at.x * k, at.y * k]
	print("BEAT ", line)
	if _ap_beats:
		_ap_beats.store_line(line)

func _ap_send_motion(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	ev.relative = p - _ap_mouse
	ev.button_mask = _ap_mask
	_ap_mouse = p
	get_viewport().push_input(ev, true)

func _ap_send_button(index: MouseButton, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = index
	ev.pressed = pressed
	ev.position = _ap_mouse
	ev.global_position = _ap_mouse
	if index == MOUSE_BUTTON_LEFT:
		_ap_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	ev.button_mask = _ap_mask
	get_viewport().push_input(ev, true)

func _ap_move_to(target: Vector2, seconds: float) -> void:
	var from := _ap_mouse
	var n := maxi(1, int(round(seconds * 60.0)))
	for i in range(1, n + 1):
		var p := float(i) / float(n)
		p = 4.0 * p * p * p if p < 0.5 else 1.0 - pow(-2.0 * p + 2.0, 3.0) / 2.0
		_ap_send_motion(from.lerp(target, p))
		await get_tree().process_frame

# Wheel the renderer's scroll area (pointer over it) until scroll_vertical reaches `target_px`.
func _ap_scroll_to(target_px: float) -> void:
	var area := _scroll.get_global_rect()
	if not area.has_point(_ap_mouse):
		await _ap_move_to(area.get_center(), 0.5)
	var guard := 0
	while absf(float(_scroll.scroll_vertical) - target_px) > 4.0 and guard < 90:
		var down := target_px > float(_scroll.scroll_vertical)
		var before := _scroll.scroll_vertical
		_ap_send_button(MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP, true)
		_ap_send_button(MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP, false)
		await _ap_wait(2.0 / 60.0)
		if _scroll.scroll_vertical == before:
			break
		guard += 1

func _ap_click(beat: String, target: Control) -> void:
	if target == null:
		push_error("autopilot: no button for " + beat)
		return
	var area := _scroll.get_global_rect()
	if _scroll.is_ancestor_of(target) and not area.encloses(target.get_global_rect()):
		var over := target.get_global_rect().end.y - area.end.y + 24.0
		await _ap_scroll_to(_scroll.scroll_vertical + maxf(over, 0.0))
	var at := target.get_global_rect().get_center()
	await _ap_move_to(at, 0.65)
	await _ap_wait(0.12)
	_ap_log(beat, at)
	_ap_send_button(MOUSE_BUTTON_LEFT, true)
	await _ap_wait(0.07)
	_ap_send_button(MOUSE_BUTTON_LEFT, false)

func _process(delta: float) -> void:
	if _autopilot_enabled:
		_ap_frame += 1
	if not _streaming:
		return
	_stream_accum += delta * _stream_chars_per_sec
	var take := int(_stream_accum)
	if take <= 0:
		return
	_stream_accum -= float(take)
	var next_pos := mini(_stream_pos + take, _stream_full.length())
	var chunk := _stream_full.substr(_stream_pos, next_pos - _stream_pos)
	_stream_pos = next_pos
	var done := _stream_pos >= _stream_full.length()
	_source_view.text += chunk
	_source_view.scroll_vertical = _source_view.get_line_count()
	_status_label.text = "STREAMING %d%%..." % int(100.0 * float(_stream_pos) / float(_stream_full.length()))
	var t0 := Time.get_ticks_usec()
	_renderer.push_chunk(chunk, done)
	_last_parse_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	if done:
		_streaming = false
		_status_label.text = "STREAM COMPLETE"
		_status_label.add_theme_color_override("font_color", OpenUITheme.ACCENT_EMERALD)

func _on_custom_prompt(prompt: String) -> void:
	var p := prompt.strip_edges()
	if p.is_empty():
		return
	var api_key := OS.get_environment("THESYS_API_KEY")
	if not api_key.is_empty():
		_renderer.reset()
		_source_view.text = ""
		_status_label.text = "LIVE GATEWAY STREAM..."
		_status_label.add_theme_color_override("font_color", OpenUITheme.ACCENT_CYAN)
		var sys := _library.generate_system_prompt("You are the AI Bridge Computer aboard starship USS OPENUI-01.")
		_gateway.stream_completion(api_key, sys, p)
		return
	var low := p.to_lower()
	if low.contains("warp") or low.contains("jump") or low.contains("fuel"):
		start_scenario("warp", true)
	elif low.contains("cargo") or low.contains("trade") or low.contains("buy") or low.contains("sell"):
		start_scenario("trade", true)
	elif low.contains("hull") or low.contains("crew") or low.contains("repair") or low.contains("med"):
		start_scenario("diagnostics", true)
	else:
		start_scenario("tactical", true)

func _on_gateway_chunk(delta_txt: String) -> void:
	_source_view.text += delta_txt
	var t0 := Time.get_ticks_usec()
	_renderer.push_chunk(delta_txt, false)
	_last_parse_ms = float(Time.get_ticks_usec() - t0) / 1000.0

func _on_gateway_done(_full: String) -> void:
	_renderer.push_chunk("", true)
	_status_label.text = "GATEWAY STREAM COMPLETE"
	_status_label.add_theme_color_override("font_color", OpenUITheme.ACCENT_EMERALD)

func _on_openui_action(ev: Dictionary) -> void:
	var etype: String = str(ev.get("type", ""))
	if etype == "ShipCommand":
		var params: Dictionary = ev.get("params", {})
		var cmd: String = str(params.get("command", ""))
		var val = params.get("value", 0)
		match cmd:
			"shield_flare":
				_viewport.trigger_shield_flare(OpenUIBuiltins.to_number(val))
			"toggle_alert":
				_viewport.alert_mode = OpenUIBuiltins.is_truthy(val)
			"reset_ship":
				_viewport.alert_mode = false
				_viewport.stop_warp()
				_viewport.shields = 82.0
			"engage_warp":
				_viewport.trigger_warp(OpenUIBuiltins.to_number(val))
			"drop_warp":
				_viewport.stop_warp()
			"repair_sparks":
				_viewport.trigger_repair(0.0)
		_update_ship_hud()
		_status_label.text = "EXECUTED @ShipCommand(%s)" % cmd
	elif etype == "continue_conversation":
		_status_label.text = "AI EVENT: " + str(ev.get("humanFriendlyMessage", ""))

func _on_parse_updated(parse_res: Dictionary) -> void:
	var meta: Dictionary = parse_res.get("meta", {})
	var scount := int(meta.get("statementCount", 0))
	var ecount := int(meta.get("errors", []).size())
	_metrics_label.text = "Statements: %d  |  Errors: %d  |  Parse: %.2f ms" % [scount, ecount, _last_parse_ms]

func _update_ship_hud() -> void:
	_ship_hud_label.text = "HULL %d%%   |   SHIELDS %d%%   |   CREDITS %d CR   |   %s" % [
		int(_viewport.hull), int(_viewport.shields), _viewport.credits, _viewport.sector.to_upper()
	]
