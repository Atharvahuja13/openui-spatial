extends SceneTree

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: Node = (load("res://demo/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var panel: Variant = scene.get_node("OpenUIWorldPanel")
	var renderer: Variant = panel.get_renderer()
	var note_input: LineEdit

	for _frame in range(600):
		await process_frame
		note_input = _find_line_edit(renderer)
		if is_instance_valid(note_input) and panel.is_streaming():
			break

	_expect(is_instance_valid(panel.get_subviewport()), "the demo hosts the renderer in a SubViewport")
	var surface := panel.get_node("OpenUIWorldSurface") as MeshInstance3D
	_expect(is_instance_valid(surface) and surface.mesh is QuadMesh, "the SubViewport is mapped onto a 3D panel surface")
	_expect(is_instance_valid(note_input) and panel.is_streaming(), "native Controls render before the fixture replay completes")

	if is_instance_valid(note_input) and panel.is_streaming():
		var input_instance_id := note_input.get_instance_id()
		_expect(note_input.text == "South ridge sample", "the input starts with its full default value after streaming")
		note_input.grab_focus()
		var viewport: SubViewport = panel.get_subviewport()
		_expect(viewport.gui_get_focus_owner() == note_input, "the mission-note field accepts keyboard focus in the 3D panel viewport")
		note_input.text = "Crater mapped"
		note_input.text_changed.emit(note_input.text)
		await process_frame
		_expect(str(renderer.get_state().get("$mission_note", "")) == "Crater mapped", "typing updates OpenUI bound state during the live replay")
		var mission_label := scene.get_node("ARES_Rover/MissionNote3D") as Label3D
		_expect(mission_label.text == "FIELD NOTE  /  Crater mapped", "the same streamed input changes a label anchored in the 3D rover scene")
		_expect(panel.is_streaming(), "the bound 3D rover note changes while the fixture replay is still active")

		for _frame in range(600):
			if not panel.is_streaming():
				break
			await process_frame

		var surviving_input := _find_line_edit(renderer)
		_expect(not panel.is_streaming(), "the paced fixture replay eventually completes")
		_expect(is_instance_valid(surviving_input) and surviving_input.get_instance_id() == input_instance_id, "the focused native field keeps its identity through later tree updates")
		_expect(viewport.gui_get_focus_owner() == note_input, "keyboard focus survives the remaining stream chunks")
		_expect(str(renderer.get_state().get("$mission_note", "")) == "Crater mapped", "user-entered state survives the final stream snapshot")

		var drive_button := _find_button(renderer, "Engage drive")
		_expect(is_instance_valid(drive_button) and not drive_button.disabled, "the final native action becomes available after replay completion")
		if is_instance_valid(drive_button):
			drive_button.press()
			_expect(bool(renderer.get_state().get("$drive_enabled", false)), "the native drive action updates allowlisted OpenUI state")
	else:
		# Let startup settle so cleanup does not leave an async scene still running.
		for _frame in range(600):
			if not panel.is_streaming():
				break
			await process_frame

	scene.queue_free()
	await process_frame
	if _failures == 0:
		print("OpenUI Spatial 3D streaming checks passed (project-authored).")
		quit(0)
	else:
		push_error("%d OpenUI Spatial 3D streaming check(s) failed." % _failures)
		quit(1)


func _find_line_edit(parent: Node) -> LineEdit:
	for child in parent.get_children():
		if child is LineEdit:
			return child as LineEdit
		var nested := _find_line_edit(child)
		if is_instance_valid(nested):
			return nested
	return null


func _find_button(parent: Node, expected_text: String) -> Button:
	for child in parent.get_children():
		if child is Button and (child as Button).text == expected_text:
			return child as Button
		var nested := _find_button(child, expected_text)
		if is_instance_valid(nested):
			return nested
	return null


func _expect(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAILED: " + description)
