extends Control
## A page that replaces (rather than overlays) the Build workspace.
## This utility reads authored source/docs; only the host may load a fixture.

signal page_changed(kind: String)
signal guide_started
signal guide_closed

const Registry = preload("res://addons/openui_spatial/openui_component_registry.gd")
const HEADS = {
	"guide": ["Drive a lunar rover", "A short hands-on guide on the actual lunar terrain.", "01", "ROVER GUIDE"],
	"docs": ["Documentation", "Run the local demo, use the renderer, and check its boundaries.", "01", "GUIDE"],
	"components": ["Native components", "Inspect the component schemas that the Godot host actually registers.", "02", "REGISTRY"],
	"fixtures": ["Example fixtures", "Four authored OpenUI programs. Open one in its full interactive view.", "03", "EXAMPLES"],
	"source": ["Fixture source", "Inspect the exact OpenUI source for this example. Changes aren’t written here.", "04", "SOURCE"],
	"targets": ["Render targets", "One local runtime with two native Godot output surfaces.", "05", "RUNTIME"],
	"registry": ["Component registry source", "Inspect the host registration code used by the native renderer.", "02", "SOURCE"],
}
const NAV = [
	["docs", "Documentation", "01"], ["components", "Components", "02"],
	["fixtures", "Examples", "03"], ["source", "Fixture source", "04"],
	["targets", "Render targets", "05"],
]
const TEXT := Color("#f0effd")
const MUTED := Color("#b5b3ce")
const DIM := Color("#9492b1")
const VIOLET := Color("#c4a7ff")
const AQUA := Color("#91e3cf")
const BASE := Color("#0d0d19")

var current_page := ""
var _layout: Control
var _on_back: Callable
var _pick_fixture: Callable
var _fixture_title := ""
var _fixture_path := ""
var _fixtures: Array = []
var _previous_focus: WeakRef
var _back: Button
var _guide_start: Button
var _guide_steps: GridContainer
var _rail: PanelContainer
var _nav: Dictionary = {}
var _narrow_nav: OptionButton
var _context_title: Label
var _current_title: Label
var _subhead: Label
var _breadcrumbs: Label
var _route_number: Label
var _reading_area: VBoxContainer
var _font := SystemFont.new()
var _strong := SystemFont.new()
var _mono := SystemFont.new()


func configure(layout: Control, on_back: Callable, pick_fixture: Callable) -> void:
	_layout = layout
	_on_back = on_back
	_pick_fixture = pick_fixture


func _ready() -> void:
	name = "FullWorkspacePages"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font.font_names = PackedStringArray(["Inter", "Helvetica Neue", "Arial"])
	_strong.font_names = _font.font_names
	_strong.font_weight = 700
	_mono.font_names = PackedStringArray(["SF Mono", "Menlo", "DejaVu Sans Mono"])
	_build_shell()
	resized.connect(_check_width)
	_check_width()
	hide()


func open_page(kind: String, fixture_title: String = "", fixture_path: String = "", fixtures: Array = []) -> void:
	if not HEADS.has(kind):
		return
	if not fixtures.is_empty():
		_fixtures = fixtures.duplicate(true)
	if not fixture_title.is_empty():
		_fixture_title = fixture_title
	if not fixture_path.is_empty():
		_fixture_path = fixture_path
	if current_page.is_empty():
		var focus := get_viewport().gui_get_focus_owner()
		_previous_focus = weakref(focus) if is_instance_valid(focus) else null
		if is_instance_valid(_layout):
			_layout.hide()
	current_page = kind
	_update_chrome()
	_render_body()
	show()
	_check_width()
	if kind == "guide" and is_instance_valid(_guide_start):
		_guide_start.grab_focus()
	elif is_instance_valid(_back):
		_back.grab_focus()
	page_changed.emit(current_page)


func close_page() -> void:
	if current_page.is_empty():
		return
	var was_guide := current_page == "guide"
	current_page = ""
	hide()
	if is_instance_valid(_layout):
		_layout.show()
	if _previous_focus:
		var focus := _previous_focus.get_ref() as Control
		if is_instance_valid(focus) and focus.is_visible_in_tree():
			focus.grab_focus()
	_previous_focus = null
	page_changed.emit("")
	if was_guide:
		guide_closed.emit()
	if _on_back.is_valid():
		_on_back.call()


func _build_shell() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = BASE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var viewport := VBoxContainer.new()
	viewport.add_theme_constant_override("separation", 0)
	add_child(viewport)
	viewport.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var top := _panel("#0a0a15", "#29223f", 0)
	top.custom_minimum_size.y = 66
	viewport.add_child(top)
	var top_pad := _pad(top, 22, 11, 22, 11)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 14)
	top_pad.add_child(toolbar)
	_back = _action(toolbar, "‹  Back to Build", close_page, "emphasis")
	_back.name = "FullPageBack"
	_back.custom_minimum_size = Vector2(146, 42)
	var mark := _panel("#422b78", "#7d60be", 8)
	mark.custom_minimum_size = Vector2(36, 36)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toolbar.add_child(mark)
	var icon := _caption("›_", 19, TEXT, true, true)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.add_child(icon)
	toolbar.add_child(_caption("OpenUI", 24, TEXT, true))
	toolbar.add_child(_caption("SPATIAL  /  WORKSPACE", 10, DIM, true, true))
	var stretch := Control.new()
	stretch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stretch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toolbar.add_child(stretch)
	var local := _panel("#1b172d", "#4c3a63", 8)
	toolbar.add_child(local)
	var badge_pad := _pad(local, 12, 2, 12, 2)
	badge_pad.add_child(_caption("●   LOCAL GODOT", 11, AQUA, true, true))

	_narrow_nav = OptionButton.new()
	_narrow_nav.name = "FullPageNarrowNavigation"
	_narrow_nav.accessibility_name = "Workspace page"
	_narrow_nav.custom_minimum_size.y = 38
	for entry in NAV:
		_narrow_nav.add_item(entry[1])
	_narrow_nav.item_selected.connect(func(index: int) -> void: _nav_to(NAV[index][0]))
	viewport.add_child(_narrow_nav)

	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 0)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport.add_child(middle)
	_rail = _panel("#10101e", "#28213b", 0)
	_rail.custom_minimum_size.x = 212
	middle.add_child(_rail)
	var nav_pad := _pad(_rail, 16, 27, 16, 19)
	var nav_list := VBoxContainer.new()
	nav_list.add_theme_constant_override("separation", 8)
	nav_pad.add_child(nav_list)
	nav_list.add_child(_caption("WORKSPACE PAGES", 11, DIM, true, true))
	_space(nav_list, 7)
	for item in NAV:
		var nav_button := _action(nav_list, "%s   %s" % [item[2], item[1]], _nav_to.bind(item[0]), "plain")
		nav_button.name = "PageNav_" + item[0]
		nav_button.accessibility_name = item[1]
		nav_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_nav[item[0]] = nav_button
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_list.add_child(spacer)
	var context := _panel("#1a152d", "#4b3766", 12)
	nav_list.add_child(context)
	var context_pad := _pad(context, 13, 12, 13, 13)
	var context_box := VBoxContainer.new()
	context_box.add_theme_constant_override("separation", 7)
	context_pad.add_child(context_box)
	context_box.add_child(_caption("CURRENT FIXTURE", 10, VIOLET, true, true))
	_context_title = _caption("None selected", 13, TEXT, true)
	_context_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context_box.add_child(_context_title)

	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 0)
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.clip_contents = true
	middle.add_child(main)
	var header := _panel("#141224", "#322749", 0)
	main.add_child(header)
	var headline_pad := _pad(header, 30, 22, 30, 24)
	var headline_row := HBoxContainer.new()
	headline_row.add_theme_constant_override("separation", 14)
	headline_pad.add_child(headline_row)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation", 5)
	headline_row.add_child(heading)
	_breadcrumbs = _caption("", 11, VIOLET, true, true)
	heading.add_child(_breadcrumbs)
	_current_title = _caption("", 36, TEXT, true)
	_current_title.name = "FullPageTitle"
	_current_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(_current_title)
	_subhead = _caption("", 15, MUTED)
	_subhead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(_subhead)
	var number_box := _panel("#221a3a", "#594176", 12)
	number_box.custom_minimum_size = Vector2(68, 64)
	number_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	headline_row.add_child(number_box)
	_route_number = _caption("", 24, VIOLET, true, true)
	_route_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number_box.add_child(_route_number)
	_reading_area = VBoxContainer.new()
	_reading_area.name = "FullPageReadingArea"
	_reading_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_reading_area.add_theme_constant_override("separation", 0)
	main.add_child(_reading_area)


func _check_width() -> void:
	if not is_instance_valid(_rail):
		return
	var narrow := size.x > 0 and size.x < 830
	_rail.visible = current_page != "guide" and not narrow
	_narrow_nav.visible = current_page != "guide" and narrow
	if is_instance_valid(_guide_steps):
		_guide_steps.columns = 1 if narrow else 3


func _nav_to(kind: String) -> void:
	open_page(kind)


func _update_chrome() -> void:
	var heading: Array = HEADS[current_page]
	_current_title.text = heading[0]
	_subhead.text = heading[1]
	_route_number.text = heading[2]
	_breadcrumbs.text = "WORKSPACE  /  " + str(heading[3])
	_context_title.text = _fixture_title if not _fixture_title.is_empty() else "None selected"
	_back.text = "Skip to Build" if current_page == "guide" else "‹  Back to Build"
	_back.accessibility_name = _back.text
	var selected := "components" if current_page == "registry" else current_page
	for i in NAV.size():
		var id: String = NAV[i][0]
		_style_button(_nav[id], "selected" if id == selected else "plain")
		if id == selected:
			_narrow_nav.select(i)


func _render_body() -> void:
	for child in _reading_area.get_children():
		# Never dispose a Button while it is emitting its pressed signal.
		child.hide()
		child.queue_free()
	match current_page:
		"guide":
			_guide(_scrolled_column())
		"docs":
			_document(_scrolled_column(), FileAccess.get_file_as_string("res://README.md"))
		"components":
			_components(_scrolled_column())
		"fixtures":
			_examples(_scrolled_column())
		"targets":
			_targets(_scrolled_column())
		"source":
			_source("OpenUI source  /  " + _fixture_title, _fixture_path, false)
		"registry":
			_source("GDScript  /  Built-in component allowlist", "res://addons/openui_spatial/openui_component_registry.gd", true)


func _scrolled_column() -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "FullPageScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.accessibility_name = "Page content"
	_reading_area.add_child(scroll)
	var margin := _pad(scroll, 30, 22, 30, 28)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 13)
	margin.add_child(body)
	return body


func _guide(body: VBoxContainer) -> void:
	var overview := _card(body, "Make the rover respond", "ARES FIELD EXERCISE")
	_text(overview, "Write a field note, move the rover and scan the lunar terrain. Every step happens in the live rover scene.", 17, MUTED)
	_guide_start = _action(overview, "Start guided rover demo  ›", _launch_guide, "emphasis")
	_guide_start.name = "StartGuidedRover"
	_guide_start.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_space(body, 10)
	_guide_steps = GridContainer.new()
	_guide_steps.add_theme_constant_override("h_separation", 14)
	_guide_steps.add_theme_constant_override("v_separation", 10)
	body.add_child(_guide_steps)
	_guide_step("01", "Write a field note", "Use Focus scene input and type. The note on the 3D rover changes before the controls finish loading.")
	_guide_step("02", "Move and scan", "Choose Engage drive and Start scan. The wheel assembly and scanner respond to your actions.")
	_guide_step("03", "Park and return", "Choose Park rover and Stop scan. Back to Build returns to the workspace.")
	_space(body, 5)
	_text(body, "Local fixture replay. No model call or internet connection is needed.", 13, AQUA)


func _guide_step(number: String, title: String, description: String) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_steps.add_child(column)
	var card := _card(column, title, "STEP " + number)
	(card.get_parent().get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text(card, description, 15, MUTED)


func _launch_guide() -> void:
	close_page()
	guide_started.emit()


func _document(body: VBoxContainer, markdown: String) -> void:
	if markdown.is_empty():
		_text(body, "The guide file is not included in this build.", 16, MUTED)
		return
	var paragraph := PackedStringArray()
	var code := PackedStringArray()
	var fenced := false
	var inside_section := false
	for raw in markdown.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("```"):
			_flush_text(body, paragraph)
			if fenced:
				var excerpt := _code_editor("\n".join(code), false)
				excerpt.custom_minimum_size.y = clampf(45.0 + 17.0 * code.size(), 100.0, 254.0)
				body.add_child(excerpt)
				code = PackedStringArray()
			fenced = not fenced
		elif fenced:
			code.append(raw)
		elif line.begins_with("#"):
			_flush_text(body, paragraph)
			if line.begins_with("# "):
				continue
			if inside_section:
				_space(body, 7)
			inside_section = true
			var label := _text(body, line.trim_prefix("##").strip_edges(), 24 if line.begins_with("## ") else 19, TEXT, true)
			label.name = "DocsSection"
		elif line.is_empty():
			_flush_text(body, paragraph)
		elif line.begins_with("- ") or (line.length() > 2 and line[0].is_valid_int() and line[1] == "."):
			_flush_text(body, paragraph)
			var formatted := "•  " + line.trim_prefix("- ") if line.begins_with("- ") else line
			_text(body, _clean_markdown(formatted), 16, MUTED)
		else:
			paragraph.append(line)
	_flush_text(body, paragraph)


func _flush_text(body: VBoxContainer, lines: PackedStringArray) -> void:
	if not lines.is_empty():
		_text(body, _clean_markdown(" ".join(lines)), 16, MUTED)
		lines.clear()


func _clean_markdown(text: String) -> String:
	return text.replace("**", "").replace("`", "")


func _components(body: VBoxContainer) -> void:
	var registry := Registry.new()
	var names := registry.component_names()
	_text(body, "%d built-in registered components" % names.size(), 23, TEXT, true)
	_text(body, "Schemas below come from the renderer’s own registry. The console only accepts allowlisted components and host actions.", 16, MUTED)
	_action(body, "Read the registry source  ›", _nav_to.bind("registry"), "emphasis").size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for id in names:
		var entry := registry.get_component(id)
		var schema: Dictionary = entry.get("schema", {})
		var order: Array = schema.get("order", [])
		var props: Dictionary = schema.get("props", {})
		var listing := PackedStringArray()
		for key in order:
			var rule: Dictionary = props.get(key, {})
			var flags := (" · required" if rule.get("required", false) else "") + (" · bindable" if rule.get("bindable", false) else "")
			listing.append("%s: %s%s" % [str(key), str(rule.get("type", "any")), flags])
		var card := _card(body, str(id), str(order.size()) + " REGISTERED PROPERTIES")
		_text(card, "   /   ".join(listing) if not listing.is_empty() else "No properties registered.", 14, MUTED)


func _examples(body: VBoxContainer) -> void:
	_text(body, "Open an authored example", 23, TEXT, true)
	for i in _fixtures.size():
		var f: Array = _fixtures[i]
		if f.size() < 3:
			continue
		var card := _card(body, str(f[0]), str(f[1]).to_upper())
		_text(card, str(f[2]), 12, DIM, false, true)
		var controls := HBoxContainer.new()
		controls.add_theme_constant_override("separation", 9)
		card.add_child(controls)
		var open := _action(controls, "Open full preview  ›", _choose.bind(i), "emphasis")
		open.name = "FullPageOpenFixture%d" % i
		open.accessibility_name = "Open " + str(f[0]) + " in Build"
		_action(controls, "Read source", open_page.bind("source", str(f[0]), str(f[2]), []), "soft").accessibility_name = "Read source for " + str(f[0])
	if _fixtures.is_empty():
		_text(body, "This workspace has not supplied any fixtures.", 15, MUTED)


func _targets(body: VBoxContainer) -> void:
	var runtime_card := _card(body, "Godot Native", "AVAILABLE LOCALLY")
	_text(runtime_card, "The built-in runtime mounts generated UI as real Godot nodes. No network service is used for the included fixture demos.", 16, MUTED)
	var native_2d := _card(body, "Native Controls", "OUTPUT SURFACE 01  /  2D")
	_text(native_2d, "The renderer maps an OpenUI program to interactive Godot Control nodes.", 16, MUTED)
	if _fixtures.size() > 1:
		_action(native_2d, "Open Control dashboard  ›", _choose.bind(1), "emphasis").size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var world := _card(body, "World-space SubViewport", "OUTPUT SURFACE 02  /  3D")
	_text(world, "The same renderer mounts controls on a real 3D surface. In the rover example, a bound field note updates the 3D scene while the fixture is still streaming.", 16, MUTED)
	if not _fixtures.is_empty():
		_action(world, "Open Rover field console  ›", _choose.bind(0), "emphasis").size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var scope := _card(body, "Supported scope", "LOCAL BUILD")
	_text(scope, "This local workspace does not produce web, mobile, visionOS, or Unreal builds. The authored examples do not establish complete OpenUI language conformance.", 15, MUTED)


func _choose(index: int) -> void:
	close_page()
	if _pick_fixture.is_valid():
		_pick_fixture.call(index)


func _source(title: String, path: String, is_gdscript: bool) -> void:
	var margin := _pad(_reading_area, 30, 22, 30, 26)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 11)
	margin.add_child(contents)
	_text(contents, title, 20, TEXT, true)
	_text(contents, path if not path.is_empty() else "No source selected", 12, DIM, false, true)
	var code_text := FileAccess.get_file_as_string(path) if not path.is_empty() else ""
	var source := _code_editor(code_text if not code_text.is_empty() else "This source is not included in the current build.", is_gdscript)
	source.name = "FullPageSource"
	source.accessibility_name = "Read-only " + title
	source.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contents.add_child(source)


func _code_editor(text: String, gdscript: bool) -> CodeEdit:
	var code := CodeEdit.new()
	code.editable = false
	code.gutters_draw_line_numbers = true
	code.text = text
	code.add_theme_font_override("font", _mono)
	code.add_theme_font_size_override("font_size", 15)
	code.add_theme_color_override("font_color", TEXT)
	code.add_theme_color_override("font_readonly_color", TEXT)
	code.add_theme_color_override("line_number_color", DIM)
	code.add_theme_stylebox_override("normal", _flat("#111221", "#402e55", 11, 13))
	code.add_theme_stylebox_override("read_only", _flat("#111221", "#402e55", 11, 13))
	var syntax := CodeHighlighter.new()
	syntax.number_color = Color("#efc58f")
	syntax.symbol_color = VIOLET
	syntax.function_color = Color("#93d4ff")
	syntax.member_variable_color = Color("#cfa7ff")
	syntax.add_color_region("\"", "\"", Color("#b9e39b"), false)
	syntax.add_color_region("#", "", DIM, true)
	var words = ["const", "var", "extends", "func", "signal", "return", "true", "false", "if"] if gdscript else ["root", "true", "false", "null", "Set", "Reset"]
	for word in words:
		syntax.add_keyword_color(word, VIOLET)
	code.syntax_highlighter = syntax
	return code


func _card(parent: VBoxContainer, title: String, badge: String) -> VBoxContainer:
	var box := _panel("#171529", "#3e3156", 14)
	parent.add_child(box)
	var margin := _pad(box, 19, 14, 19, 16)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	margin.add_child(content)
	_text(content, badge, 10, VIOLET, true, true)
	_text(content, title, 20, TEXT, true)
	return content


func _caption(value: String, points: int, tint: Color, bold := false, mono := false) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_override("font", _mono if mono else (_strong if bold else _font))
	return label


func _text(parent: Control, value: String, points: int, tint: Color, bold := false, mono := false) -> Label:
	var label := _caption(value, points, tint, bold, mono)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _panel(fill: String, stroke: String, radius: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _flat(fill, stroke, radius))
	return panel


func _pad(parent: Control, left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left)
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_right", right)
	margin.add_theme_constant_override("margin_bottom", bottom)
	parent.add_child(margin)
	return margin


func _space(parent: Control, height: float) -> void:
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.custom_minimum_size.y = height
	parent.add_child(space)


func _action(parent: Control, label: String, target: Callable, tone: String) -> Button:
	var button := Button.new()
	button.text = label
	button.accessibility_name = label
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 40.0
	button.add_theme_font_override("font", _strong if tone == "emphasis" else _font)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	_style_button(button, tone)
	parent.add_child(button)
	button.pressed.connect(target)
	return button


func _style_button(button: Button, tone: String) -> void:
	var idle := _flat("#1d1830", "#483862", 9, 13)
	if tone == "plain":
		idle = _flat("#00000000", "#00000000", 9, 13)
	elif tone == "selected":
		idle = _flat("#352253", "#714ba3", 9, 13)
	elif tone == "emphasis":
		idle = _flat("#3d256c", "#8b65bf", 9, 13)
	button.add_theme_stylebox_override("normal", idle)
	button.add_theme_stylebox_override("hover", _flat("#4b2e65", "#9772ba", 9, 13))
	button.add_theme_stylebox_override("pressed", _flat("#593788", "#bd9ee8", 9, 13))
	var focus := _flat("#ffffff00", "#d3b4ff", 9, 13)
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)


func _flat(fill: String, stroke: String, radius: int, content := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.border_color = Color(stroke)
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	for edge in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(edge, content)
	return style
