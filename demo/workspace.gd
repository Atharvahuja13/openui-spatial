extends Control

## Native build workspace. The 3D viewport and fixture parser are real outputs
## from the existing renderer, not decorative screenshots, a browser, or exports.

const RoverScene = preload("res://demo/main.tscn")
const Renderer = preload("res://addons/openui_spatial/openui_stream_renderer.gd")
const StudioGlow = preload("res://demo/workspace_glow.gdshader")
const CardArt = preload("res://demo/workspace_card_art.gd")
const FullPages = preload("res://demo/workspace_full_pages.gd")
const GUIDE_PREFS := "user://flight_guide_v1.cfg"
const DEFAULT_MISSION_NOTE := "South ridge sample"
const BASE := Vector2(1440, 900)
const STAGE_HOME := Rect2(624, 166, 382, 196)
const STAGE_EXPANDED := Rect2(20, 71, 1400, 804)


class WorkspaceOverlay extends ColorRect:
	var allows_stage := false

	func _has_point(point: Vector2) -> bool:
		return Rect2(Vector2.ZERO, size).has_point(point) and (not allows_stage or not Rect2(20, 71, 1400, 804).has_point(point))
const TEXT := Color("#f1efff")
const MUTED := Color("#a6a4bd")
const DIM := Color("#817f9a")
const LILAC := Color("#c2a0ff")
const CYAN := Color("#7bc9ff")
const MINT := Color("#87dfbf")
const FIXTURES = [
	["Rover field console", "World-space UI · streamed", "res://examples/rover_console.oui", "#a970ff", "ROVER  /  NATIVE 3D"],
	["Control dashboard", "Native controls · layout", "res://examples/basic_dashboard.oui", "#687fff", "DASHBOARD  /  NATIVE 2D"],
	["State & actions", "Inputs · local state", "res://tests/fixtures/state_action.oui", "#ab78f7", "STATE  /  NATIVE 2D"],
	["Postfix & data", "Expressions · runtime", "res://tests/fixtures/postfix_and_objects.oui", "#5bc8f1", "DATA  /  NATIVE 2D"],
]

var _frame: Control
var _stage: SubViewportContainer
var _view: SubViewport
var _scene: Node3D
var _panel: Node3D
var _renderer: Control
var _fixture_index := 0
var _active_title: Label
var _preview_badge: Label
var _output_status: Label
var _input_status: Label
var _target_status: Label
var _event_status: Label
var _progress_fill: ColorRect
var _focus_action: Button
var _tab_inputs := false
var _expanded := false
var _expanded_back: Button
var _expanded_focus: Button
var _mission_header: Control
var _mission_title: Label
var _mission_status: Label
var _mission_meter: Panel
var _mission_hint: Label
var _hidden_build_nodes: Array[CanvasItem] = []
var _overlay: WorkspaceOverlay
var _pages: Control
var _return_focus: Control
var _menu_cards: Array[Button] = []
var _guide_entry: Button
var _rover_launcher: Button
var _guide_active := false
var _guide_note_changed := false
var _guide_drove := false
var _guide_scanned := false
var _guide_finished := false
var _font := SystemFont.new()
var _heavy := SystemFont.new()
var _mono := SystemFont.new()


func _ready() -> void:
	_font.font_names = PackedStringArray(["Inter", "Helvetica Neue", "Arial"])
	_heavy.font_names = _font.font_names
	_heavy.font_weight = 700
	_mono.font_names = PackedStringArray(["SF Mono", "Menlo", "DejaVu Sans Mono"])
	_frame = Control.new()
	_frame.name = "WorkspaceFrame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_frame.size = BASE
	_build_chrome()
	_build_hero()
	_build_examples()
	_build_bottom()
	_build_inspector()
	_build_overlay()
	_pages = FullPages.new()
	_pages.configure(_frame, Callable(), _pick_fixture_full)
	_pages.guide_started.connect(_start_guided_rover)
	_pages.guide_closed.connect(_remember_guide)
	add_child(_pages)
	resized.connect(_fit_window)
	_fit_window()
	_select_fixture(0)
	_offer_first_run_guide.call_deferred()


func _offer_first_run_guide() -> void:
	if get_tree().current_scene != self:
		return
	var preferences := ConfigFile.new()
	if preferences.load(GUIDE_PREFS) != OK or not bool(preferences.get_value("flight_guide", "seen", false)):
		_show_guide()


func _remember_guide() -> void:
	var preferences := ConfigFile.new()
	preferences.set_value("flight_guide", "seen", true)
	if not is_instance_valid(get_viewport().gui_get_focus_owner()) and _rover_launcher.is_visible_in_tree():
		_rover_launcher.grab_focus()
	var save_error := preferences.save(GUIDE_PREFS)
	if save_error != OK:
		push_warning("OpenUI Spatial could not save its first-run guide setting.")


func _show_guide() -> void:
	_open_page("guide")


func _fit_window() -> void:
	var ratio: float = minf(size.x / BASE.x, size.y / BASE.y)
	if ratio <= 0.0:
		return
	_frame.scale = Vector2.ONE * ratio
	_frame.position = (size - BASE * ratio) * .5


func _build_chrome() -> void:
	_glow(_frame, Rect2(0, 0, 1440, 900), 0)
	var top := _panel_box(_frame, Rect2(0, 0, 1440, 67), "#0a0a15", "#161527", 0)
	_glow(top, Rect2(23, 13, 39, 39), 4)
	_label(top, "›_", Rect2(32, 17, 28, 27), 22, Color("#110b2b"), true)
	_label(top, "OpenUI", Rect2(75, 13, 118, 39), 29, TEXT, true)
	_label(top, "SPATIAL", Rect2(182, 19, 74, 29), 11, DIM, true, true)
	_button(top, "⌘   Build", Rect2(321, 12, 106, 42), _close_overlay, "active")
	_button(top, "Explore", Rect2(445, 12, 91, 42), _show_examples, "plain")
	_button(top, "Components", Rect2(548, 12, 115, 42), _show_components, "plain")
	_button(top, "Fixtures", Rect2(679, 12, 95, 42), _show_examples, "plain")
	_button(top, "Docs", Rect2(786, 12, 77, 42), _show_docs, "plain")
	_guide_entry = _button(top, "Rover guide", Rect2(871, 12, 112, 42), _show_guide, "soft")
	_guide_entry.name = "OpenFlightGuide"
	_button(top, "Fixture source  ↗", Rect2(1137, 13, 170, 40), _show_source, "soft")
	_chrome_chip(top, "●", "LOCAL", Rect2(1323, 13, 94, 40), MINT)

	_panel_box(_frame, Rect2(0, 67, 218, 833), "#0b0b16", "#17172a", 0)
	_label(_frame, "Workspace", Rect2(20, 86, 181, 24), 15, MUTED)
	_button(_frame, "◇   Spatial Workspace", Rect2(15, 117, 188, 38), _close_overlay, "soft", true)
	var items = [
		["⌘   Build", _close_overlay], ["◴   Examples", _show_examples], ["◇   Components", _show_components],
		["▤   Fixture source", _show_source], ["◈   Render targets", _show_targets], ["▱   Documentation", _show_docs]]
	for i in range(items.size()):
		_button(_frame, items[i][0], Rect2(15, 180 + i * 42, 188, 37), items[i][1], "active" if i == 0 else "plain", true)
	_line(_frame, Rect2(21, 445, 178, 1), "#232037")
	_label(_frame, "Workspace examples", Rect2(20, 461, 183, 24), 15, TEXT, true)
	for i in range(3):
		var y: int = 500 + i * 53
		var pick := _button(_frame, "", Rect2(13, y, 191, 46), _select_fixture.bind(i), "plain")
		pick.accessibility_name = str(FIXTURES[i][0])
		var badge := _panel_box(pick, Rect2(6, 6, 33, 33), "#201b37", "#3b2c5d", 8)
		_label(badge, ["◈", "▤", "◉"][i], Rect2(9, 6, 22, 20), 16, Color(FIXTURES[i][3]))
		_label(pick, FIXTURES[i][0], Rect2(48, 4, 139, 21), 13, TEXT, true)
		_label(pick, ["Streamed 3D", "Native controls", "State bindings"][i], Rect2(48, 24, 139, 18), 11, DIM)
	var footer := _panel_box(_frame, Rect2(15, 730, 188, 142), "#151022", "#554075", 17)
	var gl := _glow(footer, Rect2(1, 1, 186, 140), 3, Color("#8659ff"))
	gl.modulate.a = 0.70
	_label(footer, "Native by design.", Rect2(17, 17, 158, 26), 17, TEXT, true)
	_label(footer, "One OpenUI source.\nReal Godot controls.", Rect2(17, 49, 163, 44), 13, Color("#c8bde5"))


func _build_hero() -> void:
	var hero := _panel_box(_frame, Rect2(231, 80, 914, 367), "#121126", "#41305f", 22)
	_glow(hero, Rect2(1, 1, 912, 365), 1)
	_chrome_chip(hero, "◇", "GODOT BUILD WORKSPACE", Rect2(29, 33, 222, 26), LILAC, true)
	_label(hero, "Design interfaces", Rect2(30, 71, 397, 54), 41, TEXT, true)
	_label(hero, "for 3D worlds.", Rect2(30, 120, 388, 53), 41, Color("#b28cff"), true)
	_label(hero, "Stream OpenUI into native Godot controls.\nTry an input before the stream finishes\nand watch the rover respond in 3D.", Rect2(32, 186, 355, 80), 17, Color("#c0bcd7"))
	_rover_launcher = _primary(hero, "▶   Start rover demo", Rect2(30, 283, 200, 42), _start_rover_demo)
	_rover_launcher.name = "StartRoverDemo"
	_button(hero, "⌘   View source", Rect2(240, 283, 132, 42), _show_source, "soft")
	var screen := _panel_box(hero, Rect2(391, 56, 386, 229), "#0b1625", "#aa71fb", 13)
	screen.clip_contents = true
	var screen_bar := _panel_box(screen, Rect2(1, 1, 384, 29), "#262044", "#3f2f60", 8)
	_label(screen_bar, "●  ●  ●", Rect2(11, 3, 58, 22), 11, LILAC)
	_preview_badge = _label(screen_bar, "ROVER  /  NATIVE 3D", Rect2(76, 3, 203, 22), 10, TEXT, true, true)
	_button(screen_bar, "↗  Expand", Rect2(288, 0, 91, 28), _toggle_expanded, "plain")
	_stage = SubViewportContainer.new()
	_stage.name = "NativePreviewContainer"
	_stage.stretch = true
	_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.add_child(_stage)
	_place(_stage, Rect2(624, 166, 382, 196))
	_view = SubViewport.new()
	_view.name = "NativePreview"
	_view.size = Vector2i(382, 196)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.physics_object_picking = true
	_view.world_3d = World3D.new()
	_view.msaa_3d = Viewport.MSAA_2X
	_stage.add_child(_view)
	_line(hero, Rect2(777, 117, 28, 1), "#7d6bd2")
	_line(hero, Rect2(798, 92, 1, 124), "#6555b9")
	for i in range(3):
		_line(hero, Rect2(798, 93 + i * 61, 13, 1), "#8a6dde")
	_chrome_chip(hero, "◈", "Godot", Rect2(808, 77, 90, 34), LILAC)
	_chrome_chip(hero, "⇢", "Stream", Rect2(808, 138, 90, 34), CYAN)
	_chrome_chip(hero, "◉", "3D Scene", Rect2(808, 199, 90, 34), LILAC)
	_focus_action = _button(hero, "⌨   Focus streamed input", Rect2(426, 301, 188, 32), _focus_native_input, "soft")
	_button(hero, "↗   Full stage", Rect2(625, 301, 111, 32), _toggle_expanded, "plain")


func _build_examples() -> void:
	var section := _panel_box(_frame, Rect2(231, 460, 914, 213), "#0e0e1c", "#2d2446", 19)
	_label(section, "Start from an example", Rect2(20, 12, 381, 27), 21, TEXT, true)
	_button(section, "Browse fixtures  ›", Rect2(751, 8, 145, 34), _show_examples, "plain")
	for i in range(FIXTURES.size()):
		var tone := Color(FIXTURES[i][3])
		var tile := _button(section, "", Rect2(20 + i * 220, 48, 210, 145), _select_fixture.bind(i), "soft")
		tile.accessibility_name = str(FIXTURES[i][0])
		tile.name = "FixtureTile%d" % i
		_menu_cards.append(tile)
		_glow(tile, Rect2(10, 10, 190, 85), 2, tone)
		var art := CardArt.new()
		art.motif = i
		art.pigment = tone
		tile.add_child(art)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(art, Rect2(10, 10, 190, 85))
		_label(tile, FIXTURES[i][0], Rect2(13, 101, 186, 22), 15, TEXT, true)
		_label(tile, FIXTURES[i][1], Rect2(13, 123, 187, 16), 11, MUTED)


func _build_bottom() -> void:
	var recent := _panel_box(_frame, Rect2(231, 686, 487, 186), "#0f101e", "#33284a", 19)
	_label(recent, "Workspace projects", Rect2(20, 14, 336, 25), 20, TEXT, true)
	for i in range(3):
		var row := _button(recent, "", Rect2(14, 48 + i * 40, 459, 35), _select_fixture.bind(i), "plain")
		row.accessibility_name = str(FIXTURES[i][0])
		_chrome_chip(row, ["◈", "▤", "◉"][i], "", Rect2(4, 4, 27, 27), LILAC)
		_label(row, FIXTURES[i][0], Rect2(43, 5, 258, 25), 14, TEXT)
		_label(row, ["Native 3D", "Native 2D", "Local state"][i], Rect2(321, 5, 97, 25), 12, MUTED)
		_label(row, "›", Rect2(429, 3, 20, 27), 20, LILAC)
	var actions := _panel_box(_frame, Rect2(730, 686, 415, 186), "#10101f", "#33284a", 19)
	_label(actions, "Quick actions", Rect2(18, 14, 330, 25), 20, TEXT, true)
	var tiles = [["▶", "Run replay", _restart_fixture], ["⌘", "Read source", _show_source],
		["◇", "Components", _show_components], ["↗", "Full stage", _toggle_expanded]]
	for i in range(tiles.size()):
		var tile := _button(actions, "", Rect2(17 + i * 97, 55, 89, 106), tiles[i][2], "soft")
		tile.accessibility_name = str(tiles[i][1])
		var glyph := _label(tile, tiles[i][0], Rect2(0, 13, 89, 34), 28, LILAC)
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var caption := _label(tile, tiles[i][1], Rect2(0, 57, 89, 25), 12, TEXT)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_inspector() -> void:
	var targets := _panel_box(_frame, Rect2(1157, 80, 269, 303), "#0e0e1b", "#3d2c58", 20)
	_label(targets, "Render Targets", Rect2(16, 15, 187, 30), 19, TEXT, true)
	_button(targets, "Inspect", Rect2(196, 13, 60, 32), _show_targets, "plain")
	var target := _panel_box(targets, Rect2(14, 62, 241, 57), "#18142a", "#432e66", 12)
	_chrome_chip(target, "◈", "", Rect2(10, 11, 34, 34), LILAC)
	_label(target, "Godot Native", Rect2(52, 8, 156, 23), 15, TEXT, true)
	_label(target, "Desktop runtime", Rect2(52, 29, 156, 19), 12, MUTED)
	_label(target, "●", Rect2(211, 16, 20, 24), 14, MINT)
	_label(targets, "OUTPUT SURFACES", Rect2(17, 131, 233, 20), 10, DIM, true, true)
	_capability(targets, Rect2(14, 158, 241, 36), "▤", "Native Controls", "2D")
	_capability(targets, Rect2(14, 200, 241, 36), "◈", "World-space panel", "3D")
	_capability(targets, Rect2(14, 242, 241, 36), "⇢", "Fixture replay", "Local")

	var build := _panel_box(_frame, Rect2(1157, 396, 269, 375), "#0f0f1d", "#3b2d52", 20)
	_chrome_chip(build, "›_", "", Rect2(15, 16, 34, 34), LILAC)
	_label(build, "Build & Run", Rect2(60, 17, 178, 28), 19, TEXT, true)
	_button(build, "", Rect2(14, 61, 241, 42), _show_examples, "soft").accessibility_name = "Choose an OpenUI fixture"
	_active_title = _label(build, "", Rect2(25, 68, 201, 27), 14, TEXT)
	_label(build, "⌄", Rect2(228, 65, 26, 33), 16, MUTED)
	_primary(build, "▶   Run in Godot", Rect2(14, 117, 241, 44), _restart_fixture)
	_line(build, Rect2(18, 179, 231, 1), "#252137")
	_target_status = _label(build, "●   Native runtime active", Rect2(19, 190, 233, 28), 13, MINT)
	_output_status = _label(build, "●   Waiting for local fixture", Rect2(19, 226, 234, 25), 13, LILAC)
	_line(build, Rect2(20, 263, 226, 3), "#29213e")
	_progress_fill = _line(build, Rect2(20, 263, 1, 3), "#a779ff")
	_input_status = _label(build, "", Rect2(19, 278, 232, 27), 12, MUTED)
	_event_status = _label(build, "", Rect2(19, 307, 232, 22), 11, CYAN)
	_event_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label(build, "LOCAL FIXTURES  /  NO NETWORK", Rect2(19, 341, 235, 21), 10, DIM, true, true)


func _capability(parent: Control, box: Rect2, symbol: String, title: String, hint: String) -> void:
	var panel := _panel_box(parent, box, "#151426", "#222139", 8)
	_label(panel, symbol, Rect2(12, 4, 29, 27), 15, LILAC)
	_label(panel, title, Rect2(42, 4, 145, 27), 13, TEXT)
	_label(panel, hint, Rect2(194, 4, 44, 27), 11, MUTED)


func _build_overlay() -> void:
	_overlay = WorkspaceOverlay.new()
	_overlay.name = "WorkspaceOverlay"
	_overlay.color = Color("#080713e8")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.add_child(_overlay)
	_place(_overlay, Rect2(0, 0, 1440, 900))
	_overlay.hide()
	_mission_header = _panel_box(_overlay, Rect2(0, 0, BASE.x, 64), "#10151e", "#263441", 0)
	_expanded_back = _button(_mission_header, "‹  Back to Build", Rect2(20, 12, 155, 40), _toggle_expanded, "soft")
	_label(_mission_header, "OPENUI SPATIAL", Rect2(196, 12, 140, 18), 11, Color("#a8bfd3"), true, true)
	_mission_title = _label(_mission_header, "Lunar rover controls", Rect2(195, 30, 360, 25), 19, Color("#e9f2fa"), true)
	_mission_hint = _label(_mission_header, "Type a field note to update the rover.", Rect2(566, 15, 363, 35), 13, MUTED)
	_mission_status = _label(_mission_header, "●  LOCAL REPLAY", Rect2(915, 9, 278, 35), 15, MINT, true, true)
	var meter_track := _panel_box(_mission_header, Rect2(915, 46, 267, 4), "#344453", "#344453", 2)
	_mission_meter = _panel_box(meter_track, Rect2(0, 0, 267, 4), "#92e7db", "#92e7db", 2)
	_expanded_focus = _button(_mission_header, "⌨  Focus scene input", Rect2(1210, 12, 210, 40), _focus_native_input, "soft")
	_mission_header.hide()


func _open_page(kind: String) -> void:
	if _expanded:
		_toggle_expanded()
	_pages.open_page(kind, str(FIXTURES[_fixture_index][0]), str(FIXTURES[_fixture_index][2]), FIXTURES)


func _close_overlay() -> void:
	if is_instance_valid(_pages):
		_pages.close_page()
	if _expanded:
		_toggle_expanded()
	if is_instance_valid(_overlay):
		_overlay.hide()


func _show_source() -> void:
	_open_page("source")


func _show_docs() -> void:
	_open_page("docs")


func _show_components() -> void:
	_open_page("components")


func _show_targets() -> void:
	_open_page("targets")


func _show_examples() -> void:
	_open_page("fixtures")


func _pick_fixture_full(index: int) -> void:
	_select_fixture(index)
	_toggle_expanded()


func _toggle_expanded() -> void:
	if not _expanded:
		_return_focus = get_viewport().gui_get_focus_owner()
	_expanded = not _expanded
	_tab_inputs = false
	_overlay.visible = _expanded
	_overlay.color = Color("#0a0f16") if _expanded else Color("#080713e8")
	_overlay.allows_stage = _expanded
	_mission_header.visible = _expanded
	_stage.z_index = 4 if _expanded else 0
	_place(_stage, STAGE_EXPANDED if _expanded else STAGE_HOME)
	if _expanded:
		_hidden_build_nodes.clear()
		for entry in _frame.get_children():
			var item := entry as CanvasItem
			if item and item != _overlay and item != _stage and item.visible:
				_hidden_build_nodes.append(item)
				item.hide()
		_mission_title.text = "Ares · Lunar rover console" if _fixture_index == 0 else str(FIXTURES[_fixture_index][0])
		_mission_hint.visible = _fixture_index == 0
		_refresh_mission_hint()
		_expanded_back.grab_focus()
	else:
		for item in _hidden_build_nodes:
			if is_instance_valid(item):
				item.show()
		_hidden_build_nodes.clear()
		_guide_active = false
		if is_instance_valid(_return_focus):
			_return_focus.grab_focus()
			_return_focus = null


func _start_rover_demo() -> void:
	_select_fixture(0)
	_toggle_expanded()


func _start_guided_rover() -> void:
	# The guide enters the exact same fixture and 3D scene as the regular demo.
	_start_rover_demo()
	_guide_active = true
	_guide_note_changed = false
	_guide_drove = false
	_guide_scanned = false
	_guide_finished = false
	_refresh_mission_hint()


func _refresh_mission_hint() -> void:
	if not _guide_active:
		_mission_hint.text = "Type a field note to update the rover."
	elif _guide_finished:
		_mission_hint.text = "✓  Field exercise complete. Back to Build to explore."
	elif not _guide_note_changed:
		_mission_hint.text = "1 / 3   Focus scene input and write a field note."
	elif not (_guide_drove and _guide_scanned):
		_mission_hint.text = "2 / 3   Engage drive and start scan."
	else:
		_mission_hint.text = "3 / 3   Park the rover and stop scan."


func _restart_fixture() -> void:
	_select_fixture(_fixture_index)


func _select_fixture(index: int) -> void:
	if index < 0 or index >= FIXTURES.size():
		return
	_close_overlay()
	_fixture_index = index
	_tab_inputs = false
	for child in _view.get_children():
		child.free()
	_scene = null
	_panel = null
	_renderer = null
	_active_title.text = FIXTURES[index][0]
	_preview_badge.text = FIXTURES[index][4]
	_input_status.text = "Reading local scene…"
	_event_status.text = "—"
	for i in range(_menu_cards.size()):
		_apply_button_style(_menu_cards[i], "active" if i == index else "soft")
	if index == 0:
		_scene = RoverScene.instantiate()
		_view.add_child(_scene)
		_panel = _scene.get_node("OpenUIWorldPanel")
		_renderer = _panel.get_renderer()
		_panel.state_changed.connect(_show_state)
		_target_status.text = "●   Native 3D runtime active"
	else:
		var host := ColorRect.new()
		host.name = "NativeControlStage"
		host.color = Color("#12172a")
		_view.add_child(host)
		host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var scroll := ScrollContainer.new()
		scroll.name = "NativeFixtureScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		host.add_child(scroll)
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
		_renderer = Renderer.new()
		scroll.add_child(_renderer)
		var text := FileAccess.get_file_as_string(FIXTURES[index][2])
		_renderer.state_changed.connect(_show_state)
		_renderer.set_response(text, true)
		var content := _renderer.get_child(0) as Control if _renderer.get_child_count() else null
		if is_instance_valid(content):
			var reflow := _measure_fixture.bind(_renderer, content)
			content.minimum_size_changed.connect(reflow, CONNECT_DEFERRED)
			reflow.call_deferred()
		_preview_badge.text = "NATIVE 2D  /  SCROLL PREVIEW"
		_target_status.text = "●   Native 2D runtime active"
		_event_status.text = "Local fixture rendered" if not text.is_empty() else "Fixture source unavailable"



func _measure_fixture(renderer: Control, content: Control) -> void:
	if is_instance_valid(renderer) and is_instance_valid(content) and renderer == _renderer:
		renderer.custom_minimum_size.y = ceilf(content.get_combined_minimum_size().y)

func _show_state(state: Dictionary) -> void:
	if state.has("$mission_note"):
		var note := str(state["$mission_note"])
		_event_status.text = "Rover note: " + note
		if _guide_active:
			var driving := bool(state.get("$drive_enabled", false))
			var scanning := bool(state.get("$scanner_enabled", false))
			_guide_note_changed = _guide_note_changed or (not note.strip_edges().is_empty() and note != DEFAULT_MISSION_NOTE)
			_guide_drove = _guide_drove or driving
			_guide_scanned = _guide_scanned or scanning
			_guide_finished = _guide_finished or (_guide_note_changed and _guide_drove and _guide_scanned and not driving and not scanning)
			_refresh_mission_hint()
	elif not state.is_empty():
		var key := str(state.keys()[0])
		_event_status.text = "%s: %s" % [key.trim_prefix("$"), str(state[key])]


func _process(_delta: float) -> void:
	if not is_instance_valid(_renderer):
		return
	var active_input := _get_native_input()
	var focus_target := _native_focus_target()
	_focus_action.disabled = focus_target == null
	_expanded_focus.disabled = focus_target == null
	_focus_action.text = "⌨   Focus streamed input" if _fixture_index == 0 else ("⌨   Focus native input" if active_input else "⌨   Focus fixture controls")
	_expanded_focus.text = "⌨   Focus scene input" if active_input or _fixture_index == 0 else "⌨   Focus fixture controls"
	var streaming: bool = is_instance_valid(_panel) and _panel.is_streaming()
	var progress := 1.0
	if streaming:
		var status := _panel.get_subviewport().get_node("ReplayLabel") as Label
		var status_text := status.text
		if status_text.ends_with("%"):
			progress = float(status_text.get_slice(" ", status_text.get_slice_count(" ") - 1).trim_suffix("%")) / 100.0
		else:
			progress = _progress_fill.size.x / 226.0
	_output_status.text = "●   Streaming local fixture" if streaming else "✓   Local fixture rendered"
	_mission_status.text = ("STREAMING  %d%%" % roundi(progress * 100.0)) if streaming else "LOCAL REPLAY  ·  READY"
	_mission_status.add_theme_color_override("font_color", Color("#ffe8a6") if streaming else MINT)
	_mission_meter.size.x = maxf(1.0, progress * 267.0)
	_output_status.add_theme_color_override("font_color", LILAC if streaming else MINT)
	_input_status.text = "Native input focused" if _tab_inputs else ("Type a field note" if active_input and _fixture_index == 0 else ("Native input ready" if active_input else ("Fixture controls ready" if focus_target else "Control tree mounted")))
	_progress_fill.size.x = maxf(1.0, progress * 226.0)


func _get_native_input() -> LineEdit:
	if not is_instance_valid(_renderer):
		return null
	var fields := _renderer.find_children("*", "LineEdit", true, false)
	return fields[0] as LineEdit if not fields.is_empty() else null


func _native_focus_target() -> Control:
	var field := _get_native_input()
	if is_instance_valid(field):
		return field
	if _fixture_index != 0 and is_instance_valid(_renderer):
		for node in _renderer.find_children("*", "BaseButton", true, false):
			var button := node as BaseButton
			if button.is_visible_in_tree() and not button.disabled and button.focus_mode != Control.FOCUS_NONE:
				return button
	return null


func _focus_native_input() -> void:
	var target := _native_focus_target()
	if not is_instance_valid(target):
		return
	_focus_action.release_focus()
	_expanded_focus.release_focus()
	target.grab_focus()
	if target is LineEdit:
		(target as LineEdit).select_all()
	_tab_inputs = true


func _cycle_focus(scope: Control, backwards: bool) -> void:
	var available: Array[Control] = []
	for entry in scope.find_children("*", "Control", true, false):
		var control := entry as Control
		if control.focus_mode != Control.FOCUS_NONE and control.is_visible_in_tree() and not (control is BaseButton and control.disabled):
			available.append(control)
	if available.is_empty():
		return
	var active := available.find(get_viewport().gui_get_focus_owner())
	var index := posmod(active + (1 if not backwards else -1), available.size()) if active >= 0 else (available.size() - 1 if backwards else 0)
	available[index].grab_focus()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		if _expanded and not _tab_inputs:
			_cycle_focus(_overlay, event.shift_pressed)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if (is_instance_valid(_pages) and _pages.visible) or _overlay.visible:
			_close_overlay()
		elif _tab_inputs:
			_tab_inputs = false
			var target := _native_focus_target()
			if is_instance_valid(target):
				var inner_view := target.get_viewport()
				var focused := inner_view.gui_get_focus_owner()
				if is_instance_valid(focused):
					focused.release_focus()
			if _fixture_index != 0:
				_focus_action.grab_focus()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and _tab_inputs:
		if not _focus_action.get_global_rect().has_point(event.position) and not (_expanded and _expanded_focus.get_global_rect().has_point(event.position)):
			_tab_inputs = false
	if event is InputEventKey and _tab_inputs and (_expanded or not _overlay.visible):
		var target := _native_focus_target()
		if is_instance_valid(target) and is_instance_valid(target.get_viewport().gui_get_focus_owner()):
			target.get_viewport().push_input(event.duplicate(), true)
			get_viewport().set_input_as_handled()


func _place(node: Control, box: Rect2) -> void:
	node.position = box.position
	node.size = box.size


func _style(fill: String, border: String, corner: int, border_size := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(fill)
	box.border_color = Color(border)
	box.set_border_width_all(border_size)
	box.set_corner_radius_all(corner)
	box.anti_aliasing = true
	return box


func _panel_box(parent: Control, rect: Rect2, fill: String, border: String, corner: int) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _style(fill, border, corner))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	_place(panel, rect)
	return panel


func _glow(parent: Control, rect: Rect2, treatment: int, tint := Color("#996aff")) -> ColorRect:
	var graphic := ColorRect.new()
	var mat := ShaderMaterial.new()
	mat.shader = StudioGlow
	mat.set_shader_parameter("treatment", treatment)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("dimensions", rect.size)
	graphic.material = mat
	graphic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(graphic)
	_place(graphic, rect)
	return graphic


func _line(parent: Control, rect: Rect2, fill: String) -> ColorRect:
	var node := ColorRect.new()
	node.color = Color(fill)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	_place(node, rect)
	return node


func _label(parent: Control, value: String, rect: Rect2, points: int, color: Color, bold := false, mono := false) -> Label:
	var label := Label.new()
	label.text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _mono if mono else (_heavy if bold else _font))
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	_place(label, rect)
	return label


func _button(parent: Control, value: String, rect: Rect2, callback: Callable, tone := "soft", left := false) -> Button:
	var button := Button.new()
	button.text = value
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _heavy if tone == "active" else _font)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", DIM)
	if left:
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_apply_button_style(button, tone)
	parent.add_child(button)
	_place(button, rect)
	button.pressed.connect(callback)
	return button


func _apply_button_style(button: Button, tone: String) -> void:
	var base := _style("#19162b", "#33284c", 11)
	var hover := _style("#28203f", "#66528f", 11)
	var pressed := _style("#342651", "#9971d2", 11)
	if tone == "plain":
		base = _style("#00000000", "#00000000", 10)
	elif tone == "active":
		base = _style("#35215d", "#5e3c9c", 11)
		hover = _style("#4b2c79", "#9b72ed", 11)
	elif tone == "gradient":
		base = _style("#00000000", "#00000000", 11)
		hover = _style("#ffffff14", "#dbd1fa88", 11)
	var focus := _style("#00000000", "#c5a7ff", 11, 2)
	for style in [base, hover, pressed, focus]:
		style.content_margin_left = 12.0
		style.content_margin_right = 12.0
	button.add_theme_stylebox_override("normal", base)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", _style("#141322", "#2b283b", 11))


func _primary(parent: Control, title: String, rect: Rect2, callback: Callable) -> Button:
	_glow(parent, rect, 4)
	var button := _button(parent, title, rect, callback, "gradient")
	button.add_theme_font_override("font", _heavy)
	return button


func _chrome_chip(parent: Control, icon: String, value: String, rect: Rect2, pigment: Color, micro := false) -> Panel:
	var chip := _panel_box(parent, rect, "#211733", "#463163", roundi(rect.size.y * .32))
	var inset := 7.0 if value.is_empty() else 10.0
	var symbol := _label(chip, icon, Rect2(inset, 0, 18, rect.size.y), 15, pigment)
	if value.is_empty():
		symbol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(symbol, Rect2(0, 0, rect.size.x, rect.size.y))
	else:
		_label(chip, value, Rect2(29, 0, rect.size.x - 33, rect.size.y), 10 if micro else 12, pigment, true, micro)
	return chip
