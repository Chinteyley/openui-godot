class_name OpenUIStore
extends RefCounted

signal state_changed

var _state: Dictionary = {}
var _pristine: Dictionary = {}

func get_var(name: String):
	return _state.get(name, null)

func has_var(name: String) -> bool:
	return _state.has(name)

func get_snapshot() -> Dictionary:
	return _state.duplicate()

func _values_equal(a, b) -> bool:
	if typeof(a) != typeof(b):
		if (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT):
			return float(a) == float(b)
		return false
	if typeof(a) == TYPE_DICTIONARY:
		if a.size() != b.size():
			return false
		for k in a.keys():
			if not b.has(k) or not _values_equal(a[k], b[k]):
				return false
		return true
	return a == b

func set_var(name: String, value, is_pristine: bool = false) -> void:
	if is_pristine:
		_pristine[name] = true
	else:
		_pristine.erase(name)
	if _state.has(name) and _values_equal(_state[name], value):
		return
	_state[name] = value
	state_changed.emit()

func initialize(defaults: Dictionary, persisted: Dictionary = {}) -> void:
	var changed: bool = false
	for key in persisted.keys():
		_pristine.erase(key)
		if (not _state.has(key)) or (not _values_equal(_state[key], persisted[key])):
			_state[key] = persisted[key]
			changed = true
	for key in defaults.keys():
		if not _state.has(key):
			_state[key] = defaults[key]
			_pristine[key] = true
			changed = true
		elif _pristine.has(key) and not _values_equal(_state[key], defaults[key]):
			_state[key] = defaults[key]
			changed = true
	if changed:
		state_changed.emit()

func clear() -> void:
	_state.clear()
	_pristine.clear()
