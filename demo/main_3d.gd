extends Node3D

## Signature demo: a streamed rover field console rendered as native Controls on
## a world-space SubViewport. Its OpenUI state drives the rover in this scene.

const WorldPanelScript = preload("res://addons/openui_spatial/openui_world_panel_3d.gd")
const LunarArt = preload("res://demo/lunar_scene_art.gd")

var _panel: Node3D
var _rover: Node3D
var _wheels: Array[MeshInstance3D] = []
var _scanner_head: Node3D
var _scanner_light: OmniLight3D
var _mission_label: Label3D
var _stream_label: Label
var _elapsed := 0.0
var _drive_enabled := false
var _scanner_enabled := false
var _rover_base_z := 0.0


func _ready() -> void:
	_build_environment()
	_build_rover()
	_build_world_panel()
	_build_camera()
	_panel.state_changed.connect(_on_program_state_changed)
	var source_file := FileAccess.open("res://examples/rover_console.oui", FileAccess.READ)
	if source_file != null:
		await _stream_fixture(source_file.get_as_text())
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	if _drive_enabled:
		_rover.position.z = _rover_base_z + sin(_elapsed * 0.85) * 0.22
		for wheel in _wheels:
			wheel.rotate_object_local(Vector3.UP, delta * 4.2)
	else:
		_rover.position.z = move_toward(_rover.position.z, _rover_base_z, delta * 0.35)
	if _scanner_enabled and is_instance_valid(_scanner_head):
		_scanner_head.rotate_y(delta * 1.25)


func _build_environment() -> void:
	LunarArt.environment(self)


func _build_rover() -> void:
	var build := LunarArt.build_vehicle(self)
	_rover = build.rover
	_rover_base_z = _rover.position.z
	_wheels.assign(build.wheels)
	_scanner_head = build.scanner
	_scanner_light = build.light
	_mission_label = build.note


func _build_world_panel() -> void:
	_panel = WorldPanelScript.new()
	_panel.name = "OpenUIWorldPanel"
	_panel.panel_size = Vector2(2.22, 2.24)
	_panel.viewport_size = Vector2i(425, 385)
	_panel.position = Vector3(-1.74, 1.22, 1.05)
	add_child(_panel)
	LunarArt.panel_frame(_panel, _panel.panel_size)

	var label := Label.new()
	label.name = "ReplayLabel"
	label.text = "LOCAL REPLAY  /  GODOT UI"
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("#c0e4f2"))
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	label.position = Vector2(14.0, 352.0)
	label.size = Vector2(397.0, 23.0)
	_panel.get_subviewport().add_child(label)
	_stream_label = label


func _build_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "FieldCamera"
	camera.position = Vector3(0.0, 2.38, 6.25)
	camera.fov = 35.5
	add_child(camera)
	camera.look_at(Vector3(-.04, 1.00, 0.0), Vector3.UP)
	_panel.rotation = camera.rotation
	camera.current = true


func _stream_fixture(source: String) -> void:
	var cursor := 0
	var chunk_size := 24
	var first_render_hold := false
	_stream_label.text = "LOCAL REPLAY  /  STREAMING 0%"
	while cursor < source.length():
		var length := mini(chunk_size, source.length() - cursor)
		_panel.push_chunk(source.substr(cursor, length))
		cursor += length
		var progress := int(roundf(100.0 * float(cursor) / float(source.length())))
		_stream_label.text = "LOCAL REPLAY  /  STREAMING %d%%" % progress
		if not first_render_hold and not _panel.get_renderer().find_children("*", "LineEdit", true, false).is_empty():
			first_render_hold = true
			_stream_label.text = "TYPE FIELD NOTE  /  LOCAL REPLAY"
			# Leave a visible window for a person to interact with the first native
			# controls while the rest of the deterministic fixture is still pending.
			await get_tree().create_timer(2.5).timeout
		# Keep each source chunk on screen for a real frame so the native tree can
		# appear and update before the deterministic sample is complete.
		await get_tree().create_timer(0.06).timeout
	_panel.finish_stream()
	_stream_label.text = "LOCAL REPLAY  /  COMPLETE"
	_on_program_state_changed(_panel.get_state())


func _on_program_state_changed(state: Dictionary) -> void:
	_drive_enabled = bool(state.get("$drive_enabled", false))
	_scanner_enabled = bool(state.get("$scanner_enabled", false))
	if is_instance_valid(_mission_label):
		LunarArt.set_note(_mission_label, str(state.get("$mission_note", "")))
	if is_instance_valid(_scanner_light):
		_scanner_light.visible = _scanner_enabled
