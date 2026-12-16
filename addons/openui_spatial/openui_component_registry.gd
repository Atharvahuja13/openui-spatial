extends RefCounted
class_name OpenUIComponentRegistry

## Host-owned component and action allowlist. Model output can only select names
## registered here; it cannot provide GDScript or a callback.

const RESERVED_COMPONENT_NAMES := ["Query", "Mutation", "Action"]
const ALLOWED_TYPES := ["any", "string", "number", "boolean", "array", "object", "component", "component_array", "action"]

var _components: Dictionary = {}
var _actions: Dictionary = {}


func _init() -> void:
	_components = _default_components()


func register_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	return _register_component(name, schema, create, update, false)


func override_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	if not _components.has(name):
		push_warning("Cannot override '%s': no component with that name is registered." % name)
		return false
	return _register_component(name, schema, create, update, true)


func register_action(name: String, schema: Dictionary, callback: Callable = Callable()) -> bool:
	if not _is_valid_identifier(name, true) or name in ["Set", "Reset", "Run", "ToAssistant", "OpenUrl"]:
		push_warning("Invalid or reserved OpenUI action name: %s" % name)
		return false
	if _actions.has(name):
		push_warning("Action '%s' is already registered." % name)
		return false
	if not _validate_schema(schema):
		push_warning("Action '%s' has an invalid schema." % name)
		return false
	_actions[name] = {"schema": schema.duplicate(true), "callback": callback}
	return true


func has_component(name: String) -> bool:
	return _components.has(name)


func get_component(name: String) -> Dictionary:
	return _components.get(name, {}).duplicate(true)


func component_names() -> Array:
	var names := _components.keys()
	names.sort()
	return names


func has_action(name: String) -> bool:
	return _actions.has(name)


func get_action(name: String) -> Dictionary:
	return _actions.get(name, {}).duplicate(true)


func _register_component(name: String, schema: Dictionary, create: Callable, update: Callable, replace_existing: bool) -> bool:
	if not _is_valid_identifier(name, true) or name in RESERVED_COMPONENT_NAMES:
		push_warning("Invalid or reserved OpenUI component name: %s" % name)
		return false
	if _components.has(name) and not replace_existing:
		push_warning("Component '%s' is already registered; use override_component explicitly." % name)
		return false
	if not _validate_schema(schema):
		push_warning("Component '%s' has an invalid schema." % name)
		return false
	if not create.is_valid():
		push_warning("Component '%s' needs a valid host create Callable." % name)
		return false
	_components[name] = {
		"schema": schema.duplicate(true),
		"create": create,
		"update": update,
		"custom": true,
	}
	return true


func _validate_schema(schema: Dictionary) -> bool:
	if not schema.has("order") or not schema["order"] is Array:
		return false
	if not schema.has("props") or not schema["props"] is Dictionary:
		return false
	var seen: Dictionary = {}
	for property_name in schema["order"]:
		if not property_name is String or not schema["props"].has(property_name) or seen.has(property_name):
			return false
		seen[property_name] = true
	for property_name in schema["props"]:
		if not seen.has(property_name):
			return false
		var definition: Variant = schema["props"][property_name]
		if not definition is Dictionary or not ALLOWED_TYPES.has(definition.get("type", "")):
			return false
		if definition.get("bindable", false) and definition.get("type") not in ["any", "string", "number", "boolean"]:
			return false
	return true


func _is_valid_identifier(name: String, uppercase: bool) -> bool:
	if name.is_empty():
		return false
	var first := name.substr(0, 1)
	var letters := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"
	if not letters.contains(first):
		return false
	if uppercase and not "ABCDEFGHIJKLMNOPQRSTUVWXYZ".contains(first):
		return false
	for index in range(1, name.length()):
		var character := name.substr(index, 1)
		if not "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789".contains(character):
			return false
	return true


func _schema(order: Array, props: Dictionary) -> Dictionary:
	return {"order": order, "props": props}


func _property(type_name: String, required := false, default_value: Variant = null, bindable := false) -> Dictionary:
	var definition := {"type": type_name}
	if required:
		definition["required"] = true
	if default_value != null or not required:
		definition["default"] = default_value
	if bindable:
		definition["bindable"] = true
	return definition


func _default_components() -> Dictionary:
	return {
		"Stack": {
			"custom": false,
			"renderer": "stack",
			"schema": _schema(["children", "direction", "spacing"], {
				"children": _property("component_array", true),
				"direction": _property("string", false, "vertical"),
				"spacing": _property("number", false, 12.0),
			}),
		},
		"Card": {
			"custom": false,
			"renderer": "card",
			"schema": _schema(["children", "title"], {
				"children": _property("component_array", true),
				"title": _property("string", false, ""),
			}),
		},
		"TextContent": {
			"custom": false,
			"renderer": "text",
			"schema": _schema(["text", "style"], {
				"text": _property("any", true),
				"style": _property("string", false, "body"),
			}),
		},
		"Form": {
			"custom": false,
			"renderer": "form",
			"schema": _schema(["name", "actions", "children"], {
				"name": _property("string", true),
				"actions": _property("action", false, null),
				"children": _property("component_array", true),
			}),
		},
		"FormControl": {
			"custom": false,
			"renderer": "form_control",
			"schema": _schema(["label", "control"], {
				"label": _property("string", true),
				"control": _property("component", true),
			}),
		},
		"Input": {
			"custom": false,
			"renderer": "input",
			"schema": _schema(["name", "placeholder", "type", "rules", "value"], {
				"name": _property("string", true),
				"placeholder": _property("string", false, ""),
				"type": _property("string", false, "text"),
				"rules": _property("object", false, {}),
				"value": _property("any", false, "", true),
			}),
		},
		"Select": {
			"custom": false,
			"renderer": "select",
			"schema": _schema(["name", "options", "placeholder", "rules", "value"], {
				"name": _property("string", true),
				"options": _property("array", true),
				"placeholder": _property("string", false, "Choose an option"),
				"rules": _property("object", false, {}),
				"value": _property("any", false, "", true),
			}),
		},
		"Button": {
			"custom": false,
			"renderer": "button",
			"schema": _schema(["label", "action", "variant"], {
				"label": _property("string", true),
				"action": _property("action", false, null),
				"variant": _property("string", false, "primary"),
			}),
		},
		"SelectItem": {
			"custom": false,
			"renderer": "select_item",
			"schema": _schema(["value", "label"], {
				"value": _property("string", true),
				"label": _property("string", true),
			}),
		},
	}
