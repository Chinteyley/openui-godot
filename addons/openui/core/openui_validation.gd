class_name OpenUIValidation
extends RefCounted

const INVALID_MARKER := "__OPENUI_INVALID__"
const UNDEFINED_MARKER := "__OPENUI_UNDEFINED__"

static func is_invalid(v) -> bool:
	return typeof(v) == TYPE_STRING and v == INVALID_MARKER

static func is_undefined(v) -> bool:
	return typeof(v) == TYPE_STRING and v == UNDEFINED_MARKER

static func is_element_node(v) -> bool:
	if typeof(v) != TYPE_DICTIONARY:
		return false
	return v.get("type") == "element" and typeof(v.get("typeName")) == TYPE_STRING and typeof(v.get("props")) == TYPE_DICTIONARY and typeof(v.get("partial")) == TYPE_BOOL

static func js_type(val) -> String:
	match typeof(val):
		TYPE_NIL: return "null"
		TYPE_BOOL: return "boolean"
		TYPE_INT, TYPE_FLOAT: return "number"
		TYPE_STRING: return "string"
		TYPE_ARRAY: return "array"
		TYPE_DICTIONARY: return "object"
		_: return "object"

static func ref_name(s: Dictionary) -> String:
	var r = s.get("$ref", null)
	if typeof(r) == TYPE_STRING:
		var parts: PackedStringArray = r.split("/")
		return parts[parts.size() - 1]
	return ""

static func is_composite_schema(s: Dictionary) -> bool:
	return s.has("$ref") or s.has("anyOf") or s.has("oneOf") or s.has("allOf")

static func get_scalar_type_info(s: Dictionary) -> Dictionary:
	if s.has("enum") and typeof(s["enum"]) == TYPE_ARRAY:
		return {"enumValues": s["enum"]}
	if s.has("const"):
		return {"enumValues": [s["const"]]}
	var t = s.get("type", null)
	if typeof(t) == TYPE_STRING:
		if t == "string":
			return {"expectedType": "string"}
		if t == "number" or t == "integer":
			return {"expectedType": "number"}
		if t == "boolean":
			return {"expectedType": "boolean"}
	return {}

static func get_schema_default_value(prop):
	if typeof(prop) != TYPE_DICTIONARY:
		return UNDEFINED_MARKER
	if prop.has("default"):
		return prop["default"]
	return UNDEFINED_MARKER

static func _strict_scalar_equals(a, b) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
		return float(a) == float(b)
	if ta != tb:
		return false
	return a == b

static func check_type_mismatch(val, info: Dictionary) -> Variant:
	var actual := js_type(val)
	if info.has("enumValues"):
		if actual not in ["string", "number", "boolean"]:
			return null
		for ev in info["enumValues"]:
			if _strict_scalar_equals(val, ev):
				return null
		var ev_strs: PackedStringArray = PackedStringArray()
		for ev in info["enumValues"]:
			ev_strs.append(JSON.stringify(ev))
		return {"expected": "one of [" + ", ".join(ev_strs) + "]", "actual": JSON.stringify(val)}
	if info.has("expectedType"):
		if info["expectedType"] != actual:
			return {"expected": info["expectedType"], "actual": actual}
	return null

static func resolve_invalid_value(required: bool, default_val):
	if not is_undefined(default_val):
		return default_val
	return INVALID_MARKER if required else UNDEFINED_MARKER

static func push_validation_issue(ctx: Dictionary, component: String, path: String, issue: Dictionary) -> void:
	var code: String = issue["code"]
	var msg: String = ""
	match code:
		"type-mismatch":
			msg = 'field "%s" expects %s but got %s' % [path, str(issue.get("expected", "")), str(issue.get("actual", ""))]
		"missing-required":
			msg = 'missing required field "%s"' % path
		"null-required":
			msg = 'required field "%s" cannot be null' % path
		"unknown-component":
			msg = 'Unknown component "%s"' % component
		"inline-reserved":
			msg = '%s() must be declared as a top-level statement, not used inline' % component
		"excess-args":
			msg = '%s takes %d arg(s), got %d' % [component, int(issue.get("declared", 0)), int(issue.get("got", 0))]
		"unknown-function":
			msg = 'Unknown function "@%s"' % component
		"query-cycle":
			msg = 'Queries form a dependency cycle'
		"no-root":
			var reason: String = issue.get("reason", "missing")
			if reason == "not-component":
				msg = "root does not evaluate to a component"
			elif reason == "fallback":
				msg = "No root statement. Rendering the first statement that calls the root component %s" % component
			else:
				msg = "No root statement"

	var err: Dictionary = {
		"code": code,
		"component": component,
		"path": path,
		"message": msg,
	}
	if ctx.has("currentStatementId") and ctx["currentStatementId"] != null:
		err["statementId"] = ctx["currentStatementId"]
	if code == "no-root" and issue.get("reason", "") == "fallback":
		err["severity"] = "warning"
	ctx["errors"].append(err)

static func _validate_element_position(element: Dictionary, s: Dictionary, component: String, path: String, ctx: Dictionary) -> bool:
	if is_composite_schema(s):
		return false
	if (s.has("type") and typeof(s["type"]) == TYPE_STRING) or (s.has("enum") and typeof(s["enum"]) == TYPE_ARRAY) or s.has("const"):
		push_validation_issue(ctx, component, path, {
			"code": "type-mismatch",
			"expected": str(s["type"]) if typeof(s.get("type")) == TYPE_STRING else "a literal value",
			"actual": 'component "%s"' % str(element["typeName"]),
		})
		return true
	return false

static func _slot_ref_names(s: Dictionary) -> Array:
	var options: Array = []
	if s.has("anyOf") and typeof(s["anyOf"]) == TYPE_ARRAY:
		options = s["anyOf"]
	elif s.has("oneOf") and typeof(s["oneOf"]) == TYPE_ARRAY:
		options = s["oneOf"]
	else:
		options = [s]
	var out: Array = []
	for opt in options:
		if typeof(opt) == TYPE_DICTIONARY:
			var rn := ref_name(opt)
			out.append(rn if not rn.is_empty() else null)
		else:
			out.append(null)
	return out

static func _is_only_component_slot(s: Dictionary, ctx: Dictionary) -> bool:
	var cat = ctx.get("cat", null)
	if cat == null:
		return false
	var comp_map: Dictionary = cat.get("components", {})
	var names := _slot_ref_names(s)
	if names.is_empty():
		return false
	for n in names:
		if n == null or not comp_map.has(n):
			return false
	return true

static func _validate_object_value(value, s: Dictionary, component: String, path: String, ctx: Dictionary):
	if typeof(value) != TYPE_DICTIONARY:
		push_validation_issue(ctx, component, path, {
			"code": "type-mismatch",
			"expected": "object",
			"actual": js_type(value),
		})
		return INVALID_MARKER

	var obj: Dictionary = value
	var out: Variant = null
	var props: Dictionary = s["properties"] if (s.has("properties") and typeof(s["properties"]) == TYPE_DICTIONARY) else {}
	var required: Array = s["required"] if (s.has("required") and typeof(s["required"]) == TYPE_ARRAY) else []
	var invalid: bool = false

	if not ctx.get("partial", false):
		for key in required:
			var present: bool = obj.has(key)
			if not present or obj[key] == null:
				var fb = get_schema_default_value(props.get(key, null))
				if not is_undefined(fb):
					if out == null:
						out = obj.duplicate()
					out[key] = fb
					continue
				push_validation_issue(ctx, component, path + "/" + str(key), {
					"code": "null-required" if present else "missing-required",
				})
				invalid = true

	for key in props.keys():
		if not obj.has(key):
			continue
		var sub = props[key]
		var next = validate_schema_value(obj[key], sub, component, path + "/" + str(key), ctx)
		if is_invalid(next):
			next = resolve_invalid_value(key in required, get_schema_default_value(sub))
			if is_invalid(next):
				invalid = true
				continue
		if typeof(next) == typeof(obj[key]) and next == obj[key] and not is_undefined(next):
			continue
		if out == null:
			out = obj.duplicate()
		if is_undefined(next):
			out.erase(key)
		else:
			out[key] = next

	if invalid:
		return INVALID_MARKER
	return out if out != null else obj

static func _validate_array_value(value, s: Dictionary, component: String, path: String, ctx: Dictionary):
	if typeof(value) != TYPE_ARRAY:
		push_validation_issue(ctx, component, path, {
			"code": "type-mismatch",
			"expected": "array",
			"actual": js_type(value),
		})
		return INVALID_MARKER

	var items = s.get("items", null)
	if typeof(items) != TYPE_DICTIONARY:
		return value

	var arr: Array = value
	var out: Variant = null
	for i in range(arr.size()):
		var next = validate_schema_value(arr[i], items, component, path + "/" + str(i), ctx)
		var changed: bool = is_invalid(next) or (typeof(next) != typeof(arr[i]) or next != arr[i])
		if changed and out == null:
			out = arr.slice(0, i)
		if out != null and not is_invalid(next):
			out.append(next)
	return out if out != null else arr

static func _validate_leaf_value(value, s: Dictionary, component: String, path: String, ctx: Dictionary) -> bool:
	var leaf := get_scalar_type_info(s)
	if not leaf.has("expectedType") and not leaf.has("enumValues"):
		return false
	if leaf.has("enumValues") and ctx.get("partial", false):
		return false
	var mismatch: Variant = check_type_mismatch(value, leaf)
	if mismatch != null:
		push_validation_issue(ctx, component, path, {
			"code": "type-mismatch",
			"expected": mismatch["expected"],
			"actual": mismatch["actual"],
		})
		return true
	return false

static func validate_schema_value(value, schema, component: String, path: String, ctx: Dictionary):
	if typeof(schema) != TYPE_DICTIONARY:
		return value
	if value == null:
		return value
	if OpenUIExpressions.is_ast_node(value):
		return value
	if is_element_node(value):
		return INVALID_MARKER if _validate_element_position(value, schema, component, path, ctx) else value
	if is_composite_schema(schema):
		if not _is_only_component_slot(schema, ctx):
			return value
		var names := _slot_ref_names(schema)
		var name_strs: PackedStringArray = PackedStringArray()
		for n in names:
			name_strs.append(str(n))
		var act := "array" if typeof(value) == TYPE_ARRAY else ("plain object" if typeof(value) == TYPE_DICTIONARY else js_type(value))
		push_validation_issue(ctx, component, path, {
			"code": "type-mismatch",
			"expected": " | ".join(name_strs),
			"actual": act,
		})
		return INVALID_MARKER

	var t = schema.get("type", null)
	if t == "object":
		return _validate_object_value(value, schema, component, path, ctx)
	if t == "array":
		return _validate_array_value(value, schema, component, path, ctx)
	return INVALID_MARKER if _validate_leaf_value(value, schema, component, path, ctx) else value

# ─── Form Field Validation Rules (Spec 5.4) ──────────────────────────────────

static func parse_structured_rules(rules) -> Array:
	if typeof(rules) != TYPE_DICTIONARY:
		return []
	var out: Array = []
	for key in rules.keys():
		var val = rules[key]
		if val == null or (typeof(val) == TYPE_BOOL and val == false):
			continue
		if typeof(val) == TYPE_BOOL and val == true:
			out.append({"type": str(key)})
		else:
			out.append({"type": str(key), "arg": val})
	return out

static func _is_empty_field(value) -> bool:
	if value == null:
		return true
	if typeof(value) == TYPE_STRING and value == "":
		return true
	if typeof(value) == TYPE_ARRAY and value.is_empty():
		return true
	if typeof(value) == TYPE_DICTIONARY:
		if value.has("value"):
			return _is_empty_field(value["value"])
		if value.is_empty():
			return true
	return false

static func _unwrap_field_value(value):
	if typeof(value) == TYPE_DICTIONARY and value.has("value") and value.has("componentType"):
		return value["value"]
	return value

static func validate_field(value, rules: Array) -> Variant:
	var actual = _unwrap_field_value(value)
	for rule in rules:
		var rtype: String = rule.get("type", "")
		var arg = rule.get("arg", null)
		match rtype:
			"required":
				if _is_empty_field(value):
					return "This field is required"
				if typeof(actual) == TYPE_DICTIONARY:
					var vals: Array = actual.values()
					if vals.size() > 0:
						var all_bool: bool = true
						var any_true: bool = false
						for v in vals:
							if typeof(v) != TYPE_BOOL:
								all_bool = false
								break
							if v:
								any_true = true
						if all_bool and not any_true:
							return "At least one option is required"
			"email":
				if _is_empty_field(value):
					continue
				if typeof(actual) != TYPE_STRING:
					return "Please enter a valid email"
				var re := RegEx.new()
				re.compile("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")
				if re.search(actual) == null:
					return "Please enter a valid email"
			"url":
				if _is_empty_field(value):
					continue
				if typeof(actual) != TYPE_STRING:
					return "Please enter a valid URL"
				var re := RegEx.new()
				re.compile("^[a-zA-Z][a-zA-Z0-9+.-]*://[^\\s]+$")
				if re.search(actual) == null:
					return "Please enter a valid URL"
			"numeric":
				if _is_empty_field(value):
					continue
				if typeof(actual) == TYPE_INT or typeof(actual) == TYPE_FLOAT:
					continue
				if typeof(actual) == TYPE_STRING:
					var st: String = actual.strip_edges()
					var nre := RegEx.new()
					nre.compile("^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?")
					if not st.is_empty() and nre.search(st) != null:
						continue
				return "Must be a number"
			"min":
				if _is_empty_field(value):
					continue
				var n_str: String = str(actual).strip_edges()
				if not (typeof(actual) == TYPE_INT or typeof(actual) == TYPE_FLOAT or n_str.is_valid_float()):
					continue
				var n: float = float(actual) if (typeof(actual) == TYPE_INT or typeof(actual) == TYPE_FLOAT) else n_str.to_float()
				var mn: float = OpenUIBuiltins.to_number(arg)
				if n < mn:
					return "Must be at least %s" % str(mn)
			"max":
				if _is_empty_field(value):
					continue
				var n_str: String = str(actual).strip_edges()
				if not (typeof(actual) == TYPE_INT or typeof(actual) == TYPE_FLOAT or n_str.is_valid_float()):
					continue
				var n: float = float(actual) if (typeof(actual) == TYPE_INT or typeof(actual) == TYPE_FLOAT) else n_str.to_float()
				var mx: float = OpenUIBuiltins.to_number(arg)
				if n > mx:
					return "Must be no more than %s" % str(mx)
			"minLength":
				if _is_empty_field(value):
					continue
				if typeof(actual) != TYPE_STRING:
					continue
				var min_l: int = int(OpenUIBuiltins.to_number(arg))
				if actual.length() < min_l:
					return "Must be at least %d characters" % min_l
			"maxLength":
				if _is_empty_field(value):
					continue
				if typeof(actual) != TYPE_STRING:
					continue
				var max_l: int = int(OpenUIBuiltins.to_number(arg))
				if actual.length() > max_l:
					return "Must be no more than %d characters" % max_l
			"pattern":
				if _is_empty_field(value):
					continue
				if typeof(actual) != TYPE_STRING or typeof(arg) != TYPE_STRING:
					continue
				var re := RegEx.new()
				if re.compile(arg) == OK and re.search(actual) == null:
					return "Invalid format"
	return null
