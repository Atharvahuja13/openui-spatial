extends SceneTree
## Uses a disposable HOME verified before launching the scene.
## Run with the native renderer to exercise actual projected 3D pointer input.

const Workspace = preload("res://demo/workspace.tscn")
var _app: Node
var _pages: Control
var _frame: Control
var _panel: Node3D
var _failures := 0
var _snapshots := OS.get_environment("QA_SCREEN_DIR")
var _variant := OS.get_environment("QA_SIZE")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var expected := OS.get_environment("QA_HOME")
	if not expected.begins_with("/tmp/") or not OS.get_user_data_dir().begins_with(expected + "/"):
		push_error("The Rover guide test requires a disposable QA_HOME under /tmp and matching HOME.")
		quit(2)
		return
	var mode := OS.get_environment("GUIDE_TEST_MODE")
	var first_scene_error := change_scene_to_packed(Workspace)
	if first_scene_error != OK:
		push_error("Could not load the actual F5 workspace.")
		quit(2)
		return
	await scene_changed
	_install_refs()
	await _settle(8)
	if mode == "seen":
		var visible_build := _frame.visible and not _pages.visible
		_check(visible_build, "A fresh process with the same profile starts in Build")
		if visible_build:
			var guide := _app.get("_guide_entry") as Button
			_check(guide.text == "Rover guide" and guide.is_visible_in_tree(), "Returning users can reopen the guide from the toolbar")
		_finish()
		return
	_check(_pages.get("current_page") == "guide" and not _frame.visible and _pages.visible, "Actual F5 scene opens the optional full-page guide with Build hidden")
	var start := _pages.find_child("StartGuidedRover", true, false) as Button
	var back := _pages.find_child("FullPageBack", true, false) as Button
	if not is_instance_valid(start) or not is_instance_valid(back):
		_finish()
		return
	_check(_pages.size.is_equal_approx((_app as Control).size), "Guide covers the complete viewport")
	_check(root.gui_get_focus_owner() == start and back.text == "Skip to Build", "Start has initial keyboard focus and Skip is explicit")
	await _shot("rover-guide")
	await _click(back)
	_check(_frame.visible and not _pages.visible and not bool(_app.get("_expanded")), "Skip opens the real Build without launching a scene")
	_check(root.gui_get_focus_owner() == _app.get("_rover_launcher"), "Skipping a cold guide focuses the regular Start rover demo")
	var guide := _app.get("_guide_entry") as Button
	await _click(guide)
	_check(_pages.get("current_page") == "guide", "Build toolbar reopens the same guide")
	await _key(KEY_ESCAPE)
	_check(_frame.visible and root.gui_get_focus_owner() == guide, "Escape restores Build and the exact Rover guide opener")
	await _click(guide)
	await _key(KEY_ENTER)
	_check(bool(_app.get("_expanded")) and bool(_app.get("_guide_active")) and not _pages.visible, "Keyboard Start opens the real native mission with guide prompts")
	_panel = _app.get("_panel") as Node3D
	if not is_instance_valid(_panel):
		_finish()
		return
	var hint := _app.get("_mission_hint") as Label
	_check(hint.text.begins_with("1 / 3"), "Step 1 tells the player to write a note")
	var limit := Time.get_ticks_msec() + 10000
	var field: LineEdit
	while Time.get_ticks_msec() < limit:
		await process_frame
		field = _app.call("_get_native_input") as LineEdit
		if is_instance_valid(field) and _panel.call("is_streaming"):
			break
	_check(is_instance_valid(field) and _panel.call("is_streaming"), "Real field is available before replay completion")
	if not is_instance_valid(field):
		_finish()
		return
	var first_id := field.get_instance_id()
	await _click(_app.get("_expanded_focus") as Control)
	for letter in "Dune":
		await _key(letter.to_upper().unicode_at(0) as Key, letter.unicode_at(0))
	var rover := _panel.get_parent().get_node("ARES_Rover") as Node3D
	var note := rover.get_node("MissionNote3D") as Label3D
	_check(note.text.ends_with("Dune") and _panel.call("is_streaming") and hint.text.begins_with("2 / 3"), "Typing changes the actual 3D note midstream and advances Step 2")
	limit = Time.get_ticks_msec() + 12000
	while _panel.call("is_streaming") and Time.get_ticks_msec() < limit:
		await process_frame
	var persisted := _app.call("_get_native_input") as LineEdit
	_check(not _panel.call("is_streaming") and persisted.get_instance_id() == first_id and persisted.text == "Dune" and persisted.has_focus(), "The same note, field and focus survive later replay chunks")
	var initial_position := rover.position
	await _world_click("Engage drive")
	await create_timer(0.4).timeout
	_check(rover.position.distance_to(initial_position) > 0.01, "Drive moves actual rover geometry")
	var scanner := rover.get_node("RotatingScanner") as Node3D
	var initial_angle := scanner.rotation.y
	await _world_click("Start scan")
	await create_timer(0.2).timeout
	_check(absf(scanner.rotation.y - initial_angle) > 0.01 and hint.text.begins_with("3 / 3"), "Starting scan rotates the real scanner and advances Step 3")
	await _world_click("Park rover")
	await _world_click("Stop scan")
	var state: Dictionary = _panel.call("get_state")
	_check(not state.get("$drive_enabled", true) and not state.get("$scanner_enabled", true) and hint.text.begins_with("✓"), "Park and Stop update live state and complete the exercise")
	await _shot("guide-complete")
	await _click(_app.get("_expanded_back") as Control)
	_check(_frame.visible and not bool(_app.get("_expanded")) and root.gui_get_focus_owner() == guide, "Mission Back restores the original guide opener in Build")
	var regular := _app.get("_rover_launcher") as Button
	await _click(regular)
	_check(bool(_app.get("_expanded")) and not bool(_app.get("_guide_active")) and not hint.text.begins_with("1 / 3"), "Regular Start rover demo still launches without guide prompts")
	var preferences := ConfigFile.new()
	_check(preferences.load("user://flight_guide_v1.cfg") == OK and preferences.get_value("flight_guide","seen",false), "Skip persists only the guide preference")
	_finish()


func _install_refs() -> void:
	_app = current_scene
	_pages = _app.get("_pages") as Control
	_frame = _app.get("_frame") as Control


func _check(ok: bool, sentence: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", sentence])
	if not ok:
		_failures += 1


func _settle(count: int = 3) -> void:
	for i in count:
		await process_frame


func _shot(name: String) -> void:
	if _snapshots.is_empty():
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if not img.is_empty():
		img.save_png(_snapshots.path_join(_variant + "-" + name + ".png"))


func _click(control: Control) -> void:
	if not is_instance_valid(control):
		_check(false, "Expected clickable control")
		return
	await _point_click(control.get_global_rect().get_center())


func _point_click(point: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	root.push_input(move, true)
	await process_frame
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
		await _settle()


func _key(code: Key, chr: int = 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = chr
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await _settle()


func _world_click(caption: String) -> void:
	var renderer := _app.get("_renderer") as Control
	var control: Button
	for node in renderer.find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and (node as Button).text == caption:
			control = node as Button
			break
	if not is_instance_valid(control):
		_check(false, "Expected world-space " + caption)
		return
	var stage := _app.get("_stage") as Control
	var cam := _panel.get_parent().get_node("FieldCamera") as Camera3D
	var board_view := _panel.call("get_subviewport") as SubViewport
	var uv := control.get_global_rect().get_center() / Vector2(board_view.size)
	var board_size: Vector2 = _panel.get("panel_size")
	var local := Vector3((uv.x - .5) * board_size.x, (.5 - uv.y) * board_size.y, .03)
	await _point_click(stage.get_global_transform() * cam.unproject_position(_panel.to_global(local)))


func _finish() -> void:
	print("Native Rover guide %s · %d failure(s)." % [_variant, _failures])
	quit(0 if _failures == 0 else 1)
