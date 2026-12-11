class_name OpenUIMaterialize
extends RefCounted

static func contains_dynamic_value(v) -> bool:
	if v == null:
		return false
	var tv := typeof(v)
	if tv == TYPE_ARRAY:
		for item in v:
			if contains_dynamic_value(item):
				return true
		return false
	if tv != TYPE_DICTIONARY:
		return false
	if OpenUIExpressions.is_ast_node(v):
		return true
	if OpenUIValidation.is_element_node(v):
		if v.has("hasDynamicProps"):
			return bool(v["hasDynamicProps"])
		for pv in v["props"].values():
			if contains_dynamic_value(pv):
				return true
		return false
	if v.has("steps") and typeof(v["steps"]) == TYPE_ARRAY:
		return true
	for pv in v.values():
		if contains_dynamic_value(pv):
			return true
	return false

static func with_statement_id(el: Dictionary, id: String) -> Dictionary:
	if not el.has("statementId") or el["statementId"] == null or el["statementId"] == id:
		el["statementId"] = id
		return el
	var copy := el.duplicate()
	copy["statementId"] = id
	return copy

static func _get_call_defs(cat) -> Dictionary:
	if cat != null and cat.has("callDefs"):
		return cat["callDefs"]
	return OpenUIBuiltins.get_builtin_call_defs()

static func is_runtime_call(name: String, ctx: Dictionary) -> bool:
	return _get_call_defs(ctx.get("cat", null)).has(name) or OpenUIBuiltins.is_reserved_call(name)

static func name_args(args: Array, params: Array) -> Dictionary:
	var named: Dictionary = {}
	var limit: int = mini(params.size(), args.size())
	for i in range(limit):
		named[params[i]["name"]] = args[i]
	return named

static func map_call_args(name: String, args: Array, def: Dictionary, ctx: Dictionary):
	var params: Array = def["params"]
	if args.size() > params.size():
		OpenUIValidation.push_validation_issue(ctx, name, "", {
			"code": "excess-args",
			"declared": params.size(),
			"got": args.size(),
		})
	var mapped := name_args(args, params)
	var invalid: bool = false
	var errors_before: int = ctx["errors"].size()
	for p in params:
		var pname: String = p["name"]
		var has_arg: bool = mapped.has(pname)
		var lit: Dictionary = OpenUIExpressions.literal_value(mapped[pname]) if has_arg else {"ok": true, "v": null}
		if not lit["ok"]:
			continue
		if lit["v"] == null:
			if not p.get("required", false) or not OpenUIValidation.is_undefined(p.get("defaultValue", OpenUIValidation.UNDEFINED_MARKER)):
				continue
			OpenUIValidation.push_validation_issue(ctx, name, "/" + pname, {
				"code": "null-required" if has_arg else "missing-required",
			})
			invalid = true
			continue
		var next = OpenUIValidation.validate_schema_value(lit["v"], p.get("schema", null), name, "/" + pname, ctx)
		if OpenUIValidation.is_invalid(next):
			next = OpenUIValidation.resolve_invalid_value(p.get("required", false), p.get("defaultValue", OpenUIValidation.UNDEFINED_MARKER))
		if OpenUIValidation.is_invalid(next):
			invalid = true
		elif OpenUIValidation.is_undefined(next):
			mapped.erase(pname)
		elif typeof(next) != typeof(lit["v"]) or next != lit["v"]:
			mapped[pname] = OpenUIExpressions.to_literal_ast(next)

	if def.get("kind") == "action" and ctx["errors"].size() > errors_before:
		invalid = true
	return null if invalid else mapped

static func _materialize_call(node: Dictionary, ctx: Dictionary, materialize_arg: Callable) -> Dictionary:
	var args: Array = []
	for a in node["args"]:
		args.append(materialize_arg.call(a))
	var defs := _get_call_defs(ctx.get("cat", null))
	var def = defs.get(node["name"], null)
	if def == null or def.get("lazy", false):
		var c := node.duplicate()
		c["args"] = args
		return c
	var mapped = name_args(args, def["params"]) if def.get("builtin", false) else map_call_args(node["name"], args, def, ctx)
	if mapped != null:
		var c := node.duplicate()
		c["args"] = args
		c["mappedProps"] = mapped
		return c
	if def.get("kind") == "action":
		return {"k": "Comp", "name": "Action", "args": [{"k": "Arr", "els": []}]}
	return {"k": "Null"}

static func _materialize_lazy_builtin(node: Dictionary, ctx: Dictionary, scoped_refs: Dictionary):
	var defs := _get_call_defs(ctx.get("cat", null))
	var def = defs.get(node["name"], null)
	if def == null or def.get("kind") != "function" or not def.get("lazy", false) or node["args"].size() < 3:
		return null
	var var_arg: Dictionary = node["args"][1]
	var var_name: String = ""
	if var_arg.get("k") == "Ref":
		var_name = var_arg["n"]
	elif var_arg.get("k") == "Str":
		var_name = var_arg["v"]
	else:
		return null

	var next_scoped := scoped_refs.duplicate()
	next_scoped[var_name] = true
	var recursed_args: Array = []
	for i in range(node["args"].size()):
		if i == 1:
			recursed_args.append(node["args"][i])
		else:
			recursed_args.append(_materialize_expr_internal(node["args"][i], ctx, next_scoped))
	var c := node.duplicate()
	c["args"] = recursed_args
	return c

static func _resolve_ref(name: String, ctx: Dictionary, mode: String):
	var visited: Dictionary = ctx["visited"]
	var syms: Dictionary = ctx["syms"]
	if visited.has(name) or not syms.has(name):
		ctx["unres"].append(name)
		return {"k": "Ph", "n": name} if mode == "expr" else null

	var target: Dictionary = syms[name]
	if ctx.has("unreached") and ctx["unreached"] != null:
		ctx["unreached"].erase(name)

	if target.get("k") == "Comp" and OpenUIBuiltins.is_reserved_call(target["name"]):
		var ref_type: String = "mutation" if target["name"] == "Mutation" else "query"
		return {"k": "RuntimeRef", "n": name, "refType": ref_type}

	var memo: Dictionary = ctx["memo"]
	var key: String = mode + ":" + name
	if memo.has(key):
		return memo[key]

	visited[name] = true
	var prev_stmt = ctx.get("currentStatementId", null)
	ctx["currentStatementId"] = name
	var unres_before: int = ctx["unres"].size()
	var value = materialize_value(target, ctx) if mode == "value" else materialize_expr(target, ctx)
	if mode == "value" and OpenUIValidation.is_element_node(value):
		value = with_statement_id(value, name)
	if ctx["unres"].size() == unres_before:
		memo[key] = value
	ctx["currentStatementId"] = prev_stmt
	visited.erase(name)
	return value

static func _materialize_expr_internal(node: Dictionary, ctx: Dictionary, scoped_refs: Dictionary) -> Dictionary:
	match node.get("k", ""):
		"Ref":
			if scoped_refs.has(node["n"]):
				return node
			return _resolve_ref(node["n"], ctx, "expr")
		"Ph":
			return node
		"Comp":
			var cname: String = node["name"]
			if node.get("fn", false) and not is_runtime_call(cname, ctx):
				OpenUIValidation.push_validation_issue(ctx, cname, "", {"code": "unknown-function"})
				return {"k": "Null"}
			var lazy = _materialize_lazy_builtin(node, ctx, scoped_refs)
			if lazy != null:
				return lazy
			if is_runtime_call(cname, ctx):
				return _materialize_call(node, ctx, func(a): return _materialize_expr_internal(a, ctx, scoped_refs))
			var r_args: Array = []
			for a in node["args"]:
				r_args.append(_materialize_expr_internal(a, ctx, scoped_refs))
			var comp_map: Dictionary = ctx["cat"]["components"] if ctx.get("cat") != null else {}
			if comp_map.has(cname):
				var def: Dictionary = comp_map[cname]
				var mapped: Dictionary = {}
				var params: Array = def["params"]
				for i in range(mini(params.size(), r_args.size())):
					mapped[params[i]["name"]] = r_args[i]
				var c := node.duplicate()
				c["args"] = r_args
				c["mappedProps"] = mapped
				return c
			OpenUIValidation.push_validation_issue(ctx, cname, "", {"code": "unknown-component"})
			var c2 := node.duplicate()
			c2["args"] = r_args
			return c2
		"Arr":
			var els: Array = []
			for e in node["els"]:
				els.append(_materialize_expr_internal(e, ctx, scoped_refs))
			return {"k": "Arr", "els": els}
		"Obj":
			var entries: Array = []
			for pair in node["entries"]:
				entries.append([pair[0], _materialize_expr_internal(pair[1], ctx, scoped_refs)])
			return {"k": "Obj", "entries": entries}
		"BinOp":
			return {
				"k": "BinOp",
				"op": node["op"],
				"left": _materialize_expr_internal(node["left"], ctx, scoped_refs),
				"right": _materialize_expr_internal(node["right"], ctx, scoped_refs),
			}
		"UnaryOp":
			return {
				"k": "UnaryOp",
				"op": node["op"],
				"operand": _materialize_expr_internal(node["operand"], ctx, scoped_refs),
			}
		"Ternary":
			return {
				"k": "Ternary",
				"cond": _materialize_expr_internal(node["cond"], ctx, scoped_refs),
				"then": _materialize_expr_internal(node["then"], ctx, scoped_refs),
				"else": _materialize_expr_internal(node["else"], ctx, scoped_refs),
			}
		"Member":
			return {
				"k": "Member",
				"obj": _materialize_expr_internal(node["obj"], ctx, scoped_refs),
				"field": node["field"],
			}
		"Index":
			return {
				"k": "Index",
				"obj": _materialize_expr_internal(node["obj"], ctx, scoped_refs),
				"index": _materialize_expr_internal(node["index"], ctx, scoped_refs),
			}
		"Assign":
			return {
				"k": "Assign",
				"target": node["target"],
				"value": _materialize_expr_internal(node["value"], ctx, scoped_refs),
			}
		_:
			return node

static func materialize_expr(node: Dictionary, ctx: Dictionary) -> Dictionary:
	return _materialize_expr_internal(node, ctx, {})

static func materialize_value(node: Dictionary, ctx: Dictionary):
	match node.get("k", ""):
		"Ref":
			return _resolve_ref(node["n"], ctx, "value")
		"Str", "Num", "Bool":
			return node["v"]
		"Null", "Ph":
			return null
		"Arr":
			var items: Array = []
			for e in node["els"]:
				if e.get("k") == "Ph":
					continue
				var val = materialize_value(e, ctx)
				if val == null and (e.get("k") == "Comp" or e.get("k") == "Ref"):
					continue
				items.append(val)
			return items
		"Obj":
			var o: Dictionary = {}
			for pair in node["entries"]:
				o[pair[0]] = materialize_value(pair[1], ctx)
			return o
		"Comp":
			var cname: String = node["name"]
			var args: Array = node["args"]
			if node.get("fn", false) and not is_runtime_call(cname, ctx):
				OpenUIValidation.push_validation_issue(ctx, cname, "", {"code": "unknown-function"})
				return null
			if OpenUIBuiltins.is_reserved_call(cname):
				OpenUIValidation.push_validation_issue(ctx, cname, "", {"code": "inline-reserved"})
				return null
			if is_runtime_call(cname, ctx):
				var lazy = _materialize_lazy_builtin(node, ctx, {})
				if lazy != null:
					return lazy
				return _materialize_call(node, ctx, func(a): return materialize_expr(a, ctx))

			var comp_map: Dictionary = ctx["cat"]["components"] if ctx.get("cat") != null else {}
			if not comp_map.has(cname):
				OpenUIValidation.push_validation_issue(ctx, cname, "", {"code": "unknown-component"})
				return null

			var def: Dictionary = comp_map[cname]
			var params: Array = def["params"]
			var props: Dictionary = {}
			var drop_component: bool = false

			for i in range(mini(params.size(), args.size())):
				var param: Dictionary = params[i]
				var pname: String = param["name"]
				var val = materialize_value(args[i], ctx)
				props[pname] = val
				if not param.has("schema") or param["schema"] == null:
					continue
				var next = OpenUIValidation.validate_schema_value(val, param["schema"], cname, "/" + pname, ctx)
				if OpenUIValidation.is_invalid(next):
					next = OpenUIValidation.resolve_invalid_value(param.get("required", false), param.get("defaultValue", OpenUIValidation.UNDEFINED_MARKER))
					if OpenUIValidation.is_invalid(next):
						drop_component = true
					elif OpenUIValidation.is_undefined(next):
						props.erase(pname)
				if not OpenUIValidation.is_invalid(next) and not OpenUIValidation.is_undefined(next):
					props[pname] = next

			if args.size() > params.size():
				OpenUIValidation.push_validation_issue(ctx, cname, "", {
					"code": "excess-args",
					"declared": params.size(),
					"got": args.size(),
				})

			var still_invalid: Array = []
			for p in params:
				var pname: String = p["name"]
				if p.get("required", false) and ((not props.has(pname)) or props[pname] == null):
					var dv = p.get("defaultValue", OpenUIValidation.UNDEFINED_MARKER)
					if not OpenUIValidation.is_undefined(dv):
						props[pname] = dv
					else:
						still_invalid.append(p)
			if still_invalid.size() > 0:
				for p in still_invalid:
					var pname: String = p["name"]
					OpenUIValidation.push_validation_issue(ctx, cname, "/" + pname, {
						"code": "null-required" if props.has(pname) else "missing-required",
					})
				return null

			if drop_component:
				return null

			var dyn: bool = false
			for pv in props.values():
				if contains_dynamic_value(pv):
					dyn = true
					break

			var el: Dictionary = {
				"type": "element",
				"typeName": cname,
				"props": props,
				"partial": ctx.get("partial", false),
				"hasDynamicProps": dyn,
			}
			if node.has("componentId"):
				el["componentId"] = node["componentId"]
			return el
		_:
			if OpenUIExpressions.is_runtime_expr(node):
				return materialize_expr(node, ctx)
			return node
