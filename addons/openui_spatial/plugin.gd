@tool
extends EditorPlugin

const STREAM_RENDERER_SCRIPT = preload("res://addons/openui_spatial/openui_stream_renderer.gd")


func _enter_tree() -> void:
	add_custom_type("OpenUIStreamRenderer", "Control", STREAM_RENDERER_SCRIPT, null)


func _exit_tree() -> void:
	remove_custom_type("OpenUIStreamRenderer")
