class_name OpenUILibrary
extends RefCounted

var root_component: String = "Stack"
var components: Dictionary = {}   # name -> {name, description, params, reactive_props, builder}
var functions: Dictionary = {}    # name -> {name, description, params_schema, returns_schema, fn}
var actions: Dictionary = {}      # name -> {name, description, params_schema}

func _init(p_root: String = "Stack") -> void:
	root_component = p_root

func define_component(
	cname: String,
	description: String,
	props_schema: Dictionary,
	required_props: Array = [],
	reactive_props: Array = [],
	builder: Callable = Callable()
) -> OpenUILibrary:
	var rmap: Dictionary = {}
	for rp in reactive_props:
		rmap[str(rp)] = true
	components[cname] = {
		"name": cname,
		"description": description,
		"properties": props_schema,
		"required": required_props,
		"reactive": rmap,
		"builder": builder,
	}
	return self

func define_function(
	fname: String,
	description: String,
	params_schema: Dictionary,
	required_params: Array,
	returns_schema,
	fn: Callable
) -> OpenUILibrary:
	functions[fname] = {
		"name": fname,
		"description": description,
		"params": {"type": "object", "properties": params_schema, "required": required_params},
		"returns": returns_schema,
		"fn": fn,
	}
	return self

func define_action(
	aname: String,
	description: String,
	params_schema: Dictionary,
	required_params: Array = []
) -> OpenUILibrary:
	actions[aname] = {
		"name": aname,
		"description": description,
		"params": {"type": "object", "properties": params_schema, "required": required_params},
	}
	return self

func get_schema_ctx() -> Dictionary:
	var rprops: Dictionary = {}
	for cname in components.keys():
		var r: Dictionary = components[cname]["reactive"]
		if not r.is_empty():
			rprops[cname] = r
	return {"reactiveProps": rprops}

func get_runtime_functions() -> Dictionary:
	return functions

func get_runtime_actions() -> Dictionary:
	var out: Dictionary = {}
	for aname in actions.keys():
		out[aname] = {"description": actions[aname]["description"], "params": actions[aname]["params"]}
	return out

func to_json_schema() -> Dictionary:
	var props: Dictionary = {}
	var defs: Dictionary = {}
	for cname in components.keys():
		props[cname] = {"$ref": "#/$defs/" + cname}
		var c: Dictionary = components[cname]
		defs[cname] = {
			"type": "object",
			"description": c["description"],
			"properties": c["properties"],
			"required": c["required"],
		}
	defs["ActionExpression"] = {
		"anyOf": [
			{"type": "object", "properties": {"type": {"type": "string", "const": "open_url"}, "url": {"type": "string"}}, "required": ["type", "url"]},
			{"type": "object", "properties": {"type": {"type": "string", "const": "continue_conversation"}, "context": {"type": "string"}}, "required": ["type"]},
			{"type": "object", "properties": {"type": {"type": "string"}, "params": {"type": "object"}}, "required": ["type"]},
		]
	}
	var out: Dictionary = {"properties": props, "$defs": defs}
	if not functions.is_empty():
		var fdict: Dictionary = {}
		for fname in functions.keys():
			var f: Dictionary = functions[fname]
			var fd: Dictionary = {"description": f["description"], "params": f["params"]}
			if f["returns"] != null:
				fd["returns"] = f["returns"]
			fdict[fname] = fd
		out["functions"] = fdict
	if not actions.is_empty():
		out["actions"] = get_runtime_actions()
	return out

func generate_system_prompt(preamble: String = "") -> String:
	var lines: PackedStringArray = PackedStringArray()
	if not preamble.is_empty():
		lines.append(preamble)
		lines.append("")
	lines.append("Respond ONLY in OpenUI Lang 1.0 (one assignment per line: `id = Expression`).")
	lines.append("Every program must define `root = %s(...)`." % root_component)
	lines.append("Forward references are allowed. Use `$var = default` for reactive state, `@Set($var, val)` / `@Reset($var)` / `@ToAssistant(msg, ctx?)` / `@Run(ref)` for actions, and `@Count`, `@Sum`, `@Avg`, `@Filter`, `@Sort`, `@Round`, `@Each` for client-side data expressions.")
	lines.append("")
	lines.append("## Components")
	for cname in components.keys():
		var c: Dictionary = components[cname]
		var sig_parts: PackedStringArray = PackedStringArray()
		var req: Array = c["required"]
		for p in c["properties"].keys():
			var opt: String = "" if p in req else "?"
			var pt: String = str(c["properties"][p].get("type", "any"))
			sig_parts.append("%s%s: %s" % [p, opt, pt])
		lines.append("- %s(%s) — %s" % [cname, ", ".join(sig_parts), c["description"]])
	if not actions.is_empty():
		lines.append("")
		lines.append("## Custom Actions")
		for aname in actions.keys():
			var a: Dictionary = actions[aname]
			var ap: PackedStringArray = PackedStringArray()
			for p in a["params"]["properties"].keys():
				ap.append(str(p))
			lines.append("- @%s(%s) — %s" % [aname, ", ".join(ap), a["description"]])
	return "\n".join(lines)
