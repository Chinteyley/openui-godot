class_name OpenUIMessage
extends RefCounted

const PREFIX := "]]>openui:"

static func _decode_attr(s: String) -> String:
	return s.replace("+", " ").uri_decode()

static func _encode_attr(s: String) -> String:
	return s.uri_encode().replace("%20", "+")

static func _read_attributes(query: String) -> Dictionary:
	var out: Dictionary = {}
	if query.is_empty():
		return out
	for pair in query.split("&"):
		var eq: int = pair.find("=")
		var key: String = _decode_attr(pair if eq == -1 else pair.substr(0, eq))
		if not key.is_empty():
			out[key] = "" if eq == -1 else _decode_attr(pair.substr(eq + 1))
	return out

static func parse_message(raw: String, streaming: bool = false) -> Dictionary:
	if not raw.contains("]]>"):
		var nl: int = raw.rfind("\n")
		var last: String = raw.substr(nl + 1)
		var held: bool = streaming and not last.is_empty() and PREFIX.begins_with(last)
		var content: String = raw.substr(0, maxi(nl, 0)).trim_suffix("\r") if held else raw
		return {"content": content, "context": null, "attributes": {}, "end": false}

	# Move mid-line ]]>openui:content onto its own line
	var retry_re := RegEx.new()
	retry_re.compile("([^\\n])(?=\\]\\]>openui:content(?:\\?|\\r?\\n|$))")
	var text: String = retry_re.sub(raw, "$1\n", true)

	if streaming:
		var cut_re := RegEx.new()
		cut_re.compile("[^\\n](\\]\\]>[a-z:]*)$")
		var m := cut_re.search(text)
		if m != null and (PREFIX + "content").begins_with(m.get_string(1)):
			text = text.substr(0, m.get_start() + 1)

	var lines: Array = Array(text.split("\n"))
	var last_line: String = lines[lines.size() - 1] if lines.size() > 0 else ""
	var held_last: bool = streaming and not last_line.is_empty() and (last_line.begins_with(PREFIX) or PREFIX.begins_with(last_line))
	if held_last:
		lines.pop_back()

	var marker_re := RegEx.new()
	marker_re.compile("^\\]\\]>openui:([a-z]+)(?:\\?(.*))?$")

	var sections: Array = [{"kind": "", "attributes": {}, "lines": []}]
	var end_at: int = -1

	for i in range(lines.size()):
		var line: String = lines[i]
		var m := marker_re.search(line.trim_suffix("\r"))
		if m == null:
			sections[sections.size() - 1]["lines"].append(line)
			continue
		var body: Array = sections[sections.size() - 1]["lines"]
		if body.size() > 0:
			body[body.size() - 1] = str(body[body.size() - 1]).trim_suffix("\r")
		var kind: String = m.get_string(1)
		if kind == "end":
			end_at = sections.size() - 1
			if i == lines.size() - 2 and lines[i + 1] == "":
				break
			continue
		sections.append({
			"kind": kind,
			"attributes": _read_attributes(m.get_string(2)),
			"lines": [],
		})

	if held_last:
		var body_l: Array = sections[sections.size() - 1]["lines"]
		if body_l.size() > 0:
			body_l[body_l.size() - 1] = str(body_l[body_l.size() - 1]).trim_suffix("\r")

	var win: int = 0
	var ctx_idx: int = -1
	for i in range(sections.size()):
		if sections[i]["kind"] == "content":
			win = i
		elif sections[i]["kind"] == "context":
			ctx_idx = i

	var content_str: String = "\n".join(PackedStringArray(sections[win]["lines"]))
	var context_val = null
	if ctx_idx >= 0:
		var ctx_raw: String = "\n".join(PackedStringArray(sections[ctx_idx]["lines"]))
		var parsed = JSON.parse_string(ctx_raw)
		context_val = parsed if parsed != null else ctx_raw

	return {
		"content": content_str,
		"context": context_val,
		"attributes": sections[win]["attributes"],
		"end": end_at >= win,
	}

static func build_message(content: String, context = null, attributes: Dictionary = {}, is_end: bool = true) -> String:
	var header: String = PREFIX + "content"
	if not attributes.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for k in attributes.keys():
			parts.append(_encode_attr(str(k)) + "=" + _encode_attr(str(attributes[k])))
		header += "?" + "&".join(parts)
	var out: String = header + "\n" + content
	if context != null:
		var ctx_text: String = context if typeof(context) == TYPE_STRING else JSON.stringify(context)
		out += "\n" + PREFIX + "context\n" + ctx_text
	if is_end:
		out += "\n" + PREFIX + "end"
	return out
