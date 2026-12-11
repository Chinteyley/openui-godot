class_name OpenUIRuntime
extends RefCounted

signal tree_updated(tree)
signal action_event(event: Dictionary)
signal errors_changed(errors: Array)

var library: OpenUILibrary
var store: OpenUIStore = OpenUIStore.new()
var tool_provider: Dictionary = {}  # tool_name -> Callable(args: Dictionary) -> Variant

var _parser: OpenUIStreamingParser
var _last_parse: Dictionary = {}
var _query_results: Dictionary = {}     # statementId -> result
var _query_last_args: Dictionary = {}   # statementId -> serialized args
var _mutation_states: Dictionary = {}   # statementId -> {status, data, error}
var _form_state: Dictionary = {}        # formName -> {fieldName: {value, componentType}}
var _page_fields: Dictionary = {}       # fieldName -> {value, componentType}
var _tool_call_log: Array = []          # [{tool, args}]
var _last_runtime_errors: Array = []

func _init(p_library: OpenUILibrary, custom_schema = null) -> void:
	library = p_library
	var schema: Dictionary = custom_schema if custom_schema != null else library.to_json_schema()
	_parser = OpenUIParser.create_streaming_parser(schema, library.root_component)

func reset() -> void:
	_parser.reset()
	store.clear()
	_last_parse = {}
	_query_results.clear()
	_query_last_args.clear()
	_mutation_states.clear()
	_form_state.clear()
	_page_fields.clear()
	_tool_call_log.clear()
	_last_runtime_errors.clear()

func push_chunk(chunk: String, complete: bool = false) -> Dictionary:
	_last_parse = _parser.push(chunk, complete)
	return _after_parse()

func set_response(full_text: String, complete: bool = true) -> Dictionary:
	var msg := OpenUIMessage.parse_message(full_text, not complete)
	_last_parse = _parser.set_text(msg["content"], complete)
	return _after_parse()

func _after_parse() -> Dictionary:
	store.initialize(_last_parse.get("stateDeclarations", {}), {})
	_run_queries(false)
	var tree = evaluate_current_tree()
	tree_updated.emit(tree)
	return {"parse": _last_parse, "tree": tree}

func _make_eval_ctx() -> Dictionary:
	var parse_ref := _last_parse
	return {
		"getState": func(name: String): return store.get_var(name),
		"resolveRef": func(name: String):
			if _query_results.has(name):
				return _query_results[name]
			for q in parse_ref.get("queryStatements", []):
				if q["statementId"] == name:
					if q.get("defaultsAST") != null:
						return OpenUIEvaluator.evaluate(q["defaultsAST"], {
							"getState": func(n: String): return store.get_var(n),
							"resolveRef": func(_n: String): return null,
						})
					return null
			for m in parse_ref.get("mutationStatements", []):
				if m["statementId"] == name:
					return _mutation_states.get(name, {"status": "idle", "data": null, "error": null})
			return null,
		"functions": library.get_runtime_functions(),
		"actions": library.get_runtime_actions(),
	}

func evaluate_current_tree():
	if _last_parse.is_empty():
		return null
	_last_runtime_errors = []
	var eval_ctx := {
		"ctx": _make_eval_ctx(),
		"schemaCtx": library.get_schema_ctx(),
		"errors": _last_runtime_errors,
	}
	var tree = OpenUIEvaluator.evaluate_root(_last_parse, eval_ctx)
	var all_errors: Array = _last_parse.get("meta", {}).get("errors", []) + _last_runtime_errors
	errors_changed.emit(all_errors)
	return tree

func get_last_parse() -> Dictionary:
	return _last_parse

func get_tool_call_log() -> Array:
	return _tool_call_log

func _record_tool_call(tool_name: String, args: Dictionary) -> void:
	var entry := {"tool": tool_name, "args": args}
	if _tool_call_log.size() > 0:
		var prev: Dictionary = _tool_call_log[_tool_call_log.size() - 1]
		if prev["tool"] == tool_name and JSON.stringify(prev["args"]) == JSON.stringify(args):
			return
	_tool_call_log.append(entry)

func _run_single_query(q: Dictionary, force: bool) -> bool:
	var sid: String = q["statementId"]
	var ctx := _make_eval_ctx()
	var tool_name_val = OpenUIEvaluator.evaluate(q["toolAST"], ctx) if q.get("toolAST") != null else null
	if typeof(tool_name_val) != TYPE_STRING:
		return false
	var tool_name: String = tool_name_val
	if not tool_provider.has(tool_name):
		return false
	var args = OpenUIEvaluator.evaluate(q["argsAST"], ctx) if q.get("argsAST") != null else {}
	if typeof(args) != TYPE_DICTIONARY:
		args = {}
	var args_key := tool_name + ":" + JSON.stringify(args)
	if not force and _query_last_args.get(sid, "") == args_key:
		return false
	_query_last_args[sid] = args_key
	_record_tool_call(tool_name, args)
	var fn: Callable = tool_provider[tool_name]
	_query_results[sid] = fn.call(args)
	return true

func _run_queries(force: bool) -> void:
	for q in _last_parse.get("queryStatements", []):
		_run_single_query(q, force)

func set_field_value(field_name: String, value, component_type: String = "input", form_name = null, binding_target: String = "") -> void:
	var entry := {"value": value, "componentType": component_type}
	if form_name != null and not str(form_name).is_empty():
		var fn_str: String = str(form_name)
		if not _form_state.has(fn_str):
			_form_state[fn_str] = {}
		_form_state[fn_str][field_name] = entry
	else:
		_page_fields[field_name] = entry
	if not binding_target.is_empty():
		store.set_var(binding_target, value)
		_run_queries(false)
		tree_updated.emit(evaluate_current_tree())

func get_form_state_snapshot(form_name = null) -> Dictionary:
	var snap: Dictionary = store.get_snapshot()
	for k in _page_fields.keys():
		snap[k] = _page_fields[k]
	for fn_key in _form_state.keys():
		snap[fn_key] = _form_state[fn_key].duplicate(true)
	if form_name != null and not str(form_name).is_empty() and _form_state.has(str(form_name)):
		return snap
	return snap

func trigger_action(label: String, action_plan, form_name = null) -> Array:
	var emitted: Array = []
	if action_plan == null:
		var ev := {
			"type": "continue_conversation",
			"humanFriendlyMessage": label,
			"params": {},
			"formState": get_form_state_snapshot(form_name),
			"formName": form_name,
		}
		emitted.append(ev)
		action_event.emit(ev)
		return emitted

	var steps: Array = []
	if typeof(action_plan) == TYPE_DICTIONARY and action_plan.has("steps"):
		steps = action_plan["steps"]
	elif typeof(action_plan) == TYPE_DICTIONARY and action_plan.has("type"):
		steps = [action_plan]

	var state_dirty: bool = false
	for step in steps:
		if typeof(step) != TYPE_DICTIONARY:
			continue
		var stype: String = step.get("type", "")
		match stype:
			"set":
				var ctx := _make_eval_ctx()
				var val = OpenUIEvaluator.evaluate(step["valueAST"], ctx)
				store.set_var(step["target"], val)
				state_dirty = true
				_run_queries(false)
			"reset":
				var decls: Dictionary = _last_parse.get("stateDeclarations", {})
				for target in step.get("targets", []):
					store.set_var(target, decls.get(target, null), true)
				state_dirty = true
				_run_queries(false)
			"run":
				var sid: String = step["statementId"]
				var ref_type: String = step.get("refType", "query")
				if ref_type == "query":
					for q in _last_parse.get("queryStatements", []):
						if q["statementId"] == sid:
							_run_single_query(q, true)
							state_dirty = true
				else:
					var ok := _run_mutation(sid)
					state_dirty = true
					if not ok:
						break
			"continue_conversation":
				var params: Dictionary = {}
				if step.has("context") and step["context"] != null:
					params["context"] = step["context"]
				var ev := {
					"type": "continue_conversation",
					"humanFriendlyMessage": step.get("message", label),
					"params": params,
					"formState": get_form_state_snapshot(form_name),
					"formName": form_name,
				}
				emitted.append(ev)
				action_event.emit(ev)
			"open_url":
				var ev := {
					"type": "open_url",
					"humanFriendlyMessage": "",
					"params": {"url": step.get("url", "")},
					"formState": get_form_state_snapshot(form_name),
					"formName": form_name,
				}
				emitted.append(ev)
				action_event.emit(ev)
			"custom_action":
				var ev := {
					"type": step["name"],
					"humanFriendlyMessage": "",
					"params": step.get("params", {}),
					"formState": get_form_state_snapshot(form_name),
					"formName": form_name,
				}
				emitted.append(ev)
				action_event.emit(ev)

	if state_dirty:
		tree_updated.emit(evaluate_current_tree())
	return emitted

func _run_mutation(sid: String) -> bool:
	var mut = null
	for m in _last_parse.get("mutationStatements", []):
		if m["statementId"] == sid:
			mut = m
			break
	if mut == null:
		return false
	var ctx := _make_eval_ctx()
	var tool_name_val = OpenUIEvaluator.evaluate(mut["toolAST"], ctx) if mut.get("toolAST") != null else null
	if typeof(tool_name_val) != TYPE_STRING or not tool_provider.has(tool_name_val):
		_mutation_states[sid] = {"status": "error", "data": null, "error": "Tool not found: %s" % str(tool_name_val)}
		return false
	var args = OpenUIEvaluator.evaluate(mut["argsAST"], ctx) if mut.get("argsAST") != null else {}
	if typeof(args) != TYPE_DICTIONARY:
		args = {}
	_record_tool_call(tool_name_val, args)
	var result = tool_provider[tool_name_val].call(args)
	if typeof(result) == TYPE_DICTIONARY and result.get("__error", false):
		_mutation_states[sid] = {"status": "error", "data": null, "error": str(result.get("message", "Mutation failed"))}
		return false
	_mutation_states[sid] = {"status": "success", "data": result, "error": null}
	return true
