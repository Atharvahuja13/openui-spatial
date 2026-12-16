@tool
extends Control

## Native Godot Control renderer for the OpenUI Spatial bounded subset.
## The host feeds plain OpenUI Lang text with push_chunk() and finish_stream().

signal action_event(event: Dictionary)
signal state_changed(state: Dictionary)
signal diagnostics_changed(errors: Array)

var _registry := OpenUIComponentRegistry.new()
var _stream := OpenUIStream.new()
var _runtime := OpenUIRuntime.new(_registry)
var _live_nodes: Dictionary = {}
var _applying_tree := false
var _latest_diagnostics: Array = []


func _init() -> void:
	_runtime.tree_changed.connect(_render_tree)
	_runtime.action_event.connect(_forward_action_event)
	_runtime.state_changed.connect(_forward_state_changed)
	_runtime.runtime_error.connect(_on_runtime_error)
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	if not Engine.is_editor_hint():
		set_process(false)


func push_chunk(chunk: String) -> Dictionary:
	var snapshot: Dictionary = _stream.push_chunk(chunk)
	_runtime.apply_snapshot(snapshot)
	_publish_diagnostics(_runtime.get_errors())
	return snapshot


func finish_stream() -> Dictionary:
	var snapshot: Dictionary = _stream.finish()
	_runtime.apply_snapshot(snapshot)
	_publish_diagnostics(_runtime.get_errors())
	return snapshot


func set_response(text: String, complete := true) -> Dictionary:
	var snapshot: Dictionary = _stream.set_text(text, complete)
	_runtime.apply_snapshot(snapshot)
	_publish_diagnostics(_runtime.get_errors())
	return snapshot


func register_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	return _registry.register_component(name, schema, create, update)


func override_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	return _registry.override_component(name, schema, create, update)


func register_action(name: String, schema: Dictionary, callback: Callable = Callable()) -> bool:
	return _registry.register_action(name, schema, callback)


func get_state() -> Dictionary:
	return _runtime.get_state()


func is_streaming() -> bool:
	return _runtime.is_streaming()


func set_state(name: String, value: Variant) -> void:
	_runtime.set_state(name, value)
	_publish_diagnostics(_runtime.get_errors())


func _render_tree(root: Dictionary) -> void:
	_applying_tree = true
	var next_nodes: Dictionary = {}
	if root.get("kind") == "component":
		_render_component(root, self, 0, next_nodes)
	for node_id in _live_nodes.keys():
		var stale: Control = _live_nodes[node_id]
		if not next_nodes.has(node_id) and is_instance_valid(stale):
			stale.queue_free()
	_live_nodes = next_nodes
	_applying_tree = false
	_publish_diagnostics(_runtime.get_errors())


func _render_component(node: Dictionary, parent: Control, child_index: int, next_nodes: Dictionary) -> Control:
	var node_id := str(node.get("node_id", "inline"))
	var type_name := str(node.get("type", ""))
	var props: Dictionary = node.get("props", {})
	var definition: Dictionary = _registry.get_component(type_name)
	var control: Control = _live_nodes.get(node_id) as Control
	var layout_key := _layout_key(node)
	if is_instance_valid(control):
		if control.get_meta("openui_type", "") != type_name or control.get_meta("openui_layout", "") != layout_key:
			control.queue_free()
			control = null
	if not is_instance_valid(control):
		control = _create_component_control(node, definition)
		if not is_instance_valid(control):
			return null
		control.set_meta("openui_type", type_name)
		control.set_meta("openui_layout", layout_key)
	if control.get_parent() != parent:
		if control.get_parent() != null:
			control.get_parent().remove_child(control)
		parent.add_child(control)
	var safe_index := clampi(child_index, 0, max(0, parent.get_child_count() - 1))
	if control.get_index() != safe_index:
		parent.move_child(control, safe_index)
	control.set_meta("openui_node_id", node_id)
	_update_component_control(control, node, definition)
	if parent == self:
		# The root is a child of this plain Control, not a Container. Apply the
		# full rect after component updates so custom updates cannot leave it 0×0.
		control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	next_nodes[node_id] = control

	var children_host := _children_host(control, type_name)
	if children_host != null:
		var child_nodes: Array = _children_for(node)
		var child_index_in_host := 0
		for child_node in child_nodes:
			if child_node is Dictionary and child_node.get("kind") == "component":
				_render_component(child_node, children_host, child_index_in_host, next_nodes)
				child_index_in_host += 1
	return control


func _create_component_control(node: Dictionary, definition: Dictionary) -> Control:
	if node.get("custom", false):
		var create_callback: Callable = definition.get("create", Callable())
		if not create_callback.is_valid():
			return null
		var context := _custom_context(node)
		var created: Variant = create_callback.call(node.get("props", {}).duplicate(true), context)
		if created is Control:
			return created
		push_warning("OpenUI custom component '%s' did not return a Control." % str(node.get("type", "")))
		return null
	match str(node.get("type", "")):
		"Stack":
			var direction := str(node.get("props", {}).get("direction", "vertical")).to_lower()
			return HBoxContainer.new() if direction == "horizontal" or direction == "row" else VBoxContainer.new()
		"Form":
			return VBoxContainer.new()
		"Card":
			return _create_card()
		"FormControl":
			return _create_form_control()
		"TextContent":
			return Label.new()
		"Button":
			var button := Button.new()
			button.pressed.connect(Callable(_runtime, "trigger_action_for").bind(str(node.get("node_id", ""))))
			return button
		"Input":
			var input := LineEdit.new()
			input.text_changed.connect(Callable(self, "_on_input_text_changed").bind(str(node.get("node_id", ""))))
			return input
		"Select":
			var select := OptionButton.new()
			select.item_selected.connect(Callable(self, "_on_select_item_selected").bind(str(node.get("node_id", ""))))
			return select
		"SelectItem":
			return Label.new()
	return null


func _update_component_control(control: Control, node: Dictionary, definition: Dictionary) -> void:
	var type_name := str(node.get("type", ""))
	var props: Dictionary = node.get("props", {})
	var bindings: Dictionary = node.get("bindings", {})
	if node.get("custom", false):
		var update_callback: Callable = definition.get("update", Callable())
		if update_callback.is_valid():
			update_callback.call(control, props.duplicate(true), _custom_context(node))
		return
	match type_name:
		"Stack", "Form":
			if control is BoxContainer:
				(control as BoxContainer).add_theme_constant_override("separation", int(props.get("spacing", 12)))
		"Card":
			var title_label := control.get_meta("title_label") as Label
			if is_instance_valid(title_label):
				title_label.text = str(props.get("title", ""))
				title_label.visible = not title_label.text.is_empty()
		"FormControl":
			var form_label := control.get_meta("form_label") as Label
			if is_instance_valid(form_label):
				form_label.text = str(props.get("label", ""))
		"TextContent":
			var label := control as Label
			label.text = _display_value(props.get("text", ""))
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var style := str(props.get("style", "body")).to_lower()
			label.add_theme_font_size_override("font_size", 25 if style == "title" else 18 if style == "large" else 13 if style == "caption" else 16)
			label.add_theme_color_override("font_color", Color("#f3f5f7") if style == "title" or style == "large" else Color("#c4ccd7"))
		"Button":
			var button := control as Button
			button.text = str(props.get("label", "Button"))
			button.disabled = _runtime.is_streaming()
			var variant := str(props.get("variant", "primary"))
			button.add_theme_color_override("font_color", Color("#101820") if variant == "primary" else Color("#e7edf5"))
			var stylebox := StyleBoxFlat.new()
			stylebox.bg_color = Color("#9ce6d2") if variant == "primary" else Color("#263342")
			stylebox.set_corner_radius_all(9)
			stylebox.set_content_margin_all(9)
			button.add_theme_stylebox_override("normal", stylebox)
		"Input":
			var input := control as LineEdit
			input.placeholder_text = str(props.get("placeholder", ""))
			var new_text := _display_value(props.get("value", ""))
			if input.text != new_text:
				input.text = new_text
			input.set_meta("openui_binding", str(bindings.get("value", "")))
		"Select":
			_update_select(control as OptionButton, props, str(bindings.get("value", "")), node)
		"SelectItem":
			(control as Label).text = str(props.get("label", ""))


func _children_for(node: Dictionary) -> Array:
	var props: Dictionary = node.get("props", {})
	var type_name := str(node.get("type", ""))
	if type_name == "FormControl":
		var control: Variant = props.get("control")
		return [control] if control is Dictionary and control.get("kind") == "component" else []
	var children: Variant = props.get("children", [])
	return children if children is Array else []


func _children_host(control: Control, type_name: String) -> Control:
	if type_name == "Card" or type_name == "FormControl":
		return control.get_meta("children_host") as Control
	if type_name == "Stack" or type_name == "Form":
		return control
	return null


func _create_card() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#17212d")
	style.border_color = Color("#2d3b4a")
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color("#96a5b7"))
	body.add_child(title)
	var children := VBoxContainer.new()
	children.add_theme_constant_override("separation", 10)
	body.add_child(children)
	panel.add_child(body)
	panel.set_meta("title_label", title)
	panel.set_meta("children_host", children)
	return panel


func _create_form_control() -> VBoxContainer:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.add_theme_color_override("font_color", Color("#aebdcd"))
	var children := VBoxContainer.new()
	outer.add_child(label)
	outer.add_child(children)
	outer.set_meta("form_label", label)
	outer.set_meta("children_host", children)
	return outer


func _update_select(control: OptionButton, props: Dictionary, binding: String, node: Dictionary) -> void:
	var current_value := str(props.get("value", ""))
	control.clear()
	control.add_item(str(props.get("placeholder", "Choose an option")))
	control.set_item_metadata(0, "")
	var options: Array = props.get("options", [])
	for option in options:
		if option is Dictionary and option.get("kind") == "component" and option.get("type") == "SelectItem":
			var option_props: Dictionary = option.get("props", {})
			control.add_item(str(option_props.get("label", "")))
			control.set_item_metadata(control.item_count - 1, option_props.get("value", ""))
		elif option is Dictionary:
			control.add_item(str(option.get("label", option.get("value", ""))))
			control.set_item_metadata(control.item_count - 1, option.get("value", ""))
		for item_index in range(control.item_count):
			if str(control.get_item_metadata(item_index)) == current_value:
				control.select(item_index)
				break
	control.set_meta("openui_binding", binding)
	control.set_meta("openui_node_id", str(node.get("node_id", "")))


func _on_input_text_changed(new_text: String, node_id: String) -> void:
	if _applying_tree or not _live_nodes.has(node_id):
		return
	var node: Control = _live_nodes[node_id]
	var binding := str(node.get_meta("openui_binding", ""))
	if not binding.is_empty():
		_runtime.set_state(binding, new_text)
		_publish_diagnostics(_runtime.get_errors())


func _on_select_item_selected(item_index: int, node_id: String) -> void:
	if _applying_tree or not _live_nodes.has(node_id):
		return
	var node: Control = _live_nodes[node_id]
	var binding := str(node.get_meta("openui_binding", ""))
	if not binding.is_empty() and node is OptionButton:
		_runtime.set_state(binding, (node as OptionButton).get_item_metadata(item_index))
		_publish_diagnostics(_runtime.get_errors())


func _custom_context(node: Dictionary) -> Dictionary:
	var node_id := str(node.get("node_id", ""))
	var bindings: Dictionary = node.get("bindings", {})
	return {
		"node_id": node_id,
		"state": _runtime.get_state(),
		"bindings": bindings.duplicate(true),
		"set_state": Callable(_runtime, "set_state"),
		"emit_action": Callable(self, "_emit_custom_event").bind(node_id),
	}


func _emit_custom_event(event: Dictionary, node_id: String) -> void:
	var safe_event := event.duplicate(true)
	safe_event["node_id"] = node_id
	action_event.emit(safe_event)


func _forward_action_event(event: Dictionary) -> void:
	action_event.emit(event)


func _forward_state_changed(state: Dictionary) -> void:
	state_changed.emit(state)


func _on_runtime_error(error: Dictionary) -> void:
	var current := _runtime.get_errors()
	if current.is_empty() or current.back() != error:
		current.append(error)
	_publish_diagnostics(current)


func _publish_diagnostics(errors: Array) -> void:
	if errors == _latest_diagnostics:
		return
	_latest_diagnostics = errors.duplicate(true)
	diagnostics_changed.emit(_latest_diagnostics.duplicate(true))


func _layout_key(node: Dictionary) -> String:
	if str(node.get("type", "")) == "Stack":
		var direction := str(node.get("props", {}).get("direction", "vertical")).to_lower()
		return "horizontal" if direction == "horizontal" or direction == "row" else "vertical"
	return ""


func _display_value(value: Variant) -> String:
	if value == null:
		return ""
	if value is bool:
		return "true" if value else "false"
	return str(value)
