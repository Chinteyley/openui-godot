@tool
extends EditorPlugin

func _enter_tree() -> void:
	add_custom_type(
		"OpenUIRenderer",
		"VBoxContainer",
		preload("res://addons/openui/renderer/openui_renderer.gd"),
		null
	)

func _exit_tree() -> void:
	remove_custom_type("OpenUIRenderer")
