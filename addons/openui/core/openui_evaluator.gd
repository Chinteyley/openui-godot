class_name OpenUIEvaluator
extends RefCounted

static func is_reactive_assign(v) -> bool:
	return typeof(v) == TYPE_DICTIONARY and v.get("__reactive") == "assign"

static func is_action_plan(v) -> bool:
	return typeof(v) == TYPE_DICTIONARY and v.has("steps") and typeof(v["steps"]) == TYPE_ARRAY

static func own_steps(plan: Dictionary) -> Dictionary:
	var steps: Array = plan.get("steps", [])
	var filtered: Array = []
	var changed: bool = false
	for s in steps:
		if typeof(s) == TYPE_DICTIONARY and s.get("type") == "custom_action" and not s.get("__own", false):
			changed = true
			continue
		filtered.append(s)
	if not changed:
		return plan
	var copy := plan.duplicate()
	copy["steps"] = filtered
	return copy

static func _flatten_plans(values: Array) -> Dictionary:
	var steps: Array = []
	for v in values:
		if is_action_plan(v):
			for s in v["steps"]:
				steps.append(s)
		elif typeof(v) == TYPE_DICTIONARY and v.has("type"):
			steps.append(v)
	return own_steps({"steps": steps})

static func _is_reactive_prop(schema_ctx, comp_name: String, prop_key: String) -> bool:
	if schema_ctx == null:
		return false
	var reactive_props: Dictionary = schema_ctx.get("reactiveProps", {})
	var comp_set = reactive_props.get(comp_name, null)
	return typeof(comp_set) == TYPE_DICTIONARY and comp_set.has(prop_key)

static func _evaluate_args(node: Dictionary, context: Dictionary, params: Array = []) -> Dictionary:
	var named: Dictionary
	if node.has("mappedProps"):
		named = node["mappedProps"]
	else:
		var use_params := params
		if use_params.is_empty():
			var bdef = OpenUIBuiltins.get_builtin_call_defs().get(node["name"], null)
			if bdef != null:
				use_params = bdef["params"]
		named = OpenUIMaterialize.name_args(node["args"], use_params)
	var out: Dictionary = {}
	for k in named.keys():
		out[k] = evaluate(named[k], context)
	return out

static func _call_args(node: Dictionary, context: Dictionary, params_schema: Dictionary) -> Dictionary:
	var props: Dictionary = params_schema.get("properties", {})
	var req: Array = params_schema.get("required", [])
	var pdefs: Array = []
	for k in props.keys():
		pdefs.append({"name": str(k), "required": false})
	var args := _evaluate_args(node, context, pdefs)
	for k in args.keys().duplicate():
		if args[k] == null and not (k in req):
			args.erase(k)
	return args

static func _check_value(value, schema, name: String, path: String, context: Dictionary, strict: bool = false):
	var mctx: Dictionary = {"errors": [], "partial": false}
	var checked = OpenUIValidation.validate_schema_value(value, schema, name, path, mctx)
	var rep = context.get("reportError", null)
	if rep is Callable:
		for e in mctx["errors"]:
			rep.call("@%s: %s" % [name, e["message"]])
	if strict and mctx["errors"].size() > 0:
		return OpenUIValidation.INVALID_MARKER
	return checked

static func _misses_required(args: Dictionary, params_schema: Dictionary) -> bool:
	var req: Array = params_schema.get("required", [])
	var props: Dictionary = params_schema.get("properties", {})
	for key in req:
		if (not args.has(key)) or args[key] == null:
			if OpenUIValidation.is_undefined(OpenUIValidation.get_schema_default_value(props.get(key, null))):
				return true
	return false

static func _call_function(name: String, def: Dictionary, node: Dictionary, context: Dictionary):
	var params_schema: Dictionary = def.get("params", {})
	var raw := _call_args(node, context, params_schema)
	if _misses_required(raw, params_schema):
		return null
	var args = _check_value(raw, params_schema, name, "", context, false)
	if OpenUIValidation.is_invalid(args):
		return null
	var fn = def.get("fn", null)
	if not (fn is Callable):
		return null
	var res = fn.call(args)
	var ret_schema = def.get("returns", null)
	if ret_schema == null:
		return res
	var checked = _check_value(res, ret_schema, name, "/returns", context, false)
	if OpenUIValidation.is_invalid(checked):
		return null
	return checked

static func _evaluate_lazy_step(name: String, args: Array):
	match name:
		"Run":
			if args.is_empty():
				return null
			var ref_node: Dictionary = args[0]
			if ref_node.get("k") != "RuntimeRef":
				return null
			return {"type": "run", "statementId": ref_node["n"], "refType": ref_node["refType"]}
		"Set":
			if args.size() < 2 or args[0].get("k") != "StateRef":
				return null
			return {"type": "set", "target": args[0]["n"], "valueAST": args[1]}
		"Reset":
			var targets: Array = []
			for a in args:
				if typeof(a) == TYPE_DICTIONARY and a.get("k") == "StateRef":
					targets.append(a["n"])
			if targets.is_empty():
				return null
			return {"type": "reset", "targets": targets}
		_:
			return null

static func _evaluate_action_call(node: Dictionary, context: Dictionary) -> Dictionary:
	var name: String = node["name"]
	var args: Array = node["args"]
	if name == "Action":
		var list = evaluate(args[0], context) if args.size() > 0 else []
		return _flatten_plans(list if typeof(list) == TYPE_ARRAY else [])
	var step = null
	if name == "ToAssistant":
		var ea := _evaluate_args(node, context)
		var msg := "" if ea.get("message", null) == null else OpenUIBuiltins.js_string(ea["message"])
		step = {"type": "continue_conversation", "message": msg}
		if ea.has("context") and ea["context"] != null:
			step["context"] = ea["context"]
	elif name == "OpenUrl":
		var ea := _evaluate_args(node, context)
		var url := "" if ea.get("url", null) == null else OpenUIBuiltins.js_string(ea["url"])
		step = {"type": "open_url", "url": url}
	else:
		step = _evaluate_lazy_step(name, args)
	return {"steps": [step] if step != null else []}

static func substitute_ref(node: Dictionary, var_name: String, value) -> Dictionary:
	match node.get("k", ""):
		"Ref":
			if node["n"] == var_name:
				return OpenUIExpressions.to_literal_ast(value)
			return node
		"Member":
			if OpenUIExpressions.is_ast_node(node["obj"]):
				var sub_obj := substitute_ref(node["obj"], var_name, value)
				if sub_obj.get("k") == "Obj":
					for pair in sub_obj["entries"]:
						if pair[0] == node["field"]:
							return pair[1]
				return {"k": "Member", "obj": sub_obj, "field": node["field"]}
			return node
		"Index":
			return {
				"k": "Index",
				"obj": substitute_ref(node["obj"], var_name, value) if OpenUIExpressions.is_ast_node(node["obj"]) else node["obj"],
				"index": substitute_ref(node["index"], var_name, value) if OpenUIExpressions.is_ast_node(node["index"]) else node["index"],
			}
		"BinOp":
			return {
				"k": "BinOp",
				"op": node["op"],
				"left": substitute_ref(node["left"], var_name, value),
				"right": substitute_ref(node["right"], var_name, value),
			}
		"UnaryOp":
			return {
				"k": "UnaryOp",
				"op": node["op"],
				"operand": substitute_ref(node["operand"], var_name, value),
			}
		"Ternary":
			return {
				"k": "Ternary",
				"cond": substitute_ref(node["cond"], var_name, value),
				"then": substitute_ref(node["then"], var_name, value),
				"else": substitute_ref(node["else"], var_name, value),
			}
		"Arr":
			var els: Array = []
			for e in node["els"]:
				els.append(substitute_ref(e, var_name, value))
			return {"k": "Arr", "els": els}
		"Obj":
			var entries: Array = []
			for pair in node["entries"]:
				entries.append([pair[0], substitute_ref(pair[1], var_name, value)])
			return {"k": "Obj", "entries": entries}
		"Comp":
			var c := node.duplicate()
			var args: Array = []
			for a in node["args"]:
				args.append(substitute_ref(a, var_name, value))
			c["args"] = args
			if node.has("mappedProps"):
				var mp: Dictionary = {}
				for k in node["mappedProps"].keys():
					mp[k] = substitute_ref(node["mappedProps"][k], var_name, value)
				c["mappedProps"] = mp
			return c
		"Assign":
			return {"k": "Assign", "target": node["target"], "value": substitute_ref(node["value"], var_name, value)}
		_:
			return node

static func _evaluate_lazy_builtin(name: String, args: Array, context: Dictionary, schema_ctx):
	if name == "Each":
		if args.size() < 3:
			return []
		var arr = evaluate(args[0], context)
		if typeof(arr) != TYPE_ARRAY:
			return []
		var var_arg: Dictionary = args[1]
		var var_name: String = ""
		if var_arg.get("k") == "Ref":
			var_name = var_arg["n"]
		elif var_arg.get("k") == "Str":
			var_name = var_arg["v"]
		else:
			return []
		var template: Dictionary = args[2]
		var out: Array = []
		for item in arr:
			var sub_tpl := substitute_ref(template, var_name, item)
			var base_resolve: Callable = context["resolveRef"]
			var item_ctx := context.duplicate()
			item_ctx["resolveRef"] = func(n: String):
				if n == var_name:
					return item
				return base_resolve.call(n)
			out.append(evaluate(sub_tpl, item_ctx, schema_ctx))
		return out
	return null

static func evaluate(node: Dictionary, context: Dictionary, schema_ctx = null):
	match node.get("k", ""):
		"Str", "Num", "Bool":
			return node["v"]
		"Null", "Ph":
			return null
		"StateRef":
			var extra: Dictionary = context.get("extraScope", {})
			if extra.has(node["n"]):
				return extra[node["n"]]
			return context["getState"].call(node["n"])
		"Ref", "RuntimeRef":
			return context["resolveRef"].call(node["n"])
		"Arr":
			var out: Array = []
			for el in node["els"]:
				out.append(evaluate(el, context))
			return out
		"Obj":
			var out: Dictionary = {}
			for pair in node["entries"]:
				out[pair[0]] = evaluate(pair[1], context)
			return out
		"Comp":
			var cname: String = node["name"]
			if OpenUIBuiltins.is_builtin_function(cname):
				if cname == "Each":
					return _evaluate_lazy_builtin(cname, node["args"], context, schema_ctx)
				return OpenUIBuiltins.call_builtin(cname, _evaluate_args(node, context))
			if OpenUIBuiltins.is_step(cname):
				return _evaluate_action_call(node, context)
			var fns: Dictionary = context.get("functions", {})
			if fns.has(cname):
				return _call_function(cname, fns[cname], node, context)
			var acts: Dictionary = context.get("actions", {})
			if acts.has(cname):
				var def: Dictionary = acts[cname]
				var params_schema: Dictionary = def.get("params", {})
				var args := _call_args(node, context, params_schema)
				if _misses_required(args, params_schema):
					return {"steps": []}
				var checked = _check_value(args, params_schema, cname, "", context, true)
				if OpenUIValidation.is_invalid(checked):
					return {"steps": []}
				return {"steps": [{"type": "custom_action", "name": cname, "params": checked, "__own": true}]}
			if node.has("mappedProps"):
				var props: Dictionary = {}
				for k in node["mappedProps"].keys():
					var val: Dictionary = node["mappedProps"][k]
					var is_react := _is_reactive_prop(schema_ctx, cname, k)
					if val.get("k") == "StateRef" and is_react:
						props[k] = {"__reactive": "assign", "target": val["n"], "expr": {"k": "StateRef", "n": "$value"}}
					elif val.get("k") == "StateRef":
						props[k] = context["getState"].call(val["n"]) if schema_ctx != null else val
					else:
						props[k] = evaluate(val, context, schema_ctx)
				var res: Dictionary = {
					"type": "element",
					"typeName": cname,
					"props": props,
					"partial": false,
					"hasDynamicProps": true,
				}
				if node.has("componentId"):
					res["componentId"] = node["componentId"]
				if schema_ctx != null:
					for k in props.keys():
						var pv = props[k]
						if OpenUIValidation.is_element_node(pv):
							props[k] = _evaluate_element_inline(pv, context, schema_ctx)
						elif typeof(pv) == TYPE_ARRAY:
							var arr_p: Array = []
							for it in pv:
								arr_p.append(_evaluate_element_inline(it, context, schema_ctx) if OpenUIValidation.is_element_node(it) else it)
							props[k] = arr_p
				return res
			return null
		"BinOp":
			var op: String = node["op"]
			if op == "&&":
				var lv = evaluate(node["left"], context)
				return evaluate(node["right"], context) if OpenUIBuiltins.is_truthy(lv) else lv
			if op == "||":
				var lv = evaluate(node["left"], context)
				return lv if OpenUIBuiltins.is_truthy(lv) else evaluate(node["right"], context)
			var left = evaluate(node["left"], context)
			var right = evaluate(node["right"], context)
			match op:
				"+":
					if typeof(left) == TYPE_STRING or typeof(right) == TYPE_STRING:
						return OpenUIBuiltins.js_string(left) + OpenUIBuiltins.js_string(right)
					return OpenUIBuiltins.to_number(left) + OpenUIBuiltins.to_number(right)
				"-":
					return OpenUIBuiltins.to_number(left) - OpenUIBuiltins.to_number(right)
				"*":
					return OpenUIBuiltins.to_number(left) * OpenUIBuiltins.to_number(right)
				"/":
					var r := OpenUIBuiltins.to_number(right)
					return 0.0 if r == 0.0 else OpenUIBuiltins.to_number(left) / r
				"%":
					var r := OpenUIBuiltins.to_number(right)
					return 0.0 if r == 0.0 else fmod(OpenUIBuiltins.to_number(left), r)
				"==":
					return OpenUIBuiltins.loose_equals(left, right)
				"!=":
					return not OpenUIBuiltins.loose_equals(left, right)
				">":
					return OpenUIBuiltins.to_number(left) > OpenUIBuiltins.to_number(right)
				"<":
					return OpenUIBuiltins.to_number(left) < OpenUIBuiltins.to_number(right)
				">=":
					return OpenUIBuiltins.to_number(left) >= OpenUIBuiltins.to_number(right)
				"<=":
					return OpenUIBuiltins.to_number(left) <= OpenUIBuiltins.to_number(right)
				_:
					return null
		"UnaryOp":
			if node["op"] == "!":
				return not OpenUIBuiltins.is_truthy(evaluate(node["operand"], context))
			if node["op"] == "-":
				return -OpenUIBuiltins.to_number(evaluate(node["operand"], context))
			return null
		"Ternary":
			var cond = evaluate(node["cond"], context)
			return evaluate(node["then"], context) if OpenUIBuiltins.is_truthy(cond) else evaluate(node["else"], context)
		"Member":
			var obj = evaluate(node["obj"], context)
			if obj == null:
				return null
			if typeof(obj) == TYPE_ARRAY:
				if node["field"] == "length":
					return float(obj.size())
				var plucked: Array = []
				var fld: String = str(node["field"])
				var is_int_fld: bool = fld.is_valid_int()
				var int_fld: int = fld.to_int() if is_int_fld else -1
				for item in obj:
					if typeof(item) == TYPE_DICTIONARY and item.has(fld):
						plucked.append(item[fld])
					elif typeof(item) == TYPE_ARRAY and is_int_fld and int_fld >= 0 and int_fld < item.size():
						plucked.append(item[int_fld])
					else:
						plucked.append(null)
				return plucked
			if typeof(obj) == TYPE_DICTIONARY:
				return obj.get(node["field"], null)
			return null
		"Index":
			var obj = evaluate(node["obj"], context)
			var idx = evaluate(node["index"], context)
			if obj == null or idx == null:
				return null
			if typeof(obj) == TYPE_ARRAY:
				var i := int(OpenUIBuiltins.to_number(idx))
				return obj[i] if (i >= 0 and i < obj.size()) else null
			if typeof(obj) == TYPE_DICTIONARY:
				return obj.get(OpenUIBuiltins.js_string(idx), null)
			return null
		"Assign":
			return {"__reactive": "assign", "target": node["target"], "expr": node["value"]}
		_:
			return null

static func _evaluate_prop_value(value, context: Dictionary, schema_ctx, is_reactive: bool, recurse_el: Callable):
	var res = _evaluate_prop_inner(value, context, schema_ctx, is_reactive, recurse_el)
	return own_steps(res) if is_action_plan(res) else res

static func _evaluate_prop_inner(value, context: Dictionary, schema_ctx, is_reactive: bool, recurse_el: Callable):
	if value == null:
		return null
	var tv := typeof(value)
	if tv != TYPE_DICTIONARY and tv != TYPE_ARRAY:
		return value
	if tv == TYPE_ARRAY:
		var out: Array = []
		for item in value:
			out.append(_evaluate_prop_value(item, context, schema_ctx, is_reactive, recurse_el))
		return out
	if is_reactive_assign(value):
		return value if is_reactive else context["getState"].call(value["target"])
	if OpenUIExpressions.is_ast_node(value):
		if value.get("k") == "StateRef" and is_reactive:
			return {"__reactive": "assign", "target": value["n"], "expr": {"k": "StateRef", "n": "$value"}}
		var evaluated = evaluate(value, context, schema_ctx)
		if OpenUIValidation.is_element_node(evaluated):
			return recurse_el.call(evaluated)
		if typeof(evaluated) == TYPE_ARRAY:
			var arr: Array = []
			for it in evaluated:
				arr.append(recurse_el.call(it) if OpenUIValidation.is_element_node(it) else it)
			return arr
		if is_reactive_assign(evaluated) and not is_reactive:
			return context["getState"].call(evaluated["target"])
		return evaluated
	if OpenUIValidation.is_element_node(value):
		return recurse_el.call(value)
	if is_action_plan(value):
		return value
	var out_d: Dictionary = {}
	for k in value.keys():
		out_d[k] = _evaluate_prop_value(value[k], context, schema_ctx, is_reactive, recurse_el)
	return out_d

static func _evaluate_element_inline(el: Dictionary, context: Dictionary, schema_ctx) -> Dictionary:
	if el.get("hasDynamicProps", true) == false:
		return el
	var evaluated: Dictionary = {}
	for k in el["props"].keys():
		var is_react := _is_reactive_prop(schema_ctx, el["typeName"], k)
		evaluated[k] = _evaluate_prop_value(el["props"][k], context, schema_ctx, is_react, func(child):
			return _evaluate_element_inline(child, context, schema_ctx)
		)
	var copy := el.duplicate()
	copy["props"] = evaluated
	return copy

static func evaluate_element_props(el: Dictionary, eval_ctx: Dictionary) -> Dictionary:
	if el.get("hasDynamicProps", true) == false:
		return el
	var schema_ctx = eval_ctx.get("schemaCtx", {})
	var evaluated: Dictionary = {}
	var key_box := [""]
	var runtime_errors = eval_ctx.get("errors", null)
	var base_ctx: Dictionary = eval_ctx["ctx"]
	var prop_ctx: Dictionary = base_ctx.duplicate()
	if runtime_errors != null:
		prop_ctx["reportError"] = func(msg: String):
			var err: Dictionary = {
				"source": "runtime",
				"code": "runtime-error",
				"component": el["typeName"],
				"message": 'Evaluating prop "%s" on %s failed: %s' % [key_box[0], el["typeName"], msg],
			}
			if el.has("statementId") and el["statementId"] != null:
				err["statementId"] = el["statementId"]
			runtime_errors.append(err)

	for k in el["props"].keys():
		key_box[0] = k
		var is_react := _is_reactive_prop(schema_ctx, el["typeName"], k)
		evaluated[k] = _evaluate_prop_value(el["props"][k], prop_ctx, schema_ctx, is_react, func(child):
			return evaluate_element_props(child, eval_ctx)
		)
	var copy := el.duplicate()
	copy["props"] = evaluated
	return copy

static func evaluate_root(parse_result: Dictionary, eval_ctx: Dictionary):
	var root = parse_result.get("root", null)
	if root != null:
		return evaluate_element_props(root, eval_ctx)
	var root_expr = parse_result.get("rootExpression", null)
	if root_expr == null:
		return null
	var value = evaluate(root_expr, eval_ctx["ctx"], eval_ctx.get("schemaCtx", {}))
	if OpenUIValidation.is_element_node(value):
		return evaluate_element_props(value, eval_ctx)
	if eval_ctx.has("errors") and eval_ctx["errors"] != null:
		eval_ctx["errors"].append({
			"source": "runtime",
			"code": "no-root",
			"statementId": "root",
			"message": "root does not evaluate to a component",
		})
	return null
