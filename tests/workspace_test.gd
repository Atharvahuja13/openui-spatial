extends SceneTree

const Workspace = preload("res://demo/workspace.tscn")
var errors := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var app: Variant = Workspace.instantiate()
	root.add_child(app)
	var frame := app.get_node("WorkspaceFrame") as Control
	var stage := frame.get_node_or_null("NativePreviewContainer") as SubViewportContainer
	_expect(stage != null, "workspace mounts the real native preview entry point")
	_expect(app.get("_menu_cards").size() == 4, "there are four local fixture examples")
	var native_panel: Variant = app.get("_panel")
	var native_input: LineEdit = null
	for i in 600:
		await process_frame
		native_input = app._get_native_input()
		if native_input != null and native_panel.is_streaming():
			break
	_expect(native_input != null and native_panel.is_streaming(), "native field is actionable before stream completion")
	if native_input != null and native_panel.is_streaming():
		app._focus_native_input()
		_expect(native_input.get_viewport().gui_get_focus_owner() == native_input, "workspace focus command focuses the field on the world-space texture")
		var original := native_input.get_instance_id()
		for character in "Mapped":
			var stroke := InputEventKey.new()
			stroke.pressed = true
			stroke.unicode = character.unicode_at(0)
			stroke.keycode = character.to_upper().unicode_at(0)
			root.push_input(stroke, true)
		_expect(native_input.text == "Mapped", "workspace keyboard path forwards keystrokes to the original LineEdit")
		await process_frame
		var live_label := native_panel.get_parent().get_node("ARES_Rover/MissionNote3D") as Label3D
		_expect(live_label.text == "FIELD NOTE  /  Mapped" and native_panel.is_streaming(), "interactive native input updates the rover while replay is still streaming")
		for i in 600:
			await process_frame
			if not native_panel.is_streaming():
				break
		_expect(not native_panel.is_streaming(), "workspace replay finishes")
		var after_input: LineEdit = app._get_native_input()
		_expect(after_input != null and after_input.get_instance_id() == original and after_input.text == "Mapped" and after_input.has_focus(), "input identity, value and focus survive later chunks")
	app._show_source()
	var pages: Control = app.get("_pages")
	_expect(pages.visible and not frame.visible and pages.get("current_page") == "source", "source opens as an actual full-size page and hides the Build frame")
	var edits := pages.find_children("*", "CodeEdit", true, false)
	_expect(edits.size() == 1 and (edits[0] as CodeEdit).text.contains("mission_note"), "source action reads the real active fixture")
	app._close_overlay()
	app._toggle_expanded()
	_expect(stage.size.x > 1200, "full stage expands the same native viewport")
	var focus_button: Button = app.get("_expanded_focus")
	focus_button.pressed.emit()
	var key := InputEventKey.new()
	key.pressed = true
	key.unicode = "X".unicode_at(0)
	key.keycode = KEY_X
	root.push_input(key, true)
	_expect(app._get_native_input().text == "X", "expanded desktop label uses the same real native input")
	app._toggle_expanded()
	_expect(stage.size.x < 400, "return restores dashboard preview sizing")
	for fixture in range(1, 4):
		app._select_fixture(fixture)
		await process_frame
		var renderer: Control = app.get("_renderer")
		_expect(renderer != null and renderer.get_child_count() > 0 and stage.get_child_count() == 1, "fixture %d renders native controls" % fixture)
	app.queue_free()
	await process_frame
	if errors == 0:
		print("OpenUI native workspace checks passed.")
	quit(0 if errors == 0 else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		errors += 1
		push_error("Workspace test: " + message)
