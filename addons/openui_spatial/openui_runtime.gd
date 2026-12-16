extends RefCounted
class_name OpenUIRuntime

## Evaluates the bounded AST and produces a renderer-neutral component tree.
## Actions and custom components are resolved only through host-owned registries.

signal tree_changed(tree: Dictionary)
signal state_changed(state: Dictionary)
signal action_event(event: Dictionary)
signal runtime_error(error: Dictionary)

const ACTION_NAMES := ["Set", "Reset", "Run", "ToAssistant", "OpenUrl"]
const BUILTIN_FUNCTIONS := ["Count", "Sum", "First", "Last", "Abs", "Round"]

var registry: OpenUIComponentRegistry
var _snapshot: Dictionary = {}
var _bindings: Dictionary = {}
var _state: Dictionary = {}
var _state_defaults: Dictionary = {}
var _errors: Array = []
var _actions_by_id: Dictionary = {}
var _fields_by_form: Dictionary = {}
var _form_actions: Dictionary = {}
var _root: Dictionary = {}
var _is_streaming := true


func _init(component_registry: OpenUIComponentRegistry = null) -> void:
	registry = component_registry if component_registry != null else OpenUIComponentRegistry.new()


func apply_snapshot(snapshot: Dictionary) -> Dictionary:
	_snapshot = snapshot.duplicate(true)
	_bindings = snapshot.get("bindings", {}).duplicate(true)
	_is_streaming = not bool(snapshot.get("complete", false))
	_errors = snapshot.get("errors", []).duplicate(true)
	_actions_by_id.clear()
	_fields_by_form.clear()
	_form_actions.clear()
	_initialize_state_defaults()
	var result: Variant = _resolve_name("root", "root", "", [])
	if not _is_component(result):
		result = _find_fallback_root()
	if _is_component(result):
		_root = result
	else:
		_root = {}
		if not _is_streaming:
			_report_error("no-root", "No usable root component was found.", "root")
	tree_changed.emit(_root.duplicate(true))
	state_changed.emit(_state.duplicate(true))
	return {
		"root": _root.duplicate(true),
		"state": _state.duplicate(true),
		"errors": _errors.duplicate(true),
		"streaming": _is_streaming,
	}


func register_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	return registry.register_component(name, schema, create, update)


func override_component(name: String, schema: Dictionary, create: Callable, update: Callable = Callable()) -> bool:
	return registry.override_component(name, schema, create, update)


func register_action(name: String, schema: Dictionary, callback: Callable = Callable()) -> bool:
	return registry.register_action(name, schema, callback)


func get_state() -> Dictionary:
	return _state.duplicate(true)


func is_streaming() -> bool:
	return _is_streaming


func get_errors() -> Array:
	return _errors.duplicate(true)


func set_state(name: String, value: Variant) -> void:
	var state_name := name if name.begins_with("$") else "$" + name
	_state[state_name] = value
	if not _snapshot.is_empty():
		apply_snapshot(_snapshot)


func trigger_action_for(node_id: String) -> void:
	if _is_streaming:
		return
	if not _actions_by_id.has(node_id):
		return
	var action_record: Dictionary = _actions_by_id[node_id]
	var action_tree: Variant = action_record.get("action", {})
	if not action_tree is Dictionary:
		return
	var form_name := str(action_record.get("form_name", ""))
	for action in action_tree.get("actions", []):
		_execute_action(action, node_id, form_name)


func _initialize_state_defaults() -> void:
	# Do not initialize from a provisional, auto-closed declaration while the
	# source stream is still filling in its literal value.
	for statement_value in _snapshot.get("statements", []):
		if not statement_value is Dictionary:
			continue
		var statement: Dictionary = statement_value
		if not statement.get("is_state", false):
			continue
		var state_name := str(statement.get("name", ""))
		if not state_name.begins_with("$"):
			state_name = "$" + state_name
		if not _state.has(state_name):
			var default_value: Variant = _evaluate_expression(statement.get("expression", {}), "state:" + state_name, "", [])
			_state_defaults[state_name] = default_value
			_state[state_name] = default_value


func _find_fallback_root() -> Variant:
	for name in _bindings.keys():
		var statement: Dictionary = _bindings[name]
		if statement.get("is_state", false):
			continue
		var value: Variant = _resolve_name(str(name), str(name), "", [])
		if _is_component(value) and str(value.get("type", "")) == "Stack":
			return value
	return null


func _resolve_name(name: String, node_path: String, form_name: String, stack: Array) -> Variant:
	if name.begins_with("$"):
		return _state.get(name, null)
	if not _bindings.has(name):
		return null
	if stack.has(name):
		_report_error("reference-cycle", "A named binding refers back to itself: %s" % name, node_path)
		return null
	var statement: Dictionary = _bindings[name]
	var next_stack := stack.duplicate()
	next_stack.append(name)
	var expression: Dictionary = statement.get("expression", {})
	if expression.get("kind") == "call" and not expression.get("is_function", false):
		var call_name := str(expression.get("name", ""))
		if call_name == "Query" or call_name == "Mutation":
			return _evaluate_operation(call_name, expression.get("arguments", []), name, form_name, next_stack)
	return _evaluate_expression(expression, name, form_name, next_stack)


func _evaluate_expression(expression: Dictionary, node_path: String, form_name: String, stack: Array) -> Variant:
	match expression.get("kind", ""):
		"literal":
			return expression.get("value")
		"reference":
			var reference_name := str(expression.get("name", ""))
			return _resolve_name(reference_name, node_path + "/ref:" + reference_name, form_name, stack)
		"state_reference":
			return _state.get(str(expression.get("name", "")), null)
		"array":
			var result: Array = []
			var items: Array = expression.get("items", [])
			for index in range(items.size()):
				result.append(_evaluate_expression(items[index], "%s/%d" % [node_path, index], form_name, stack))
			return result
		"object":
			var result: Dictionary = {}
			var entries: Dictionary = expression.get("entries", {})
			for key in entries:
				result[str(key)] = _evaluate_expression(entries[key], node_path + "/" + str(key), form_name, stack)
			return result
		"unary":
			var value: Variant = _evaluate_expression(expression.get("value", {}), node_path, form_name, stack)
			if expression.get("operator") == "!":
				return not _truthy(value)
			return -_to_number(value)
		"binary":
			return _evaluate_binary(expression, node_path, form_name, stack)
		"ternary":
			var condition: Variant = _evaluate_expression(expression.get("condition", {}), node_path, form_name, stack)
			var branch: String = "when_true" if _truthy(condition) else "when_false"
			return _evaluate_expression(expression.get(branch, {}), node_path, form_name, stack)
		"member":
			var target: Variant = _evaluate_expression(expression.get("object", {}), node_path, form_name, stack)
			return _member_value(target, str(expression.get("field", "")))
		"index":
			var target: Variant = _evaluate_expression(expression.get("object", {}), node_path, form_name, stack)
			var index: Variant = _evaluate_expression(expression.get("index", {}), node_path, form_name, stack)
			return _index_value(target, index)
		"call":
			var name := str(expression.get("name", ""))
			var arguments: Array = expression.get("arguments", [])
			if expression.get("is_function", false):
				return _evaluate_function(name, arguments, node_path, form_name, stack)
			if name == "Query" or name == "Mutation":
				return _evaluate_operation(name, arguments, node_path, form_name, stack)
			if name == "Action":
				return _compile_action(expression)
			return _evaluate_component(name, arguments, node_path, form_name, stack)
		_:
			return null


func _evaluate_binary(expression: Dictionary, node_path: String, form_name: String, stack: Array) -> Variant:
	var operator := str(expression.get("operator", ""))
	var left: Variant = _evaluate_expression(expression.get("left", {}), node_path, form_name, stack)
	if operator == "&&" and not _truthy(left):
		return left
	if operator == "||" and _truthy(left):
		return left
	var right: Variant = _evaluate_expression(expression.get("right", {}), node_path, form_name, stack)
	match operator:
		"+":
			if left is String or right is String:
				return _string_value(left) + _string_value(right)
			return _to_number(left) + _to_number(right)
		"-": return _to_number(left) - _to_number(right)
		"*": return _to_number(left) * _to_number(right)
		"/":
			var divisor := _to_number(right)
			return 0.0 if is_zero_approx(divisor) else _to_number(left) / divisor
		"%":
			var divisor := _to_number(right)
			return 0.0 if is_zero_approx(divisor) else fmod(_to_number(left), divisor)
		"==": return _loose_equal(left, right)
		"!=": return not _loose_equal(left, right)
		">": return _to_number(left) > _to_number(right)
		"<": return _to_number(left) < _to_number(right)
		">=": return _to_number(left) >= _to_number(right)
		"<=": return _to_number(left) <= _to_number(right)
		"&&": return right
		"||": return right
	return null


func _evaluate_function(name: String, argument_nodes: Array, node_path: String, form_name: String, stack: Array) -> Variant:
	if not BUILTIN_FUNCTIONS.has(name):
		_report_error("unknown-function", "Function @%s is not in this renderer's allowlist." % name, node_path)
		return null
	var values: Array = []
	for argument in argument_nodes:
		values.append(_evaluate_expression(argument, node_path, form_name, stack))
	var first: Variant = values[0] if not values.is_empty() else null
	match name:
		"Count": return first.size() if first is Array else 0
		"Sum":
			var total := 0.0
			if first is Array:
				for value in first:
					total += _to_number(value)
			return total
		"First": return first[0] if first is Array and not first.is_empty() else null
		"Last": return first.back() if first is Array and not first.is_empty() else null
		"Abs": return absf(_to_number(first))
		"Round":
			var decimals := int(values[1]) if values.size() > 1 else 0
			var factor := pow(10.0, decimals)
			return floor(_to_number(first) * factor + 0.5) / factor
	return null


func _evaluate_component(name: String, argument_nodes: Array, node_path: String, form_name: String, stack: Array) -> Variant:
	if not registry.has_component(name):
		_report_error("unknown-component", "Component %s is not registered." % name, node_path)
		return null
	var definition: Dictionary = registry.get_component(name)
	var schema: Dictionary = definition.get("schema", {})
	var order: Array = schema.get("order", [])
	var property_schema: Dictionary = schema.get("props", {})
	var props: Dictionary = {}
	var bindings: Dictionary = {}
	var nested_form_name := form_name
	for index in range(order.size()):
		var property_name := str(order[index])
		var property_definition: Dictionary = property_schema.get(property_name, {})
		var raw_node: Dictionary = argument_nodes[index] if index < argument_nodes.size() else {}
		var value: Variant = null
		if index >= argument_nodes.size():
			if property_definition.get("required", false) and not property_definition.has("default"):
				_report_error("missing-required", "%s is missing required prop '%s'." % [name, property_name], node_path)
				return null
			value = property_definition.get("default")
		elif property_definition.get("bindable", false) and raw_node.get("kind") == "state_reference":
			var bound_name := str(raw_node.get("name", ""))
			bindings[property_name] = bound_name
			value = _state.get(bound_name, property_definition.get("default"))
		elif property_definition.get("type") == "action":
			value = _compile_action(raw_node)
		else:
			value = _evaluate_expression(raw_node, "%s/%s" % [node_path, property_name], nested_form_name, stack)
		if property_name == "name" and name == "Form":
			nested_form_name = str(value)
		if property_name == "children" or property_name == "control":
			# Re-evaluate these values under the nearest form scope when applicable.
			if index < argument_nodes.size():
				value = _evaluate_expression(raw_node, "%s/%s" % [node_path, property_name], nested_form_name, stack)
		if property_name == "action" or property_name == "actions":
			if property_definition.get("type") == "action":
				value = _compile_action(raw_node)
		if not _matches_schema_type(value, str(property_definition.get("type", "any"))):
			if property_definition.has("default"):
				value = property_definition["default"]
			else:
				_report_error("type-mismatch", "%s.%s received the wrong value type." % [name, property_name], node_path)
				if property_definition.get("required", false):
					return null
				continue
		if value == null and property_definition.get("required", false):
			if property_definition.has("default"):
				value = property_definition["default"]
			else:
				_report_error("null-required", "%s.%s cannot be null." % [name, property_name], node_path)
				return null
		if property_definition.get("type") == "component_array":
			value = _keep_components(value)
		props[property_name] = value
	if argument_nodes.size() > order.size():
		_report_error("excess-args", "%s ignored %d extra arguments." % [name, argument_nodes.size() - order.size()], node_path)

	var component_node := {
		"kind": "component",
		"type": name,
		"node_id": node_path,
		"props": props,
		"bindings": bindings,
		"custom": bool(definition.get("custom", false)),
		"renderer": str(definition.get("renderer", "")),
	}
	if name == "Button":
		_actions_by_id[node_path] = {"action": props.get("action", {}), "form_name": form_name}
	if name == "Form":
		_form_actions[str(props.get("name", ""))] = props.get("actions", {})
	if name == "Input" or name == "Select":
		var group_name := form_name if not form_name.is_empty() else "__page__"
		if not _fields_by_form.has(group_name):
			_fields_by_form[group_name] = {}
		var field_name := str(props.get("name", ""))
		_fields_by_form[group_name][field_name] = {"value": props.get("value"), "componentType": "input" if name == "Input" else "select"}
	return component_node


func _evaluate_operation(name: String, argument_nodes: Array, node_path: String, form_name: String, stack: Array) -> Dictionary:
	var tool_name: Variant = _evaluate_expression(argument_nodes[0], node_path + "/tool", form_name, stack) if argument_nodes.size() > 0 else ""
	var args: Variant = _evaluate_expression(argument_nodes[1], node_path + "/args", form_name, stack) if argument_nodes.size() > 1 else {}
	var defaults: Variant = _evaluate_expression(argument_nodes[2], node_path + "/defaults", form_name, stack) if name == "Query" and argument_nodes.size() > 2 else {}
	return {
		"kind": "operation",
		"operation": name,
		"id": node_path,
		"tool": str(tool_name),
		"args": args if args is Dictionary else {},
		"defaults": defaults if defaults is Dictionary else {},
	}


func _compile_action(node: Dictionary) -> Dictionary:
	if node.get("kind") == "call" and node.get("name") == "Action" and not node.get("is_function", false):
		var action_nodes: Array = []
		var arguments: Array = node.get("arguments", [])
		if not arguments.is_empty() and arguments[0].get("kind") == "array":
			for child in arguments[0].get("items", []):
				var compiled: Variant = _compile_action(child)
				if compiled is Dictionary:
					for item in compiled.get("actions", []):
						action_nodes.append(item)
		return {"kind": "actions", "actions": action_nodes}
	if node.get("kind") == "call" and node.get("is_function", false):
		var action_name := str(node.get("name", ""))
		if ACTION_NAMES.has(action_name) or registry.has_action(action_name):
			return {"kind": "actions", "actions": [{"name": action_name, "arguments": node.get("arguments", [])}]}
	_report_error("invalid-action", "Action props accept only Action([...]) or an allowlisted @Action call.", "")
	return {"kind": "actions", "actions": []}


func _execute_action(action: Dictionary, node_id: String, form_name: String) -> void:
	var name := str(action.get("name", ""))
	var arguments: Array = action.get("arguments", [])
	match name:
		"Set":
			if arguments.size() < 2 or arguments[0].get("kind") != "state_reference":
				_report_error("invalid-action", "@Set expects a state variable and a value.", node_id)
				return
			var value: Variant = _evaluate_expression(arguments[1], node_id, form_name, [])
			set_state(str(arguments[0].get("name", "")), value)
		"Reset":
			for argument in arguments:
				if argument.get("kind") == "state_reference":
					var reset_name := str(argument.get("name", ""))
					set_state(reset_name, _state_defaults.get(reset_name, null))
		"ToAssistant":
			var message: Variant = _evaluate_expression(arguments[0], node_id, form_name, []) if not arguments.is_empty() else ""
			var context: Variant = _evaluate_expression(arguments[1], node_id, form_name, []) if arguments.size() > 1 else null
			_emit_conversation_event(_string_value(message), context, node_id, form_name)
		"OpenUrl":
			var url: Variant = _evaluate_expression(arguments[0], node_id, form_name, []) if not arguments.is_empty() else ""
			action_event.emit({"type": "open_url", "params": {"url": _string_value(url)}, "node_id": node_id})
		"Run":
			if arguments.is_empty() or arguments[0].get("kind") != "reference":
				_report_error("invalid-action", "@Run expects the name of a Query or Mutation binding.", node_id)
				return
			var target := str(arguments[0].get("name", ""))
			var operation: Variant = _resolve_name(target, target, form_name, [])
			if operation is Dictionary and operation.get("kind") == "operation":
				action_event.emit({
					"type": "run",
					"operation": str(operation.get("operation", "")),
					"target": target,
					"toolName": str(operation.get("tool", "")),
					"args": operation.get("args", {}),
					"node_id": node_id,
				})
			else:
				_report_error("invalid-action", "@Run target '%s' is not a Query or Mutation." % target, node_id)
		_:
			_execute_custom_action(name, arguments, node_id, form_name)


func _execute_custom_action(name: String, argument_nodes: Array, node_id: String, form_name: String) -> void:
	if not registry.has_action(name):
		_report_error("unknown-action", "Action @%s is not registered." % name, node_id)
		return
	var definition: Dictionary = registry.get_action(name)
	var schema: Dictionary = definition.get("schema", {})
	var order: Array = schema.get("order", [])
	var properties: Dictionary = schema.get("props", {})
	var params: Dictionary = {}
	for index in range(min(order.size(), argument_nodes.size())):
		var param_name := str(order[index])
		var value: Variant = _evaluate_expression(argument_nodes[index], node_id, form_name, [])
		if not _matches_schema_type(value, str(properties[param_name].get("type", "any"))):
			_report_error("type-mismatch", "Action @%s has an invalid '%s' argument." % [name, param_name], node_id)
			return
		params[param_name] = value
	for index in range(argument_nodes.size(), order.size()):
		var param_name := str(order[index])
		if properties[param_name].get("required", false) and not properties[param_name].has("default"):
			_report_error("missing-required", "Action @%s is missing '%s'." % [name, param_name], node_id)
			return
		params[param_name] = properties[param_name].get("default")
	var event := {"type": name, "params": params, "humanFriendlyMessage": "", "node_id": node_id}
	action_event.emit(event)
	var callback: Callable = definition.get("callback", Callable())
	if callback.is_valid():
		callback.call(params, {"node_id": node_id, "state": _state.duplicate(true), "form_state": _form_state(form_name)})


func _emit_conversation_event(message: String, context: Variant, node_id: String, form_name: String) -> void:
	action_event.emit({
		"type": "continue_conversation",
		"humanFriendlyMessage": message,
		"params": {"context": context},
		"formName": form_name,
		"formState": _form_state(form_name),
		"node_id": node_id,
	})


func _form_state(form_name: String) -> Dictionary:
	var key := form_name if not form_name.is_empty() else "__page__"
	var fields: Dictionary = _fields_by_form.get(key, {}).duplicate(true)
	if form_name.is_empty():
		for state_name in _state:
			fields[state_name] = _state[state_name]
	return fields


func _matches_schema_type(value: Variant, type_name: String) -> bool:
	match type_name:
		"any": return true
		"string": return value is String
		"number": return value is int or value is float
		"boolean": return value is bool
		"array": return value is Array
		"object": return value is Dictionary
		"component": return _is_component(value)
		"component_array":
			if not value is Array:
				return false
			for item in value:
				if not _is_component(item):
					return false
			return true
		"action": return value is Dictionary and value.get("kind") == "actions"
	return false


func _keep_components(value: Variant) -> Array:
	var result: Array = []
	if not value is Array:
		return result
	for item in value:
		if _is_component(item):
			result.append(item)
	return result


func _is_component(value: Variant) -> bool:
	return value is Dictionary and value.get("kind") == "component"


func _member_value(target: Variant, field: String) -> Variant:
	if target is Dictionary:
		if target.get("kind") == "component" or target.get("kind") == "operation":
			return null
		return target.get(field, null)
	if target is Array and field == "length":
		return target.size()
	if target is Array and field.is_valid_int():
		var index := int(field)
		return target[index] if index >= 0 and index < target.size() else null
	return null


func _index_value(target: Variant, index: Variant) -> Variant:
	if target is Array:
		var numeric_index := int(_to_number(index))
		return target[numeric_index] if numeric_index >= 0 and numeric_index < target.size() else null
	if target is Dictionary:
		return target.get(_string_value(index), null)
	return null


func _truthy(value: Variant) -> bool:
	if value == null:
		return false
	if value is bool:
		return value
	if value is int or value is float:
		return not is_zero_approx(float(value))
	if value is String:
		return not value.is_empty()
	return true


func _to_number(value: Variant) -> float:
	if value is int or value is float:
		return float(value)
	if value is bool:
		return 1.0 if value else 0.0
	if value is String and value.is_valid_float():
		return float(value)
	return 0.0


func _string_value(value: Variant) -> String:
	if value == null:
		return ""
	if value is bool:
		return "true" if value else "false"
	return str(value)


func _loose_equal(left: Variant, right: Variant) -> bool:
	if left == null or right == null:
		return left == right
	if (left is int or left is float or left is bool or left is String) and (right is int or right is float or right is bool or right is String):
		return is_equal_approx(_to_number(left), _to_number(right)) if not (left is String and right is String) else str(left) == str(right)
	return left == right


func _report_error(code: String, message: String, statement_id: String) -> void:
	var error := {"source": "runtime", "code": code, "message": message, "statementId": statement_id}
	_errors.append(error)
	runtime_error.emit(error.duplicate(true))
