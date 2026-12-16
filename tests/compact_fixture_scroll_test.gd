extends SceneTree

const Workspace = preload("res://demo/workspace.tscn")
var app: Node
var renderer: Control
var stage: SubViewportContainer
var viewport: SubViewport
var scroll: ScrollContainer
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	app = Workspace.instantiate()
	root.add_child(app)
	await _settle(8)
	stage = app.get("_stage")
	viewport = app.get("_view")
	var cards: Array = app.get("_menu_cards")
	await _click(cards[1].get_global_rect().get_center())
	await _settle(8)
	renderer = app.get("_renderer")
	scroll = viewport.find_child("NativeFixtureScroll", true, false) as ScrollContainer
	var add := _button(renderer, "Add a spark")
	var reset := _button(renderer, "Reset")
	if scroll == null or add == null or reset == null:
		_check(false,"Actual Control dashboard and native actions are present")
		quit(2)
		return
	print("window=", root.size, " compact=", viewport.size, " viewport scroll=", scroll.size, " renderer size=", renderer.size)
	_check(app.get("_fixture_index") == 1 and not app.get("_expanded"), "Visible Dashboard picker goes to compact native fixture")
	_check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "Compact dashboard has a real scroll range")
	_check(_count() == 4, "Seeded count begins at four")
	var focus: Button = app.get("_focus_action")
	_check(not focus.disabled and focus.text.contains("Focus fixture controls"), "Build gives keyboard access to non-text controls")
	await _click(focus.get_global_rect().get_center())
	await _settle(5)
	_check(viewport.gui_get_focus_owner() == add, "Focus fixture controls enters the genuine Add button")
	_check(scroll.scroll_vertical > 0 and _inside(add), "Keyboard focus scrolls the real Add button into view")
	await _key(KEY_ENTER)
	_check(_count() == 5, "Enter activates native Add 4 to 5")
	await _key(KEY_TAB)
	_check(viewport.gui_get_focus_owner() == reset and _inside(reset), "Tab reveals and focuses native Reset")
	await _key(KEY_ENTER)
	_check(_count() == 4, "Enter resets 5 to 4")
	await _key(KEY_ESCAPE)
	_check(root.gui_get_focus_owner() == focus, "Escape returns keyboard focus to the Build launcher")
	var point := stage.get_global_rect().get_center()
	await _wheel(point, MOUSE_BUTTON_WHEEL_UP)
	_check(scroll.scroll_vertical == 0, "Actual wheel up returns to the fixture's top")
	await _wheel(point, MOUSE_BUTTON_WHEEL_DOWN)
	_check(scroll.scroll_vertical > 0 and _inside(add) and _inside(reset), "Actual wheel exposes both formerly clipped controls")
	await _click(_stage_point(add))
	_check(_count() == 5, "Physical pointer Add works while the compact fixture is scrolled")
	await _click(_stage_point(reset))
	_check(_count() == 4, "Physical pointer Reset works while compact")
	var capture := OS.get_environment("COMPACT_QA_SCREENSHOT")
	if not capture.is_empty():
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		if not image.is_empty():
			image.save_png(capture)
	var expand := _button(app.get("_frame"), "Expand", true)
	if expand == null:
		_check(false, "Visible Expand control is available")
	else:
		await _click(expand.get_global_rect().get_center())
		await _settle(5)
		_check(app.get("_expanded") and _inside(add) and _inside(reset), "Full Stage still shows both real controls")
		await _click(_stage_point(add))
		_check(_count() == 5, "Full Stage pointer Add still works")
		await _click(_stage_point(reset))
		_check(_count() == 4, "Full Stage pointer Reset still works")
	print("Compact fixture: %d failure(s)." % failures)
	quit(1 if failures else 0)

func _inside(control: Control) -> bool:
	return scroll.get_global_rect().encloses(control.get_global_rect())

func _stage_point(control: Control) -> Vector2:
	return stage.get_global_transform() * control.get_global_rect().get_center()

func _count() -> int:
	return int(renderer.get_state().get("$count", -1))

func _button(parent: Node, caption: String, partial := false) -> Button:
	for node in parent.find_children("*", "Button", true, false):
		var b := node as Button
		if b.is_visible_in_tree() and (b.text == caption or (partial and b.text.contains(caption))):
			return b
	return null

func _click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)
	await _settle()
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event,true)
		await _settle()

func _wheel(point: Vector2, which: MouseButton) -> void:
	for i in 12:
		for down in [true,false]:
			var event := InputEventMouseButton.new()
			event.button_index = which
			event.pressed = down
			event.factor = 1.0
			event.position = point
			event.global_position = point
			root.push_input(event,true)
			await process_frame
	await _settle()

func _key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event,true)
		await _settle()

func _settle(frames := 3) -> void:
	for i in frames:
		await process_frame

func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1
