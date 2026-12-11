class_name OpenUIParser
extends RefCounted

const T = OpenUITokens.T
const DEFAULT_ROOT_STATEMENT_ID := "root"

var _cat: Dictionary
var _root_name: String

static func create_parser(schema: Dictionary, root_name: String = "") -> OpenUIParser:
	var p := OpenUIParser.new()
	p._cat = compile_schema(schema)
	p._root_name = root_name
	return p

static func create_streaming_parser(schema: Dictionary, root_name: String = "") -> OpenUIStreamingParser:
	return OpenUIStreamingParser.new(compile_schema(schema), root_name)

func parse_text(input: String) -> Dictionary:
	return parse(input, _cat, _root_name)

static func _inline_data_refs(node, defs: Dictionary, inlining: Dictionary = {}):
	if typeof(node) == TYPE_ARRAY:
		var arr: Array = []
		for item in node:
			arr.append(_inline_data_refs(item, defs, inlining))
		return arr
	if typeof(node) != TYPE_DICTIONARY:
		return node
	if node.has("$ref") and typeof(node["$ref"]) == TYPE_STRING:
		var ref: String = node["$ref"]
		if not defs.has(ref) or inlining.has(ref):
			return node
		var next_inlining := inlining.duplicate()
		next_inlining[ref] = true
		var body = _inline_data_refs(defs[ref], defs, next_inlining)
		var merged: Dictionary = body.duplicate() if typeof(body) == TYPE_DICTIONARY else {}
		for k in node.keys():
			if k != "$ref":
				merged[k] = node[k]
		return merged
	var out: Dictionary = {}
	for k in node.keys():
		out[k] = _inline_data_refs(node[k], defs, inlining)
	return out

static func _compile_params(def: Dictionary, defs: Dictionary) -> Array:
	var properties: Dictionary = def.get("properties", {})
	var required: Array = def.get("required", [])
	var out: Array = []
	for key in properties.keys():
		var schema = _inline_data_refs(properties[key], defs) if not defs.is_empty() else properties[key]
		out.append({
			"name": str(key),
			"required": key in required,
			"defaultValue": OpenUIValidation.get_schema_default_value(schema),
			"schema": schema,
		})
	return out

static func compile_schema(schema: Dictionary) -> Dictionary:
	var comp_map: Dictionary = {}
	var has_props: bool = schema.has("properties") and typeof(schema["properties"]) == TYPE_DICTIONARY
	var prop_keys: Dictionary = schema["properties"] if has_props else {}
	var defs: Dictionary = {}
	var action_names: Dictionary = {}
	for an in OpenUIBuiltins.ACTION_DEF_NAMES:
		action_names[an] = true
	for an in schema.get("actions", {}).keys():
		action_names[an] = true

	var schema_re := RegEx.new()
	schema_re.compile("^__schema\\d+$")

	var all_defs: Dictionary = schema.get("$defs", {})
	for name in all_defs.keys():
		if schema_re.search(str(name)) != null:
			continue
		var is_data: bool = (not prop_keys.has(name)) if has_props else action_names.has(name)
		if is_data:
			defs["#/$defs/" + str(name)] = all_defs[name]

	for name in all_defs.keys():
		if schema_re.search(str(name)) != null:
			continue
		var skip: bool = (not prop_keys.has(name)) if has_props else defs.has("#/$defs/" + str(name))
		if skip:
			continue
		comp_map[str(name)] = {"params": _compile_params(all_defs[name], defs)}

	var call_defs := OpenUIBuiltins.get_builtin_call_defs()
	for fn_name in schema.get("functions", {}).keys():
		var fn_def: Dictionary = schema["functions"][fn_name]
		call_defs[str(fn_name)] = {"kind": "function", "params": _compile_params(fn_def.get("params", {}), defs)}
	for act_name in schema.get("actions", {}).keys():
		var act_def: Dictionary = schema["actions"][act_name]
		call_defs[str(act_name)] = {"kind": "action", "params": _compile_params(act_def.get("params", {}), defs)}

	return {"components": comp_map, "callDefs": call_defs}

static func empty_result(incomplete: bool = true) -> Dictionary:
	return {
		"root": null,
		"meta": {
			"incomplete": incomplete,
			"unresolved": [],
			"orphaned": [],
			"statementCount": 0,
			"errors": [],
		},
		"stateDeclarations": {},
		"queryStatements": [],
		"mutationStatements": [],
	}

static func collect_query_deps(node) -> Array:
	if not OpenUIExpressions.is_ast_node(node):
		return []
	var refs: Dictionary = {}
	OpenUIExpressions.walk_ast(node, func(cur: Dictionary):
		if cur.get("k") == "StateRef":
			refs[cur["n"]] = true
	)
	return refs.keys()

static func _collect_query_reads(nodes: Array) -> Array:
	var reads: Dictionary = {}
	for n in nodes:
		if n == null:
			continue
		OpenUIExpressions.walk_ast(n, func(cur: Dictionary):
			if cur.get("k") == "RuntimeRef" and cur.get("refType") == "query":
				reads[cur["n"]] = true
		)
	return reads.keys()

static func _find_query_cycles(queries: Array) -> Array:
	var order: Dictionary = {}
	var reads: Dictionary = {}
	for i in range(queries.size()):
		var id: String = queries[i]["statementId"]
		order[id] = i
		reads[id] = queries[i].get("waitFor", [])
	var done: Dictionary = {}
	var path: Array = []
	var cycles: Array = []
	var visit: Callable
	visit = func(id: String):
		path.append(id)
		for dep in reads.get(id, []):
			var at: int = path.find(dep)
			if at >= 0:
				var cyc: Array = path.slice(at)
				cyc.sort_custom(func(a, b): return int(order[a]) < int(order[b]))
				cycles.append(cyc)
			elif reads.has(dep) and not done.has(dep):
				visit.call(dep)
		path.pop_back()
		done[id] = true
	for q in queries:
		if not done.has(q["statementId"]):
			visit.call(q["statementId"])
	return cycles

static func _only_builtin_functions(node: Dictionary) -> bool:
	var ok_box: Array = [true]
	var builtin_defs := OpenUIBuiltins.get_builtin_call_defs()
	OpenUIExpressions.walk_ast(node, func(cur: Dictionary):
		if cur.get("k") == "Comp":
			var d = builtin_defs.get(cur["name"], null)
			if d == null or d.get("kind") != "function":
				ok_box[0] = false
	)
	return ok_box[0]

static func _state_default(value, declared: Dictionary):
	if OpenUIExpressions.is_ast_node(value):
		if _only_builtin_functions(value):
			var eval_ctx := {
				"getState": func(n: String): return declared.get(n, null),
				"resolveRef": func(_n: String): return null,
			}
			return OpenUIEvaluator.evaluate(value, eval_ctx)
		return null
	if typeof(value) == TYPE_ARRAY:
		var out: Array = []
		for item in value:
			out.append(_state_default(item, declared))
		return out
	if typeof(value) == TYPE_DICTIONARY and not OpenUIValidation.is_element_node(value):
		var out: Dictionary = {}
		for k in value.keys():
			out[k] = _state_default(value[k], declared)
		return out
	return value

static func classify_statement(raw: Dictionary, expr: Dictionary) -> Dictionary:
	if expr.get("k") == "Comp" and expr["name"] == "Query":
		return {"kind": "query", "id": raw["id"], "args": expr["args"], "expr": expr}
	if expr.get("k") == "Comp" and expr["name"] == "Mutation":
		return {"kind": "mutation", "id": raw["id"], "args": expr["args"], "expr": expr}
	if raw["id_token_type"] == T.STATE_VAR:
		return {"kind": "state", "id": raw["id"], "init": expr, "expr": expr}
	return {"kind": "value", "id": raw["id"], "expr": expr}

static func _is_component_call(node) -> bool:
	if typeof(node) != TYPE_DICTIONARY or node.get("k") != "Comp":
		return false
	if node.get("fn", false):
		return false
	var cname: String = node["name"]
	return (not OpenUIBuiltins.is_builtin(cname)) and (not OpenUIBuiltins.is_reserved_call(cname))

static func _pick_entry(stmt_order: Array, stmt_map: Dictionary, root_name: String) -> Variant:
	if stmt_map.has(DEFAULT_ROOT_STATEMENT_ID):
		return {"id": DEFAULT_ROOT_STATEMENT_ID, "fallback": false}
	if not root_name.is_empty():
		for id in stmt_order:
			var stmt: Dictionary = stmt_map[id]
			if stmt["kind"] == "value" and _is_component_call(stmt["expr"]) and stmt["expr"]["name"] == root_name:
				return {"id": id, "fallback": true}
	return null

static func _resolves_to_component_call(node, syms: Dictionary) -> bool:
	var seen: Dictionary = {}
	var cur = node
	while typeof(cur) == TYPE_DICTIONARY and cur.get("k") == "Ref" and not seen.has(cur["n"]):
		seen[cur["n"]] = true
		cur = syms.get(cur["n"], null)
	return _is_component_call(cur)

static func _contains_component(node: Dictionary) -> bool:
	var found: Array = [false]
	OpenUIExpressions.walk_ast(node, func(cur: Dictionary):
		if _is_component_call(cur):
			found[0] = true
	)
	return found[0]

static func build_result(
	stmt_order: Array,
	stmt_map: Dictionary,
	was_incomplete: bool,
	stmt_count: int,
	cat: Dictionary,
	root_name: String = "",
	partial_ref = null
) -> Dictionary:
	var entry: Variant = _pick_entry(stmt_order, stmt_map, root_name)
	var syms: Dictionary = {}
	for id in stmt_order:
		var stmt: Dictionary = stmt_map[id]
		var expr: Dictionary = stmt["init"] if stmt["kind"] == "state" else stmt["expr"]
		syms[id] = expr
		var counter := [0]
		OpenUIExpressions.walk_ast(expr, func(n: Dictionary):
			if _is_component_call(n) and not n.has("componentId"):
				if n == expr:
					n["componentId"] = id
				else:
					n["componentId"] = "%s.%d" % [id, counter[0]]
					counter[0] += 1
		)

	var unres: Array = []
	var errors: Array = []
	var unreached: Dictionary = {}
	for id in stmt_order:
		if entry != null and id == entry["id"]:
			continue
		var k: String = stmt_map[id]["kind"]
		if k == "state" or k == "query" or k == "mutation":
			continue
		unreached[id] = true

	var ctx: Dictionary = {
		"syms": syms,
		"cat": cat,
		"errors": errors,
		"unres": unres,
		"visited": {},
		"partial": was_incomplete,
		"currentStatementId": entry["id"] if entry != null else null,
		"unreached": unreached,
		"memo": {},
	}

	var root = null
	var root_expression = null
	if entry != null:
		var mat = OpenUIMaterialize.materialize_value(syms[entry["id"]], ctx)
		if OpenUIValidation.is_element_node(mat):
			root = OpenUIMaterialize.with_statement_id(mat, entry["id"])
		elif OpenUIExpressions.is_ast_node(mat) and _contains_component(mat):
			root_expression = mat

	# Extract statements
	var state_decls: Dictionary = {}
	var query_stmts: Array = []
	var mutation_stmts: Array = []

	for id in stmt_order:
		var stmt: Dictionary = stmt_map[id]
		match stmt["kind"]:
			"state":
				ctx["currentStatementId"] = id
				state_decls[id] = _state_default(OpenUIMaterialize.materialize_value(stmt["init"], ctx), state_decls)
			"query":
				ctx["currentStatementId"] = id
				var margs: Array = []
				for a in stmt["args"]:
					margs.append(OpenUIMaterialize.materialize_expr(a, ctx))
				var tool_ast = margs[0] if margs.size() > 0 else null
				var args_ast = margs[1] if margs.size() > 1 else null
				var defaults_ast = margs[2] if margs.size() > 2 else null
				var refresh_ast = margs[3] if margs.size() > 3 else null
				var deps := collect_query_deps(args_ast)
				var wait_for := _collect_query_reads([tool_ast, args_ast])
				var qd: Dictionary = {
					"statementId": id,
					"toolAST": tool_ast,
					"argsAST": args_ast,
					"defaultsAST": defaults_ast,
					"refreshAST": refresh_ast,
					"complete": true,
				}
				if deps.size() > 0:
					qd["deps"] = deps
				if wait_for.size() > 0:
					qd["waitFor"] = wait_for
				query_stmts.append(qd)
			"mutation":
				ctx["currentStatementId"] = id
				var margs: Array = []
				for a in stmt["args"]:
					margs.append(OpenUIMaterialize.materialize_expr(a, ctx))
				mutation_stmts.append({
					"statementId": id,
					"toolAST": margs[0] if margs.size() > 0 else null,
					"argsAST": margs[1] if margs.size() > 1 else null,
				})

	for cyc in _find_query_cycles(query_stmts):
		ctx["currentStatementId"] = cyc[0]
		OpenUIValidation.push_validation_issue(ctx, "Query", "", {"code": "query-cycle", "cycle": cyc})

	# Auto-declare referenced $vars
	for id in stmt_order:
		var stmt: Dictionary = stmt_map[id]
		var nodes: Array = []
		if stmt["kind"] == "state":
			nodes = [stmt["init"]]
		elif stmt["kind"] == "value":
			nodes = [stmt["expr"]]
		elif stmt["kind"] == "query" or stmt["kind"] == "mutation":
			nodes = stmt["args"]
		for n in nodes:
			for dep in collect_query_deps(n):
				if partial_ref != null and dep == partial_ref["name"] and partial_ref["stmts"].has(id):
					continue
				if not state_decls.has(dep):
					state_decls[dep] = null

	ctx["currentStatementId"] = entry["id"] if entry != null else null
	if entry == null:
		OpenUIValidation.push_validation_issue(ctx, root_name, "", {"code": "no-root", "reason": "missing"})
	elif root == null and root_expression == null and not _resolves_to_component_call(syms[entry["id"]], syms):
		OpenUIValidation.push_validation_issue(ctx, root_name, "", {"code": "no-root", "reason": "not-component"})
	elif entry["fallback"]:
		OpenUIValidation.push_validation_issue(ctx, root_name, "", {
			"code": "no-root",
			"reason": "fallback" if root != null else "missing",
		})

	var orphaned: Array = unreached.keys() if entry != null else []

	var res: Dictionary = {
		"root": root,
		"meta": {
			"incomplete": was_incomplete,
			"unresolved": unres,
			"orphaned": orphaned,
			"statementCount": stmt_count,
			"errors": errors,
		},
		"stateDeclarations": state_decls,
		"queryStatements": query_stmts,
		"mutationStatements": mutation_stmts,
	}
	if root_expression != null:
		res["rootExpression"] = root_expression
	return res

# ─── Fence & Comment Preprocessing ───────────────────────────────────────────

static func _stmt_start_re() -> RegEx:
	var re := RegEx.new()
	re.compile("^\\s*\\$?[A-Za-z_]\\w*\\s*=(?!=)")
	return re

static func _fence_line_re() -> RegEx:
	var re := RegEx.new()
	re.compile("^[ \\t]*```[ \\t]*([\\w.+-]*)[ \\t]*(.*?)[ \\t]*\\r?$")
	return re

static func _starts_program(block: String, stmt_re: RegEx) -> bool:
	var lines := block.split("\n")
	for line in lines:
		var t := line.strip_edges()
		if t.is_empty() or t.begins_with("//") or t.begins_with("#"):
			continue
		return stmt_re.search(line) != null
	return false

static func _scan_code(line: String, state: Dictionary) -> void:
	var i: int = 0
	var n: int = line.length()
	while i < n:
		var c := line[i]
		if state["open"]:
			if c == "\\":
				i += 2
				continue
			elif c == '"':
				state["open"] = false
		elif c == '"':
			state["open"] = true
		elif c == "(" or c == "[" or c == "{":
			state["depth"] += 1
		elif (c == ")" or c == "]" or c == "}") and state["depth"] > 0:
			state["depth"] -= 1
		i += 1

static func strip_fences(input: String) -> String:
	if not input.contains("```"):
		return input
	var stmt_re := _stmt_start_re()
	var fence_re := _fence_line_re()
	var eq_re := RegEx.new()
	eq_re.compile("^=(?!=)")

	var blocks: Array[String] = []
	var outside: Array[String] = []
	var has_body: bool = false
	var body: Array[String] = []
	var is_script: bool = false
	var scan := {"open": false, "depth": 0}

	for line in input.split("\n"):
		var m: RegExMatch = null if scan["open"] else fence_re.search(line)
		if m == null:
			if is_script:
				continue
			if has_body:
				body.append(line)
			else:
				outside.append(line)
			if scan["open"] or scan["depth"] > 0 or has_body or stmt_re.search(line) != null:
				_scan_code(line, scan)
			continue

		scan["depth"] = 0
		var tag: String = m.get_string(1)
		var rest: String = m.get_string(2)
		if has_body:
			if not is_script:
				blocks.append("\n".join(PackedStringArray(body)))
			has_body = false
			body = []
			is_script = false
			continue
		if rest.contains("```"):
			continue
		is_script = tag.to_lower() == "openui-js"
		has_body = true
		body = []
		if stmt_re.search(rest) != null:
			body.append(rest)
		elif not tag.is_empty() and eq_re.search(rest) != null:
			body.append(tag + " " + rest)

	if has_body and not is_script:
		blocks.append("\n".join(PackedStringArray(body)))

	for b in blocks:
		if _starts_program(b, stmt_re):
			return "\n".join(PackedStringArray(blocks))

	var has_unfenced: bool = false
	for l in outside:
		if stmt_re.search(l) != null:
			has_unfenced = true
			break
	var all_empty: bool = true
	for b in blocks:
		if not b.strip_edges().is_empty():
			all_empty = false
			break
	if has_unfenced or all_empty:
		return "\n".join(PackedStringArray(outside))
	return "\n".join(PackedStringArray(blocks))

static func strip_comments(input: String) -> String:
	var in_str: String = ""
	var out_lines: Array[String] = []
	for line in input.split("\n"):
		var cut_at: int = -1
		var i: int = 0
		var n: int = line.length()
		while i < n:
			var c := line[i]
			if not in_str.is_empty():
				if c == "\\" and i + 1 < n:
					i += 2
					continue
				if c == in_str:
					in_str = ""
				i += 1
				continue
			if c == '"' or c == "'":
				in_str = c
				i += 1
				continue
			if (c == "/" and i + 1 < n and line[i + 1] == "/") or c == "#":
				cut_at = i
				break
			i += 1
		if cut_at >= 0:
			out_lines.append(line.substr(0, cut_at).strip_edges(false, true))
		else:
			out_lines.append(line)
	return "\n".join(PackedStringArray(out_lines))

static func preprocess(input: String) -> String:
	return strip_comments(strip_fences(input.strip_edges())).strip_edges()

static func parse(input: String, cat: Dictionary, root_name: String = "") -> Dictionary:
	var trimmed := preprocess(input)
	if trimmed.is_empty():
		return empty_result()
	var closed := OpenUIStatements.auto_close(trimmed)
	var stmts := OpenUIStatements.split(OpenUILexer.tokenize(closed["text"]))
	if stmts.is_empty():
		return empty_result(closed["was_incomplete"])

	var stmt_map: Dictionary = {}
	var stmt_order: Array = []
	for s in stmts:
		var expr := OpenUIExpressions.parse_expression(s["tokens"])
		var stmt := classify_statement(s, expr)
		if not stmt_map.has(s["id"]):
			stmt_order.append(s["id"])
		stmt_map[s["id"]] = stmt
	return build_result(stmt_order, stmt_map, closed["was_incomplete"], stmt_map.size(), cat, root_name)
