extends SceneTree

const RendererScript = preload("res://addons/openui_spatial/openui_stream_renderer.gd")

var _failures := 0
var _latest_state: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := Control.new()
	host.size = Vector2(900.0, 620.0)
	root.add_child(host)

	var renderer := RendererScript.new()
	renderer.position = Vector2(24.0, 30.0)
	renderer.size = Vector2(520.0, 360.0)
	host.add_child(renderer)
	renderer.state_changed.connect(_on_state_changed)
	renderer.set_response("root = Stack([message])\nmessage = TextContent(\"Renderer fills its host\")", true)
	await process_frame
	renderer.set_state("gravity", 9.8)
	_expect(is_equal_approx(float(_latest_state.get("$gravity", -1.0)), 9.8), "renderer forwards runtime state updates")

	_expect(renderer.get_child_count() == 1, "one root component is mounted")
	if renderer.get_child_count() == 1:
		var rendered_root := renderer.get_child(0) as Control
		_expect(rendered_root.position.length_squared() < 0.001, "root starts at the renderer origin")
		_expect(rendered_root.size.is_equal_approx(renderer.size), "root fills the renderer on first layout")
		_expect(rendered_root.anchor_left == 0.0 and rendered_root.anchor_top == 0.0, "root is anchored to the renderer's top-left")
		_expect(rendered_root.anchor_right == 1.0 and rendered_root.anchor_bottom == 1.0, "root is anchored to the renderer's bottom-right")
		renderer.size = Vector2(700.0, 440.0)
		await process_frame
		_expect(rendered_root.size.is_equal_approx(renderer.size), "root follows renderer resizing")
		_expect(rendered_root.anchor_right == 1.0 and rendered_root.anchor_bottom == 1.0, "root anchors remain full-rect after resize")

	if _failures == 0:
		print("Renderer layout checks passed.")
		quit(0)
	else:
		push_error("%d renderer layout check(s) failed." % _failures)
		quit(1)


func _expect(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAILED: " + description)


func _on_state_changed(state: Dictionary) -> void:
	_latest_state = state.duplicate(true)
