class_name OpenUIStreamingParser
extends RefCounted

var _cat: Dictionary
var _root_name: String
var _buf: String = ""
var _cleaned: String = ""
var _completed_end: int = 0
var _completed_order: Array = []
var _completed_map: Dictionary = {}
var _completed_count: int = 0

func _init(cat: Dictionary, root_name: String = "") -> void:
	_cat = cat
	_root_name = root_name

func reset() -> void:
	_buf = ""
	_cleaned = ""
	_completed_end = 0
	_completed_order.clear()
	_completed_map.clear()
	_completed_count = 0

func push(chunk: String, complete: bool = false) -> Dictionary:
	_buf += chunk
	return get_result(complete)

func set_text(full_text: String, complete: bool = false) -> Dictionary:
	if full_text.length() < _buf.length() or not full_text.begins_with(_buf):
		reset()
	var delta := full_text.substr(_buf.length())
	if not delta.is_empty():
		_buf += delta
	return get_result(complete)

func _add_stmt(text: String) -> void:
	var t := text.strip_edges()
	if t.is_empty():
		return
	for s in OpenUIStatements.split(OpenUILexer.tokenize(t)):
		var expr := OpenUIExpressions.parse_expression(s["tokens"])
		var stmt := OpenUIParser.classify_statement(s, expr)
		if not _completed_map.has(s["id"]):
			_completed_order.append(s["id"])
		_completed_map[s["id"]] = stmt
		_completed_count += 1

func _refresh_cleaned() -> void:
	var next := OpenUIParser.preprocess(_buf)
	if not next.begins_with(_cleaned.substr(0, _completed_end)):
		_completed_end = 0
		_completed_order.clear()
		_completed_map.clear()
		_completed_count = 0
	_cleaned = next

func _scan_new_completed() -> int:
	var depth: int = 0
	var ternary_depth: int = 0
	var in_str: String = ""
	var esc: bool = false
	var stmt_start: int = _completed_end
	var n: int = _cleaned.length()

	for i in range(_completed_end, n):
		var c := _cleaned[i]
		if esc:
			esc = false
			continue
		if c == "\\" and not in_str.is_empty():
			esc = true
			continue
		if not in_str.is_empty():
			if c == in_str:
				in_str = ""
			continue
		if c == '"' or c == "'":
			in_str = c
			continue
		if c == "(" or c == "[" or c == "{":
			depth += 1
		elif c == ")" or c == "]" or c == "}":
			depth = maxi(0, depth - 1)
		elif c == "?" and depth == 0:
			ternary_depth += 1
		elif c == ":" and depth == 0 and ternary_depth > 0:
			ternary_depth -= 1
		elif c == "\n" and depth <= 0 and ternary_depth <= 0:
			var peek: int = i + 1
			while peek < n and (_cleaned[peek] == " " or _cleaned[peek] == "\t" or _cleaned[peek] == "\r" or _cleaned[peek] == "\n"):
				peek += 1
			if peek < n and (_cleaned[peek] == "?" or (_cleaned[peek] == ":" and ternary_depth > 0)):
				continue
			var slice := _cleaned.substr(stmt_start, i - stmt_start).strip_edges()
			if not slice.is_empty():
				_add_stmt(slice)
			stmt_start = i + 1
			_completed_end = i + 1

	return stmt_start

func get_result(complete: bool = false) -> Dictionary:
	_refresh_cleaned()
	var pending_start := _scan_new_completed()
	var pending_text := _cleaned.substr(pending_start).strip_edges()

	if pending_text.is_empty():
		if _completed_count == 0:
			return OpenUIParser.empty_result()
		return OpenUIParser.build_result(_completed_order, _completed_map, false, _completed_count, _cat, _root_name)

	var closed := OpenUIStatements.auto_close(pending_text)
	var stmts := OpenUIStatements.split(OpenUILexer.tokenize(closed["text"]))
	if stmts.is_empty():
		if _completed_count == 0:
			return OpenUIParser.empty_result(closed["was_incomplete"])
		return OpenUIParser.build_result(_completed_order, _completed_map, closed["was_incomplete"], _completed_count, _cat, _root_name)

	var all_order := _completed_order.duplicate()
	var all_map := _completed_map.duplicate()
	var pending_ids: Dictionary = {}
	for s in stmts:
		if _completed_map.has(s["id"]) and closed["was_incomplete"]:
			continue
		var expr := OpenUIExpressions.parse_expression(s["tokens"])
		var stmt := OpenUIParser.classify_statement(s, expr)
		if not all_map.has(s["id"]):
			all_order.append(s["id"])
		all_map[s["id"]] = stmt
		pending_ids[s["id"]] = true

	var partial_ref = null
	if not complete:
		var tail_re := RegEx.new()
		tail_re.compile("\\$\\w+$")
		var tm := tail_re.search(_buf)
		if tm != null:
			var tail: String = tm.get_string(0)
			if pending_text.ends_with(tail):
				var prefix_text := pending_text.substr(0, pending_text.length() - tail.length())
				var dup_re := RegEx.new()
				dup_re.compile("\\" + tail + "(?!\\w)")
				if dup_re.search(prefix_text) == null:
					partial_ref = {"name": tail, "stmts": pending_ids}

	return OpenUIParser.build_result(
		all_order,
		all_map,
		closed["was_incomplete"],
		_completed_count + stmts.size(),
		_cat,
		_root_name,
		partial_ref
	)
