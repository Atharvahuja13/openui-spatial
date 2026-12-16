extends SceneTree

const Workspace = preload("res://demo/workspace.tscn")
const FullPages = preload("res://demo/workspace_full_pages.gd")
var app: Variant
var pages: Variant
var frame: Control
var failures := 0
var via_host := false
var size_name := OS.get_environment("QA_SIZE")
var destination := OS.get_environment("QA_SCREEN_DIR")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	app = Workspace.instantiate()
	root.add_child(app)
	frame = app.get("_frame")
	await _settle()
	var button: Button
	for b in frame.find_children("*","Button",true,false):
		if (b as Button).text == "Docs":
			button = b as Button
			break
	button.grab_focus()
	pages = app.get("_full_pages")
	if not is_instance_valid(pages):
		pages = app.get("_pages")
	if not is_instance_valid(pages):
		pages = FullPages.new()
		app.add_child(pages)
		pages.configure(frame, Callable(), Callable(app, "_select_fixture"))
		_goto("docs")
	else:
		via_host = true
		await _click(button)
	await _settle()
	_check(not frame.visible and pages.visible and pages.size.is_equal_approx(app.size), "Docs replaces the entire Build workspace, no overlay")
	_check(root.gui_get_focus_owner() == pages.find_child("FullPageBack",true,false), "New page focuses its accessible Back button")
	_check(_has_label("Run the demo") and _has_label("Current boundaries"), "Docs renders actual guide headings")
	var scroll := _visible_scroll()
	_check(scroll != null and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "Guide body overflows into usable native scrolling")
	await _shot("docs")
	await _click(pages.find_child("FullPageBack",true,false) as Button)
	_check(root.gui_get_focus_owner() == button, "Back restores the exact Docs toolbar control that opened the page")
	if via_host:
		await _click(button)
	else:
		_goto("docs")
		await _settle()
	await _go_nav("components")
	_check(pages.current_page == "components" and _has_label("Native components") and _has_label("Button") and _has_label("Input"), "Components is a real page backed by the live registry; route=" + pages.current_page + " hover=" + str(root.gui_get_hovered_control()))
	await _shot("components")
	var registry_link := _find_button("Read the registry source  ›")
	await _click(registry_link)
	_check(pages.current_page == "registry" and (pages.find_child("FullPageSource",true,false) as CodeEdit).text.contains("class_name OpenUIComponentRegistry"), "Registry source is a full read-only page, not a popup")
	await _shot("registry")
	await _go_nav("source")
	var code := pages.find_child("FullPageSource",true,false) as CodeEdit
	_check(code != null and not code.editable and code.text == FileAccess.get_file_as_string("res://examples/rover_console.oui"), "Current fixture source matches exact file")
	await _shot("source")
	await _go_nav("fixtures")
	_check(pages.current_page == "fixtures" and _has_label("Control dashboard") and _has_label("Postfix & data"), "Fixture chooser renders real list as a page")
	await _shot("fixtures")
	var chosen_fixture := 1 if via_host else 0
	var fixture_button := pages.find_child("FullPageOpenFixture%d" % chosen_fixture,true,false) as Button
	await _click(fixture_button)
	_check(pages.current_page.is_empty() and frame.visible and app.get("_fixture_index") == chosen_fixture, "Fixture mouse launch closes reference page and delegates to native workspace")
	if via_host:
		_check(bool(app.get("_expanded")), "Integrated fixture launch opens full interactive preview")
		await _click(app.get("_expanded_back") as Button)
		_check(not bool(app.get("_expanded")), "Back closes the full interactive preview")
	_goto("targets")
	await _settle()
	_check(_has_label("Godot Native") and _has_label("World-space SubViewport"), "Render Targets is its own page and lists both supported native surfaces")
	await _shot("targets")
	await _click(_find_button("Open Control dashboard  ›"))
	_check(frame.visible and app.get("_fixture_index") == 1, "Actual Render Targets mouse chooses Control Dashboard")
	if via_host and bool(app.get("_expanded")):
		await _click(app.get("_expanded_back") as Button)
	_goto("docs")
	await _settle()
	await _click(pages.find_child("FullPageBack",true,false) as Button)
	_check(frame.visible and not pages.visible and pages.current_page.is_empty(), "Real Back click restores Build")
	_goto("docs")
	await _settle()
	scroll = _visible_scroll()
	_check(scroll != null, "Reopened Docs has an active scroll body")
	if scroll:
		await _wheel(scroll.get_global_rect().get_center())
		_check(scroll.scroll_vertical > 0, "Actual wheel scroll moves the guide")
		await _shot("docs-scrolled")
		await _go_nav("components")
		_check(pages.current_page == "components", "Actual paired wheel gesture does not trap later navigation")
	if via_host:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = true
		root.push_input(key,true)
		await _settle()
		_check(frame.visible and not pages.visible, "Native Escape returns from full-screen page to Build")
	print("Full-page regression %s · %d failure(s)." % [size_name,failures])
	quit(0 if failures == 0 else 1)


func _goto(id: String) -> void:
	if via_host:
		app._open_page(id)
	else:
		pages.open_page(id, app.FIXTURES[0][0], app.FIXTURES[0][2], app.FIXTURES)


func _visible_scroll() -> ScrollContainer:
	for candidate in pages.find_children("*", "ScrollContainer", true, false):
		if candidate.is_visible_in_tree():
			return candidate as ScrollContainer
	return null


func _has_label(value: String) -> bool:
	for node in pages.find_children("*", "Label", true, false):
		if (node as Label).is_visible_in_tree() and (node as Label).text == value:
			return true
	return false


func _find_button(caption: String) -> Button:
	for node in pages.find_children("*","Button", true, false):
		if (node as Button).is_visible_in_tree() and (node as Button).text == caption:
			return node as Button
	return null


func _go_nav(id: String) -> void:
	var nav: Button = pages.find_child("PageNav_" + id,true,false) as Button
	if nav and nav.is_visible_in_tree():
		await _click(nav)
	else:
		_goto(id)
		await _settle()


func _click(control: Control) -> void:
	if not is_instance_valid(control):
		_check(false, "Expected actual button")
		return
	var point := control.get_global_rect().get_center()
	print("CLICK ", control.name, " rect=", control.get_global_rect())
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	root.push_input(move,true)
	await process_frame
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)
		await _settle()


func _wheel(point: Vector2) -> void:
	for i in 6:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.pressed = true
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN
		event.factor = 1
		root.push_input(event,true)
		await process_frame
		var release := event.duplicate() as InputEventMouseButton
		release.pressed = false
		root.push_input(release,true)
		await process_frame


func _settle() -> void:
	for i in 3:
		await process_frame


func _shot(name: String) -> void:
	if destination.is_empty():
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if not img.is_empty():
		img.save_png(destination.path_join(size_name + "-" + name + ".png"))


func _check(ok: bool, sentence: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", sentence])
	if not ok:
		failures += 1
