class_name OpenUIRenderer
extends VBoxContainer

signal action_triggered(event: Dictionary)
signal parse_updated(parse_result: Dictionary)
signal errors_updated(errors: Array)

@export var animate_streaming: bool = true

var library: OpenUILibrary
var runtime: OpenUIRuntime
var _seen_ids: Dictionary = {}

func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)

func setup(p_library: OpenUILibrary = null, p_tool_provider: Dictionary = {}) -> void:
	library = p_library if p_library != null else OpenUIComponents.create_default_library()
	runtime = OpenUIRuntime.new(library)
	runtime.tool_provider = p_tool_provider
	runtime.tree_updated.connect(_on_tree_updated)
	runtime.action_event.connect(func(ev: Dictionary): action_triggered.emit(ev))
	runtime.errors_changed.connect(func(errs: Array): errors_updated.emit(errs))

func _ensure_ready() -> void:
	if runtime == null:
		setup()

func reset() -> void:
	_ensure_ready()
	_seen_ids.clear()
	runtime.reset()
	_clear_children()

func push_chunk(chunk: String, complete: bool = false) -> Dictionary:
	_ensure_ready()
	var res := runtime.push_chunk(chunk, complete)
	parse_updated.emit(res["parse"])
	return res

func set_response(full_text: String, complete: bool = true) -> Dictionary:
	_ensure_ready()
	var res := runtime.set_response(full_text, complete)
	parse_updated.emit(res["parse"])
	return res

func get_store() -> OpenUIStore:
	_ensure_ready()
	return runtime.store

func _clear_children() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

func _on_tree_updated(tree) -> void:
	_clear_children()
	if tree == null or not OpenUIValidation.is_element_node(tree):
		return
	var ctrl := OpenUIComponents.build_control(tree, runtime)
	add_child(ctrl)
	if animate_streaming and is_inside_tree():
		_animate_new_nodes(tree, ctrl)

func _animate_new_nodes(node: Dictionary, ctrl: Control) -> void:
	var cid: String = str(node.get("componentId", node.get("statementId", "")))
	if not cid.is_empty() and not _seen_ids.has(cid):
		_seen_ids[cid] = true
		if node.get("typeName") in ["Card", "Metric", "Stat", "Callout", "BarChart", "LineChart", "Table"]:
			ctrl.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_property(ctrl, "modulate:a", 1.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
