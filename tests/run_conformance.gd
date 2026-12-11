extends SceneTree

var FIXTURES_DIR: String = OS.get_environment("OPENUI_FIXTURES") if not OS.get_environment("OPENUI_FIXTURES").is_empty() else ProjectSettings.globalize_path("res://tests/fixtures")

var _spec: Dictionary
var _schema: Dictionary
var _lib: OpenUILibrary
var _action_params: Dictionary = {}

func _init() -> void:
	var code := _run_all()
	quit(code)

func _read_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()

func _list_dirs(path: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(path)
	if d == null:
		return out
	d.list_dir_begin()
	var name := d.get_next()
	while not name.is_empty():
		if d.current_is_dir() and not name.begins_with("."):
			out.append(name)
		name = d.get_next()
	d.list_dir_end()
	out.sort()
	return out

func _setup_library() -> void:
	_spec = JSON.parse_string(_read_text(FIXTURES_DIR + "/library.json"))
	_schema = _spec["schema"]
	_lib = OpenUILibrary.new(_spec["root"])

	var reactive_re := RegEx.new()
	reactive_re.compile("(\\w+)\\??: \\$binding<")

	var comps: Dictionary = _spec["components"]
	for cname in comps.keys():
		var cinfo: Dictionary = comps[cname]
		var rprops: Array = []
		for m in reactive_re.search_all(cinfo["signature"]):
			rprops.append(m.get_string(1))
		var def: Dictionary = _schema["$defs"][cname]
		_lib.define_component(
			cname,
			cinfo["description"],
			def.get("properties", {}),
			def.get("required", []),
			rprops
		)

	var fns: Dictionary = _schema.get("functions", {})
	if fns.has("Upper"):
		_lib.define_function(
			"Upper",
			fns["Upper"].get("description", ""),
			fns["Upper"]["params"].get("properties", {}),
			fns["Upper"]["params"].get("required", []),
			fns["Upper"].get("returns", null),
			func(args: Dictionary):
				return str(args.get("text", "")).to_upper()
		)

	var acts: Dictionary = _schema.get("actions", {})
	for aname in acts.keys():
		var adef: Dictionary = acts[aname]
		_lib.define_action(
			aname,
			adef.get("description", ""),
			adef["params"].get("properties", {}),
			adef["params"].get("required", [])
		)
		_action_params[aname] = adef["params"].get("properties", {}).keys()

func _normalize_num(v):
	if typeof(v) == TYPE_FLOAT:
		if float(int(v)) == v and absf(v) < 1e15:
			return int(v)
	return v

func _deep_same(a, b) -> bool:
	var na = _normalize_num(a)
	var nb = _normalize_num(b)
	var ta := typeof(na)
	var tb := typeof(nb)
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
		return is_equal_approx(float(na), float(nb))
	if ta != tb:
		return false
	if ta == TYPE_ARRAY:
		if na.size() != nb.size():
			return false
		for i in range(na.size()):
			if not _deep_same(na[i], nb[i]):
				return false
		return true
	if ta == TYPE_DICTIONARY:
		if na.size() != nb.size():
			return false
		for k in na.keys():
			if not nb.has(k) or not _deep_same(na[k], nb[k]):
				return false
		return true
	return na == nb

func _summarize_action(s: Dictionary, ev: Callable) -> Dictionary:
	match s.get("type", ""):
		"continue_conversation":
			var args: Array = [s.get("message", "")]
			if s.has("context") and s["context"] != null:
				args.append(s["context"])
			return {"action": "ToAssistant", "args": args}
		"open_url":
			return {"action": "OpenUrl", "args": [s.get("url", "")]}
		"set":
			return {"action": "Set", "args": [s["target"], ev.call(s["valueAST"])]}
		"reset":
			return {"action": "Reset", "args": s.get("targets", [])}
		"run":
			return {"action": "Run", "args": [s["statementId"]]}
		_:
			var cname: String = s.get("name", "")
			var params: Dictionary = s.get("params", {})
			var keys: Array = _action_params.get(cname, params.keys())
			var args: Array = []
			for k in keys:
				args.append(_summarize(params.get(k, null), ev))
			return {"action": cname, "args": args}

func _summarize(v, ev: Callable):
	if v == null:
		return null
	if typeof(v) == TYPE_ARRAY:
		var out: Array = []
		for x in v:
			out.append(_summarize(x, ev))
		return out
	if typeof(v) != TYPE_DICTIONARY:
		return v
	if v.get("type") == "element":
		var props: Dictionary = {}
		for k in v["props"].keys():
			var sv = _summarize(v["props"][k], ev)
			if sv != null:
				props[k] = sv
		return {"type": v["typeName"], "props": props}
	if v.has("steps") and typeof(v["steps"]) == TYPE_ARRAY:
		var acts: Array = []
		for s in v["steps"]:
			acts.append(_summarize_action(s, ev))
		return {"actions": acts}
	if v.get("__reactive") == "assign":
		return {"$binding": v["target"]}
	var out_d: Dictionary = {}
	for k in v.keys():
		out_d[k] = _summarize(v[k], ev)
	return out_d

func _evaluate_result(result: Dictionary) -> Dictionary:
	var store := OpenUIStore.new()
	store.initialize(result.get("stateDeclarations", {}), {})
	var ctx := {
		"getState": func(n: String): return store.get_var(n),
		"resolveRef": func(n: String):
			for q in result.get("queryStatements", []):
				if q["statementId"] == n:
					if q.get("defaultsAST") != null:
						return OpenUIEvaluator.evaluate(q["defaultsAST"], {
							"getState": func(sn: String): return store.get_var(sn),
							"resolveRef": func(_sn: String): return null,
						})
					return null
			for m in result.get("mutationStatements", []):
				if m["statementId"] == n:
					return {"status": "idle", "data": null, "error": null}
			return null,
		"functions": _lib.get_runtime_functions(),
		"actions": _lib.get_runtime_actions(),
	}
	var runtime_errors: Array = []
	var tree = OpenUIEvaluator.evaluate_root(result, {
		"ctx": ctx,
		"schemaCtx": _lib.get_schema_ctx(),
		"errors": runtime_errors,
	})
	var error_objects: Array = []
	for e in result["meta"]["errors"]:
		var eo: Dictionary = e.duplicate()
		eo["source"] = "parser"
		if eo.get("path", "") == "":
			eo.erase("path")
		error_objects.append(eo)
	for re in runtime_errors:
		error_objects.append(re)

	var errs: Array = []
	for eo in error_objects:
		var item: Dictionary = {"code": eo["code"]}
		if eo.has("statementId") and eo["statementId"] != null:
			item["statementId"] = eo["statementId"]
		errs.append(item)

	return {
		"tree": tree,
		"root": _summarize(tree, func(ast): return OpenUIEvaluator.evaluate(ast, ctx)),
		"errors": errs,
		"errorObjects": error_objects,
		"unresolved": result["meta"]["unresolved"],
		"orphans": result["meta"]["orphaned"],
		"incomplete": result["meta"]["incomplete"],
		"state": result.get("stateDeclarations", {}),
	}

func _claims(expected_list: Array, actual_list: Array) -> bool:
	var pool: Array = actual_list.duplicate()
	var sorted_exp: Array = expected_list.duplicate()
	sorted_exp.sort_custom(func(a, b): return a.size() > b.size())
	for e in sorted_exp:
		var found: int = -1
		for i in range(pool.size()):
			var a: Dictionary = pool[i]
			var ok: bool = true
			for k in e.keys():
				var av = a.get(k, null)
				if not _deep_same(e[k], av):
					ok = false
					break
			if ok:
				found = i
				break
		if found == -1:
			return false
		pool.remove_at(found)
	return true

func _as_set(arr: Array) -> Array:
	var d: Dictionary = {}
	for x in arr:
		d[str(x)] = true
	var keys := d.keys()
	keys.sort()
	return keys

func _check(id: String, expected: Dictionary, result: Dictionary, statements = null) -> Array[String]:
	var actual := _evaluate_result(result)
	if statements != null:
		actual["statements"] = statements
	var diffs: Array[String] = []
	var optional_keys := ["state", "statements", "errorObjects"]

	for k in ["root", "errors", "unresolved", "orphans", "incomplete", "state", "statements", "errorObjects"]:
		if not expected.has(k) and (k in optional_keys):
			continue
		var want = expected.get(k, null)
		var got = actual.get(k, null)
		var ok: bool = false
		if k == "errors":
			ok = want.size() == got.size() and _claims(want, got)
		elif k == "errorObjects":
			ok = _claims(want, got)
		elif k == "unresolved" or k == "orphans":
			ok = _deep_same(_as_set(want), _as_set(got))
		else:
			ok = _deep_same(want, got)
		if not ok:
			diffs.append("%s: expected %s, got %s" % [k, JSON.stringify(want), JSON.stringify(got)])

	if id.contains("-roundtrip-") and actual["tree"] != null:
		var ser := OpenUISerialize.json_to_openui(actual["tree"], _schema)
		var again = _evaluate_result(OpenUIParser.create_parser(_schema, _spec["root"]).parse_text(ser))["root"]
		if not _deep_same(again, expected["root"]):
			diffs.append("roundtrip: %s -> %s" % [ser, JSON.stringify(again)])

	return diffs

func _find_node_by_stmt_id(node, target_id: String, current_form = null) -> Variant:
	if typeof(node) != TYPE_DICTIONARY or node.get("type") != "element":
		return null
	var next_form = current_form
	if node["typeName"] == "Form":
		next_form = node["props"].get("name", current_form)
	if node.get("statementId") == target_id:
		return {"node": node, "formName": next_form}
	for pv in node["props"].values():
		if typeof(pv) == TYPE_DICTIONARY and pv.get("type") == "element":
			var found = _find_node_by_stmt_id(pv, target_id, next_form)
			if found != null:
				return found
		elif typeof(pv) == TYPE_ARRAY:
			for it in pv:
				if typeof(it) == TYPE_DICTIONARY and it.get("type") == "element":
					var found = _find_node_by_stmt_id(it, target_id, next_form)
					if found != null:
						return found
	return null

func _run_interactions(case_dir: String, program_text: String) -> Array[String]:
	var raw := _read_text(case_dir + "/interactions.json")
	if raw.is_empty():
		return []
	var spec: Dictionary = JSON.parse_string(raw)
	var rt := OpenUIRuntime.new(_lib, _schema)
	var events: Array = []
	rt.action_event.connect(func(ev: Dictionary): events.append(ev))

	var interactions: Array = spec.get("interactions", [])
	var state_box := {"mounted": false, "tree": null}

	var ensure_mounted := func():
		if not state_box["mounted"]:
			state_box["mounted"] = true
			var res := rt.set_response(program_text, true)
			state_box["tree"] = res["tree"]

	for step in interactions:
		if step.has("tool"):
			var tname: String = step["tool"]
			var tres = step.get("result", null)
			rt.tool_provider[tname] = func(_args: Dictionary): return tres
			continue
		ensure_mounted.call()
		if step.has("click"):
			var target_id: String = step["click"]
			var found: Variant = _find_node_by_stmt_id(state_box["tree"], target_id)
			if found != null:
				var el: Dictionary = found["node"]
				rt.trigger_action(str(el["props"].get("label", "")), el["props"].get("action", null), found["formName"])
				state_box["tree"] = rt.evaluate_current_tree()
		elif step.has("type"):
			var pair: Array = step["type"]
			var target_id: String = pair[0]
			var text_val: String = pair[1]
			var found: Variant = _find_node_by_stmt_id(state_box["tree"], target_id)
			if found != null:
				var el: Dictionary = found["node"]
				var binding_target: String = ""
				var vprop = el["props"].get("value", null)
				if OpenUIEvaluator.is_reactive_assign(vprop):
					binding_target = vprop["target"]
				rt.set_field_value(str(el["props"].get("name", "")), text_val, "input", found["formName"], binding_target)
				state_box["tree"] = rt.evaluate_current_tree()

	ensure_mounted.call()
	var diffs: Array[String] = []
	var exp_dict: Dictionary = spec.get("expected", {})

	if exp_dict.has("events"):
		var want_evs: Array = exp_dict["events"]
		if want_evs.size() != events.size():
			diffs.append("interactions.events count: expected %d, got %d (%s)" % [want_evs.size(), events.size(), JSON.stringify(events)])
		else:
			for i in range(want_evs.size()):
				var we: Dictionary = want_evs[i]
				var ge: Dictionary = events[i]
				for k in we.keys():
					var gv = ge.get(k, null)
					if not _deep_same(we[k], gv):
						diffs.append("interactions.events[%d].%s: expected %s, got %s" % [i, k, JSON.stringify(we[k]), JSON.stringify(gv)])

	if exp_dict.has("state"):
		var snap := rt.store.get_snapshot()
		for k in exp_dict["state"].keys():
			if not _deep_same(exp_dict["state"][k], snap.get(k, null)):
				diffs.append("interactions.state.%s: expected %s, got %s" % [k, JSON.stringify(exp_dict["state"][k]), JSON.stringify(snap.get(k, null))])

	if exp_dict.has("toolCalls"):
		if not _deep_same(exp_dict["toolCalls"], rt.get_tool_call_log()):
			diffs.append("interactions.toolCalls: expected %s, got %s" % [JSON.stringify(exp_dict["toolCalls"]), JSON.stringify(rt.get_tool_call_log())])

	return diffs

func _run_case(area: String, name: String) -> Array[String]:
	var id := area + "/" + name
	var case_dir := FIXTURES_DIR + "/" + id

	if FileAccess.file_exists(case_dir + "/validation.json"):
		var vspec: Dictionary = JSON.parse_string(_read_text(case_dir + "/validation.json"))
		var diffs: Array[String] = []
		var cases: Array = vspec["cases"]
		for i in range(cases.size()):
			var c: Dictionary = cases[i]
			var parsed_rules := OpenUIValidation.parse_structured_rules(c["rules"])
			var err = OpenUIValidation.validate_field(c.get("value", null), parsed_rules)
			var is_valid: bool = (err == null)
			if is_valid != bool(c["valid"]):
				diffs.append("validation[%d]: rules=%s val=%s expected=%s got=%s" % [i, JSON.stringify(c["rules"]), JSON.stringify(c.get("value")), str(c["valid"]), str(err)])
		return diffs

	var expected: Dictionary = JSON.parse_string(_read_text(case_dir + "/expected.json"))
	var parser := OpenUIParser.create_parser(_schema, _spec["root"])

	if FileAccess.file_exists(case_dir + "/chunks.json"):
		var chunks: Array = JSON.parse_string(_read_text(case_dir + "/chunks.json"))
		var sp := OpenUIParser.create_streaming_parser(_schema, _spec["root"])
		for i in range(chunks.size()):
			sp.push(str(chunks[i]), i == chunks.size() - 1)
		var diffs: Array[String] = []
		for d in _check(id, expected, sp.get_result(true)):
			diffs.append("streamed " + d)
		var joined := "".join(PackedStringArray(chunks))
		for d in _check(id, expected, parser.parse_text(joined)):
			diffs.append("batch " + d)
		return diffs

	var input_text := _read_text(case_dir + "/input.oui")
	if FileAccess.file_exists(case_dir + "/patch.oui"):
		var patch_text := _read_text(case_dir + "/patch.oui")
		var merged := OpenUIMerge.merge_statements(input_text, patch_text)
		var stmt_re := RegEx.new()
		stmt_re.compile("^(\\$?\\w+)\\s*=(?!=)")
		var stmt_names: Array = []
		for line in merged.split("\n"):
			var m := stmt_re.search(line)
			if m != null:
				stmt_names.append(m.get_string(1))
		return _check(id, expected, parser.parse_text(merged), stmt_names)

	var diffs := _check(id, expected, parser.parse_text(input_text))
	if FileAccess.file_exists(case_dir + "/interactions.json"):
		diffs.append_array(_run_interactions(case_dir, input_text))
	return diffs

func _run_all() -> int:
	_setup_library()
	var total: int = 0
	var passed: int = 0
	var failed_cases: Array[String] = []

	for area in _list_dirs(FIXTURES_DIR):
		for cname in _list_dirs(FIXTURES_DIR + "/" + area):
			total += 1
			var diffs := _run_case(area, cname)
			if diffs.is_empty():
				passed += 1
				print("  PASS  %s/%s" % [area, cname])
			else:
				failed_cases.append(area + "/" + cname)
				print("  FAIL  %s/%s" % [area, cname])
				for d in diffs:
					print("        -> " + d)

	print("\n============================================================")
	print("OpenUI Lang 1.0 Conformance (Godot 4 GDScript): %d / %d PASSED" % [passed, total])
	print("============================================================")
	return 0 if failed_cases.is_empty() else 1
