class_name OpenUIMerge
extends RefCounted

static func _parse_statements(input: String) -> Array:
	var out: Array = []
	for stmt in OpenUIStatements.split(OpenUILexer.tokenize(input)):
		var start_idx: int = stmt["start"]
		var end_idx: int = stmt["end"]
		var raw: String = ""
		if start_idx >= 0:
			if end_idx >= start_idx:
				raw = input.substr(start_idx, end_idx - start_idx).strip_edges(false, true)
			else:
				raw = input.substr(start_idx).strip_edges(false, true)
		out.append({
			"id": stmt["id"],
			"ast": OpenUIExpressions.parse_expression(stmt["tokens"]),
			"raw": raw,
		})
	return out

static func _collect_refs(node: Dictionary, out: Dictionary) -> void:
	OpenUIExpressions.walk_ast(node, func(cur: Dictionary):
		var k: String = cur.get("k", "")
		if k == "Ref" or k == "RuntimeRef":
			out[cur["n"]] = true
	)

static func _gc_unreachable(order: Array, merged: Dictionary, asts: Dictionary, root_id: String = "root") -> void:
	if not asts.has(root_id):
		return
	var reachable: Dictionary = {root_id: true}
	var queue: Array = [root_id]
	while queue.size() > 0:
		var id: String = queue.pop_back()
		if not asts.has(id):
			continue
		var refs: Dictionary = {}
		_collect_refs(asts[id], refs)
		for r in refs.keys():
			if not reachable.has(r) and asts.has(r):
				reachable[r] = true
				queue.append(r)
	for id in order:
		if str(id).begins_with("$"):
			reachable[id] = true
	for i in range(order.size() - 1, -1, -1):
		var id: String = order[i]
		if not reachable.has(id):
			merged.erase(id)
			order.remove_at(i)

static func merge_statements(existing: String, patch: String, root_id: String = "root") -> String:
	var existing_stmts := _parse_statements(existing)
	var patch_stmts := _parse_statements(OpenUIParser.strip_fences(patch))
	if existing_stmts.is_empty():
		var raws: PackedStringArray = PackedStringArray()
		for s in patch_stmts:
			raws.append(s["raw"])
		return "\n".join(raws)
	if patch_stmts.is_empty():
		return existing

	var merged: Dictionary = {}
	var asts: Dictionary = {}
	var order: Array = []
	for s in existing_stmts:
		var id: String = s["id"]
		if not merged.has(id):
			order.append(id)
		merged[id] = s["raw"]
		asts[id] = s["ast"]

	for s in patch_stmts:
		var id: String = s["id"]
		if s["ast"].get("k") == "Null":
			merged.erase(id)
			asts.erase(id)
			var idx := order.find(id)
			if idx != -1:
				order.remove_at(idx)
			continue
		if not merged.has(id):
			order.append(id)
		merged[id] = s["raw"]
		asts[id] = s["ast"]

	_gc_unreachable(order, merged, asts, root_id)

	var lines: PackedStringArray = PackedStringArray()
	for id in order:
		if merged.has(id):
			lines.append(merged[id])
	return "\n".join(lines)
