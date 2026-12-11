class_name OpenUIBuiltins
extends RefCounted

const RESERVED_CALLS := ["Query", "Mutation"]
const BUILTIN_FUNCTIONS := [
	"Count", "First", "Last", "Sum", "Avg", "Min", "Max",
	"Sort", "Filter", "Round", "Abs", "Floor", "Ceil", "Each"
]
const BUILTIN_ACTION_STEPS := ["Action", "Run", "ToAssistant", "OpenUrl", "Set", "Reset"]

const ACTION_STEPS := {
	"Run": "run",
	"ToAssistant": "continue_conversation",
	"OpenUrl": "open_url",
	"Set": "set",
	"Reset": "reset",
}

const ACTION_DEF_NAMES := ["ActionExpression", "OpenUrl", "ToAssistant"]

static func is_reserved_call(name: String) -> bool:
	return name == "Query" or name == "Mutation"

static func is_builtin_function(name: String) -> bool:
	return name in BUILTIN_FUNCTIONS

static func is_step(name: String) -> bool:
	return name in BUILTIN_ACTION_STEPS

static func is_builtin(name: String) -> bool:
	return name in BUILTIN_FUNCTIONS or name in BUILTIN_ACTION_STEPS

static func get_builtin_call_defs() -> Dictionary:
	return {
		"Count": {"kind": "function", "builtin": true, "params": [{"name": "array", "required": true}]},
		"First": {"kind": "function", "builtin": true, "params": [{"name": "array", "required": true}]},
		"Last": {"kind": "function", "builtin": true, "params": [{"name": "array", "required": true}]},
		"Sum": {"kind": "function", "builtin": true, "params": [{"name": "numbers", "required": true}]},
		"Avg": {"kind": "function", "builtin": true, "params": [{"name": "numbers", "required": true}]},
		"Min": {"kind": "function", "builtin": true, "params": [{"name": "numbers", "required": true}]},
		"Max": {"kind": "function", "builtin": true, "params": [{"name": "numbers", "required": true}]},
		"Sort": {"kind": "function", "builtin": true, "params": [
			{"name": "array", "required": true},
			{"name": "field", "required": true},
			{"name": "direction", "required": false},
		]},
		"Filter": {"kind": "function", "builtin": true, "params": [
			{"name": "array", "required": true},
			{"name": "field", "required": true},
			{"name": "operator", "required": true},
			{"name": "value", "required": true},
		]},
		"Round": {"kind": "function", "builtin": true, "params": [
			{"name": "number", "required": true},
			{"name": "decimals", "required": false},
		]},
		"Abs": {"kind": "function", "builtin": true, "params": [{"name": "number", "required": true}]},
		"Floor": {"kind": "function", "builtin": true, "params": [{"name": "number", "required": true}]},
		"Ceil": {"kind": "function", "builtin": true, "params": [{"name": "number", "required": true}]},
		"Each": {"kind": "function", "builtin": true, "lazy": true, "params": [
			{"name": "array", "required": true},
			{"name": "varName", "required": true},
			{"name": "template", "required": true},
		]},
		"Action": {"kind": "action", "builtin": true, "lazy": true, "params": [{"name": "steps", "required": true}]},
		"Run": {"kind": "action", "builtin": true, "lazy": true, "params": [{"name": "ref", "required": true}]},
		"ToAssistant": {"kind": "action", "builtin": true, "params": [
			{"name": "message", "required": true},
			{"name": "context", "required": false},
		]},
		"OpenUrl": {"kind": "action", "builtin": true, "params": [{"name": "url", "required": true}]},
		"Set": {"kind": "action", "builtin": true, "lazy": true, "params": [
			{"name": "variable", "required": true},
			{"name": "value", "required": true},
		]},
		"Reset": {"kind": "action", "builtin": true, "lazy": true, "params": [{"name": "variables", "required": true}]},
	}

static func resolve_field(obj, path: String):
	if path.is_empty() or obj == null:
		return null
	if typeof(obj) != TYPE_DICTIONARY:
		return null
	if not path.contains("."):
		return obj.get(path, null)
	var cur = obj
	for p in path.split("."):
		if cur == null or typeof(cur) != TYPE_DICTIONARY:
			return null
		cur = cur.get(p, null)
	return cur

static func to_number(val) -> float:
	match typeof(val):
		TYPE_INT:
			return float(val)
		TYPE_FLOAT:
			return val
		TYPE_BOOL:
			return 1.0 if val else 0.0
		TYPE_STRING:
			var s: String = val.strip_edges()
			if s.is_valid_float():
				return s.to_float()
			return 0.0
		_:
			return 0.0

static func is_numeric_value(val) -> bool:
	var t := typeof(val)
	if t == TYPE_INT or t == TYPE_FLOAT:
		return true
	if t == TYPE_STRING:
		var s: String = val.strip_edges()
		return (not s.is_empty()) and s.is_valid_float()
	return false

static func is_truthy(val) -> bool:
	match typeof(val):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return val
		TYPE_INT:
			return val != 0
		TYPE_FLOAT:
			return val != 0.0 and not is_nan(val)
		TYPE_STRING:
			return not val.is_empty()
		TYPE_ARRAY, TYPE_DICTIONARY:
			return true
		_:
			return true

static func loose_equals(a, b) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	if ta == TYPE_NIL and tb == TYPE_NIL:
		return true
	if ta == TYPE_NIL or tb == TYPE_NIL:
		return false
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
		return float(a) == float(b)
	if ta == tb:
		return a == b
	if ta == TYPE_BOOL:
		return loose_equals(1.0 if a else 0.0, b)
	if tb == TYPE_BOOL:
		return loose_equals(a, 1.0 if b else 0.0)
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and tb == TYPE_STRING:
		var s: String = b.strip_edges()
		if s.is_empty():
			return float(a) == 0.0
		return s.is_valid_float() and float(a) == s.to_float()
	if ta == TYPE_STRING and (tb == TYPE_INT or tb == TYPE_FLOAT):
		var s: String = a.strip_edges()
		if s.is_empty():
			return float(b) == 0.0
		return s.is_valid_float() and s.to_float() == float(b)
	return false

static func js_string(val) -> String:
	match typeof(val):
		TYPE_NIL:
			return ""
		TYPE_BOOL:
			return "true" if val else "false"
		TYPE_INT:
			return str(val)
		TYPE_FLOAT:
			if is_nan(val):
				return "NaN"
			if float(int(val)) == val and absf(val) < 1e15:
				return str(int(val))
			return str(val)
		TYPE_STRING:
			return val
		_:
			return JSON.stringify(val)

static func _elementwise(val, fn: Callable):
	if typeof(val) == TYPE_ARRAY:
		var out: Array = []
		for item in val:
			out.append(_elementwise(item, fn))
		return out
	return fn.call(to_number(val))

static func _fold_diacritics(s: String) -> String:
	const MAP := {
		"á":"a","à":"a","â":"a","ä":"a","ã":"a","å":"a",
		"é":"e","è":"e","ê":"e","ë":"e",
		"í":"i","ì":"i","î":"i","ï":"i",
		"ó":"o","ò":"o","ô":"o","ö":"o","õ":"o",
		"ú":"u","ù":"u","û":"u","ü":"u",
		"ñ":"n","ç":"c","ý":"y","ÿ":"y",
	}
	var low := s.to_lower()
	var out := ""
	for i in range(low.length()):
		var ch := low[i]
		out += MAP.get(ch, ch)
	return out

static func _locale_compare(a_str: String, b_str: String) -> int:
	# Match JS String.prototype.localeCompare: diacritic- & case-insensitive primary, then diacritic, then case
	var al := _fold_diacritics(a_str)
	var bl := _fold_diacritics(b_str)
	if al < bl:
		return -1
	if al > bl:
		return 1
	if a_str == b_str:
		return 0
	# In English locale, lowercase sorts before uppercase ("a" < "A")
	for i in range(mini(a_str.length(), b_str.length())):
		var ca := a_str[i]
		var cb := b_str[i]
		if ca != cb:
			var a_is_lower := ca == ca.to_lower() and ca != ca.to_upper()
			var b_is_lower := cb == cb.to_lower() and cb != cb.to_upper()
			if a_is_lower and not b_is_lower:
				return -1
			if not a_is_lower and b_is_lower:
				return 1
			return -1 if ca < cb else 1
	return -1 if a_str.length() < b_str.length() else 1

static func call_builtin(name: String, args: Dictionary):
	match name:
		"Count":
			var arr = args.get("array", null)
			return float(arr.size()) if typeof(arr) == TYPE_ARRAY else 0.0
		"First":
			var arr = args.get("array", null)
			if typeof(arr) == TYPE_ARRAY and arr.size() > 0:
				return arr[0]
			return null
		"Last":
			var arr = args.get("array", null)
			if typeof(arr) == TYPE_ARRAY and arr.size() > 0:
				return arr[arr.size() - 1]
			return null
		"Sum":
			var arr = args.get("numbers", null)
			if typeof(arr) != TYPE_ARRAY:
				return 0.0
			var total: float = 0.0
			for item in arr:
				total += to_number(item)
			return total
		"Avg":
			var arr = args.get("numbers", null)
			if typeof(arr) != TYPE_ARRAY or arr.is_empty():
				return 0.0
			var total: float = 0.0
			for item in arr:
				total += to_number(item)
			return total / float(arr.size())
		"Min":
			var arr = args.get("numbers", null)
			if typeof(arr) != TYPE_ARRAY or arr.is_empty():
				return 0.0
			var m: float = to_number(arr[0])
			for i in range(1, arr.size()):
				m = minf(m, to_number(arr[i]))
			return m
		"Max":
			var arr = args.get("numbers", null)
			if typeof(arr) != TYPE_ARRAY or arr.is_empty():
				return 0.0
			var m: float = to_number(arr[0])
			for i in range(1, arr.size()):
				m = maxf(m, to_number(arr[i]))
			return m
		"Sort":
			var arr = args.get("array", null)
			if typeof(arr) != TYPE_ARRAY:
				return arr
			var field_raw = args.get("field", "")
			var f: String = "" if field_raw == null else js_string(field_raw)
			var dir_raw = args.get("direction", "asc")
			var desc: bool = ("" if dir_raw == null else js_string(dir_raw)) == "desc"
			var copy: Array = arr.duplicate()
			copy.sort_custom(func(a, b) -> bool:
				var av = resolve_field(a, f) if not f.is_empty() else a
				var bv = resolve_field(b, f) if not f.is_empty() else b
				if is_numeric_value(av) and is_numeric_value(bv):
					var diff: float = to_number(av) - to_number(bv)
					return diff > 0.0 if desc else diff < 0.0
				var sa: String = "" if av == null else js_string(av)
				var sb: String = "" if bv == null else js_string(bv)
				var cmp: int = _locale_compare(sa, sb)
				return cmp > 0 if desc else cmp < 0
			)
			return copy
		"Filter":
			var arr = args.get("array", null)
			if typeof(arr) != TYPE_ARRAY:
				return []
			var field_raw = args.get("field", "")
			var f: String = "" if field_raw == null else js_string(field_raw)
			var op_raw = args.get("operator", "==")
			var op: String = "==" if op_raw == null else js_string(op_raw)
			var target = args.get("value", null)
			var out: Array = []
			for item in arr:
				var v = resolve_field(item, f) if not f.is_empty() else item
				var matched: bool = false
				match op:
					"==": matched = loose_equals(v, target)
					"!=": matched = not loose_equals(v, target)
					">": matched = to_number(v) > to_number(target)
					"<": matched = to_number(v) < to_number(target)
					">=": matched = to_number(v) >= to_number(target)
					"<=": matched = to_number(v) <= to_number(target)
					"contains":
						var sv: String = "" if v == null else js_string(v)
						var st: String = "" if target == null else js_string(target)
						matched = sv.contains(st)
				if matched:
					out.append(item)
			return out
		"Round":
			var d_raw = args.get("decimals", null)
			var d: float = to_number(d_raw) if d_raw != null else 0.0
			var factor: float = pow(10.0, d)
			return _elementwise(args.get("number", 0.0), func(n: float) -> float:
				return floor(n * factor + 0.5) / factor
			)
		"Abs":
			return _elementwise(args.get("number", 0.0), func(n: float) -> float: return absf(n))
		"Floor":
			return _elementwise(args.get("number", 0.0), func(n: float) -> float: return floor(n))
		"Ceil":
			return _elementwise(args.get("number", 0.0), func(n: float) -> float: return ceil(n))
		_:
			return null
