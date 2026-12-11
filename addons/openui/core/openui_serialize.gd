class_name OpenUISerialize
extends RefCounted

const PRECEDENCE := {
	"||": 2, "&&": 3, "==": 4, "!=": 4,
	">": 5, "<": 5, ">=": 5, "<=": 5,
	"+": 6, "-": 6, "*": 7, "/": 7, "%": 7,
}

static func _is_ident(s: String) -> bool:
	var re := RegEx.new()
	re.compile("^[A-Za-z_$][\\w$]*$")
	return re.search(s) != null

static func _operand(node: Dictionary, min_prec: int, calls: Dictionary) -> String:
	var inner := serialize_ast_node(node, calls)
	var k: String = node.get("k", "")
	var prec: int = 10
	if k == "Ternary":
		prec = 1
	elif k == "BinOp":
		prec = PRECEDENCE.get(node["op"], 0)
	elif k == "UnaryOp":
		prec = 8
	elif k == "Member" or k == "Index":
		prec = 9
	elif k == "Assign":
		prec = 0
	return ("(" + inner + ")") if prec < min_prec else inner

static func serialize_ast_node(node: Dictionary, calls: Dictionary) -> String:
	match node.get("k", ""):
		"Str": return JSON.stringify(node["v"])
		"Num": return OpenUIBuiltins.js_string(node["v"])
		"Bool": return "true" if node["v"] else "false"
		"Null": return "null"
		"Ph", "StateRef", "RuntimeRef", "Ref": return str(node["n"])
		"Arr":
			var parts: PackedStringArray = PackedStringArray()
			for el in node["els"]:
				parts.append(serialize_ast_node(el, calls))
			return "[" + ", ".join(parts) + "]"
		"Obj":
			var parts: PackedStringArray = PackedStringArray()
			for pair in node["entries"]:
				var k: String = str(pair[0])
				var ks: String = k if _is_ident(k) else JSON.stringify(k)
				parts.append(ks + ": " + serialize_ast_node(pair[1], calls))
			return "{" + ", ".join(parts) + "}"
		"BinOp":
			var prec: int = PRECEDENCE.get(node["op"], 0)
			return "%s %s %s" % [_operand(node["left"], prec, calls), node["op"], _operand(node["right"], prec + 1, calls)]
		"UnaryOp":
			return node["op"] + _operand(node["operand"], 8, calls)
		"Ternary":
			return "%s ? %s : %s" % [_operand(node["cond"], 2, calls), _operand(node["then"], 2, calls), _operand(node["else"], 2, calls)]
		"Member":
			return _operand(node["obj"], 9, calls) + "." + str(node["field"])
		"Index":
			return "%s[%s]" % [_operand(node["obj"], 9, calls), serialize_ast_node(node["index"], calls)]
		"Assign":
			return "%s = %s" % [node["target"], serialize_ast_node(node["value"], calls)]
		"Comp":
			var args: PackedStringArray = PackedStringArray()
			for a in node["args"]:
				args.append(serialize_ast_node(a, calls))
			var cname: String = node["name"]
			if calls.has(cname) and cname != "Action":
				return "@%s(%s)" % [cname, ", ".join(args)]
			return "%s(%s)" % [cname, ", ".join(args)]
		_:
			return "null"

static func _serialize_action_step(step: Dictionary, calls: Dictionary, action_params: Dictionary) -> String:
	match step.get("type", ""):
		"continue_conversation":
			if step.has("context") and step["context"] != null:
				return "@ToAssistant(%s, %s)" % [JSON.stringify(step.get("message", "")), _serialize_value(step["context"], calls, action_params, {}, [])]
			return "@ToAssistant(%s)" % JSON.stringify(step.get("message", ""))
		"open_url":
			return "@OpenUrl(%s)" % JSON.stringify(step.get("url", ""))
		"set":
			return "@Set(%s, %s)" % [step["target"], serialize_ast_node(step["valueAST"], calls)]
		"reset":
			return "@Reset(%s)" % ", ".join(PackedStringArray(step.get("targets", [])))
		"run":
			return "@Run(%s)" % step["statementId"]
		"custom_action":
			var cname: String = step["name"]
			var params: Dictionary = step.get("params", {})
			var keys: Array = action_params.get(cname, params.keys())
			var args: PackedStringArray = PackedStringArray()
			for k in keys:
				args.append(_serialize_value(params.get(k, null), calls, action_params, {}, []))
			return "@%s(%s)" % [cname, ", ".join(args)]
		_:
			return "null"

static func _serialize_value(val, calls: Dictionary, action_params: Dictionary, comp_params: Dictionary, stmts: Array) -> String:
	if val == null:
		return "null"
	match typeof(val):
		TYPE_BOOL: return "true" if val else "false"
		TYPE_INT, TYPE_FLOAT: return OpenUIBuiltins.js_string(val)
		TYPE_STRING: return JSON.stringify(val)
		TYPE_ARRAY:
			var parts: PackedStringArray = PackedStringArray()
			for item in val:
				parts.append(_serialize_value(item, calls, action_params, comp_params, stmts))
			return "[" + ", ".join(parts) + "]"
		TYPE_DICTIONARY:
			if OpenUIExpressions.is_ast_node(val):
				return serialize_ast_node(val, calls)
			if OpenUIEvaluator.is_reactive_assign(val):
				return str(val["target"])
			if OpenUIEvaluator.is_action_plan(val):
				var steps: Array = val["steps"]
				if steps.size() == 1:
					return _serialize_action_step(steps[0], calls, action_params)
				var sparts: PackedStringArray = PackedStringArray()
				for s in steps:
					sparts.append(_serialize_action_step(s, calls, action_params))
				return "Action([%s])" % ", ".join(sparts)
			if OpenUIValidation.is_element_node(val):
				return _serialize_element(val, calls, action_params, comp_params, stmts)
			var oparts: PackedStringArray = PackedStringArray()
			for k in val.keys():
				var ks: String = str(k) if _is_ident(str(k)) else JSON.stringify(str(k))
				oparts.append(ks + ": " + _serialize_value(val[k], calls, action_params, comp_params, stmts))
			return "{" + ", ".join(oparts) + "}"
		_:
			return "null"

static func _serialize_element(el: Dictionary, calls: Dictionary, action_params: Dictionary, comp_params: Dictionary, stmts: Array) -> String:
	var tname: String = el["typeName"]
	var props: Dictionary = el.get("props", {})
	var keys: Array = comp_params.get(tname, props.keys())
	var last_non_null: int = -1
	for i in range(keys.size()):
		var k: String = keys[i]
		if props.has(k) and props[k] != null:
			last_non_null = i
	var args: PackedStringArray = PackedStringArray()
	for i in range(last_non_null + 1):
		var k: String = keys[i]
		var v = props.get(k, null)
		args.append(_serialize_value(v, calls, action_params, comp_params, stmts))
	return "%s(%s)" % [tname, ", ".join(args)]

static func json_to_openui(tree: Dictionary, schema: Dictionary) -> String:
	var cat := OpenUIParser.compile_schema(schema)
	var calls: Dictionary = cat["callDefs"]
	var comp_params: Dictionary = {}
	for cname in cat["components"].keys():
		var plist: Array = []
		for p in cat["components"][cname]["params"]:
			plist.append(p["name"])
		comp_params[cname] = plist
	var action_params: Dictionary = {}
	for aname in schema.get("actions", {}).keys():
		action_params[aname] = schema["actions"][aname].get("params", {}).get("properties", {}).keys()
	var stmts: Array = []
	var root_expr := _serialize_element(tree, calls, action_params, comp_params, stmts)
	return "root = " + root_expr
