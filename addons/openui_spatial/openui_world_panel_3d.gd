@tool
extends Node3D

## Reusable world-space host for the OpenUI native Control renderer.
## A SubViewport is drawn onto a QuadMesh. Area3D ray hits map to viewport pixels.

signal action_event(event: Dictionary)
signal state_changed(state: Dictionary)
signal diagnostics_changed(errors: Array)

const RendererScript = preload("res://addons/openui_spatial/openui_stream_renderer.gd")

@export var viewport_size := Vector2i(1280, 720)
@export var panel_size := Vector2(2.4, 1.35)
@export var interaction_enabled := true

var _viewport: SubViewport
var _renderer: Variant
var _mesh_instance: MeshInstance3D
var _input_area: Area3D
var _pointer_inside := false
var _pointer_focused := false
var _left_button_down := false
var _last_viewport_position := Vector2.ZERO
var _area_is_ready := false


func _init() -> void:
	_renderer = RendererScript.new()
	_renderer.action_event.connect(_forward_action_event)
	_renderer.state_changed.connect(_forward_state_changed)
	_renderer.diagnostics_changed.connect(_forward_diagnostics)


func _ready() -> void:
	# Area3D.input_event only fires when object picking is enabled on the host
	# viewport. Keep this explicit so a project can use the panel without a
	# separate, easy-to-miss project setting.
	get_viewport().physics_object_picking = true
	_build_surface()


func register_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	return _renderer.register_component(name, schema, create, update)


func override_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	return _renderer.override_component(name, schema, create, update)


func register_action(name: String, schema: Dictionary, callback: Callable = Callable()) -> bool:
	return _renderer.register_action(name, schema, callback)


func push_chunk(chunk: String) -> Dictionary:
	return _renderer.push_chunk(chunk)


func finish_stream() -> Dictionary:
	return _renderer.finish_stream()


func set_response(text: String, complete := true) -> Dictionary:
	return _renderer.set_response(text, complete)


func get_state() -> Dictionary:
	return _renderer.get_state()


func set_state(name: String, value: Variant) -> void:
	_renderer.set_state(name, value)


func get_subviewport() -> SubViewport:
	return _viewport


func get_renderer() -> Control:
	return _renderer as Control


func is_streaming() -> bool:
	return _renderer.is_streaming()


func _build_surface() -> void:
	if _area_is_ready:
		return
	_area_is_ready = true
	_viewport = SubViewport.new()
	_viewport.name = "OpenUIViewport"
	_viewport.size = Vector2i(maxi(2, viewport_size.x), maxi(2, viewport_size.y))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.transparent_bg = false
	add_child(_viewport)

	var root_control := Control.new()
	root_control.name = "OpenUIRoot"
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport.add_child(root_control)
	_renderer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.add_child(_renderer)

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "OpenUIWorldSurface"
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = panel_size
	_mesh_instance.mesh = quad
	var surface_material := StandardMaterial3D.new()
	surface_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface_material.albedo_texture = _viewport.get_texture()
	surface_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mesh_instance.material_override = surface_material
	add_child(_mesh_instance)

	_input_area = Area3D.new()
	_input_area.name = "OpenUIHitTarget"
	_input_area.input_ray_pickable = true
	_input_area.collision_layer = 1
	_input_area.collision_mask = 0
	_input_area.input_event.connect(_on_surface_input_event)
	_input_area.mouse_exited.connect(_on_surface_mouse_exited)
	var collision := CollisionShape3D.new()
	var hit_shape := BoxShape3D.new()
	hit_shape.size = Vector3(panel_size.x, panel_size.y, 0.06)
	collision.shape = hit_shape
	collision.position.z = 0.02
	_input_area.add_child(collision)
	add_child(_input_area)


func _on_surface_input_event(_camera: Camera3D, event: InputEvent, world_position: Vector3, _normal: Vector3, _shape_index: int) -> void:
	if not interaction_enabled or _viewport == null:
		return
	if not event is InputEventMouse:
		return
	var local_position := _input_area.to_local(world_position)
	if absf(local_position.x) > panel_size.x * 0.5 or absf(local_position.y) > panel_size.y * 0.5:
		return
	if not _pointer_inside:
		_pointer_inside = true
		_viewport.notify_mouse_entered()
	var pixel_position := _local_to_viewport(local_position)
	var forwarded: InputEvent = event.duplicate()
	var mouse_event := forwarded as InputEventMouse
	mouse_event.position = pixel_position
	mouse_event.global_position = pixel_position
	if forwarded is InputEventMouseMotion:
		var motion := forwarded as InputEventMouseMotion
		motion.relative = pixel_position - _last_viewport_position
		if _left_button_down:
			motion.button_mask |= MOUSE_BUTTON_MASK_LEFT
	elif forwarded is InputEventMouseButton:
		var button := forwarded as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_left_button_down = button.pressed
			_pointer_focused = true
	_last_viewport_position = pixel_position
	_viewport.push_input(forwarded, true)
	get_viewport().set_input_as_handled()


func _on_surface_mouse_exited() -> void:
	if not _pointer_inside:
		return
	_pointer_inside = false
	if _left_button_down:
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		release.pressed = false
		release.position = _last_viewport_position
		release.global_position = _last_viewport_position
		_viewport.push_input(release, true)
		_left_button_down = false
	_viewport.notify_mouse_exited()


func _unhandled_input(event: InputEvent) -> void:
	if not interaction_enabled or not _pointer_focused:
		return
	if event is InputEventKey:
		_viewport.push_input(event)
		get_viewport().set_input_as_handled()


func _local_to_viewport(local_position: Vector3) -> Vector2:
	var u := clampf((local_position.x / panel_size.x) + 0.5, 0.0, 1.0)
	var v := clampf(0.5 - (local_position.y / panel_size.y), 0.0, 1.0)
	return Vector2(u * float(_viewport.size.x), v * float(_viewport.size.y))


func _forward_action_event(event: Dictionary) -> void:
	action_event.emit(event)


func _forward_state_changed(state: Dictionary) -> void:
	state_changed.emit(state)


func _forward_diagnostics(errors: Array) -> void:
	diagnostics_changed.emit(errors)
