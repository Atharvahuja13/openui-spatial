extends RefCounted
class_name OpenUIParser

## A deliberately bounded OpenUI Lang parser.
##
## Supported expressions: strings, numbers, booleans, null, arrays, objects,
## named/state references, component/function calls, unary operators, arithmetic,
## comparisons, boolean operators, and ternaries. It never evaluates source text.

const IDENT_START := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"
const IDENT_CONTINUE := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789"

var _tokens: Array = []
var _cursor := 0
var _errors: Array = []


func parse_statement(source: String, allow_implicit_close := false) -> Dictionary:
	_errors = []
	var normalized := source.strip_edges()
	if normalized.is_empty():
		return {"ok": false, "skip": true, "errors": []}
	if allow_implicit_close:
		normalized = implicitly_close(normalized)
	_tokens = _tokenize(normalized)
	_cursor = 0
	if not _errors.is_empty():
		return {"ok": false, "errors": _errors.duplicate(true)}

	var name_token: Dictionary = _advance()
	if name_token.get("kind") != "identifier" and name_token.get("kind") != "state":
		_fail("invalid-statement", "Expected a binding name at the start of the statement.")
		return {"ok": false, "errors": _errors.duplicate(true)}
	if not _match_value("="):
		_fail("invalid-statement", "Expected '=' after the binding name.")
		return {"ok": false, "errors": _errors.duplicate(true)}

	var expression: Dictionary = _parse_expression(0)
	if not _is_at_end():
		_fail("trailing-token", "Unexpected token after the expression: %s" % str(_peek().get("value", "")))
	if not _errors.is_empty():
		return {"ok": false, "errors": _errors.duplicate(true)}
	return {
		"ok": true,
		"statement": {
			"name": str(name_token.get("value", "")),
			"is_state": name_token.get("kind") == "state",
			"expression": expression,
		},
		"errors": [],
	}


func implicitly_close(source: String) -> String:
	## Close an unfinished stream tail so its completed structure can render.
	## A final parser pass still decides whether the expression is valid.
	var stack: Array[String] = []
	var quote := ""
	var escaped := false
	var in_comment := false
	var index := 0
	while index < source.length():
		var character := source.substr(index, 1)
		var next_character := source.substr(index + 1, 1) if index + 1 < source.length() else ""
		if in_comment:
			if character == "\n":
				in_comment = false
			index += 1
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			index += 1
			continue
		if character == "#" or (character == "/" and next_character == "/"):
			in_comment = true
			index += 1 if character == "#" else 2
			continue
		if character == "\"" or character == "'":
			quote = character
		elif character == "(" or character == "[" or character == "{":
			stack.append(character)
		elif character == ")" or character == "]" or character == "}":
			if not stack.is_empty():
				var expected_open := _opening_for(character)
				if stack.back() == expected_open:
					stack.pop_back()
		index += 1
	var closed := source
	if not quote.is_empty():
		if escaped:
			closed += "\\"
		closed += quote
	while not stack.is_empty():
		closed += _closing_for(stack.pop_back())
	return closed


func _tokenize(source: String) -> Array:
	var result: Array = []
	var index := 0
	while index < source.length():
		var character := source.substr(index, 1)
		var next_character := source.substr(index + 1, 1) if index + 1 < source.length() else ""
		if character == " " or character == "\t" or character == "\r" or character == "\n":
			index += 1
			continue
		if character == "#" or (character == "/" and next_character == "/"):
			while index < source.length() and source.substr(index, 1) != "\n":
				index += 1
			continue
		if character == "\"" or character == "'":
			var quote := character
			var value := ""
			var start := index
			index += 1
			var closed := false
			while index < source.length():
				var string_character := source.substr(index, 1)
				if string_character == quote:
					closed = true
					index += 1
					break
				if string_character == "\\" and index + 1 < source.length():
					var escaped_character := source.substr(index + 1, 1)
					if escaped_character == "u":
						var hex_digits := source.substr(index + 2, 4)
						var codepoint := _hex_codepoint(hex_digits)
						if codepoint < 0:
							_fail("invalid-unicode-escape", "A \\u escape must contain four hexadecimal digits.")
							return []
						value += String.chr(codepoint)
						index += 6
						continue
					match escaped_character:
						"n": value += "\n"
						"t": value += "\t"
						"r": value += "\r"
						"\\": value += "\\"
						"\"": value += "\""
						"'": value += "'"
						_: value += escaped_character
					index += 2
					continue
				value += string_character
				index += 1
			if not closed:
				_fail("incomplete-string", "The string literal is not closed.")
				return []
			result.append({"kind": "string", "value": value, "position": start})
			continue
		if character == "$" or character == "@":
			var prefix := character
			var start := index
			index += 1
			var name := ""
			while index < source.length() and IDENT_CONTINUE.contains(source.substr(index, 1)):
				name += source.substr(index, 1)
				index += 1
			if name.is_empty() or not IDENT_START.contains(name.substr(0, 1)):
				_fail("invalid-name", "A '$' or '@' must be followed by a name.")
				return []
			result.append({"kind": "state" if prefix == "$" else "function", "value": name, "position": start})
			continue
		if IDENT_START.contains(character):
			var name := ""
			var start := index
			while index < source.length() and IDENT_CONTINUE.contains(source.substr(index, 1)):
				name += source.substr(index, 1)
				index += 1
			result.append({"kind": "identifier", "value": name, "position": start})
			continue
		if character >= "0" and character <= "9":
			var start := index
			while index < source.length() and source.substr(index, 1) >= "0" and source.substr(index, 1) <= "9":
				index += 1
			if index < source.length() and source.substr(index, 1) == "." and index + 1 < source.length() and source.substr(index + 1, 1) >= "0" and source.substr(index + 1, 1) <= "9":
				index += 1
				while index < source.length() and source.substr(index, 1) >= "0" and source.substr(index, 1) <= "9":
					index += 1
			if index < source.length() and (source.substr(index, 1) == "e" or source.substr(index, 1) == "E"):
				index += 1
				if index < source.length() and (source.substr(index, 1) == "+" or source.substr(index, 1) == "-"):
					index += 1
				var exponent_start := index
				while index < source.length() and source.substr(index, 1) >= "0" and source.substr(index, 1) <= "9":
					index += 1
				if index == exponent_start:
					_fail("invalid-number", "The exponent is missing its digits.")
					return []
			var number_text := source.substr(start, index - start)
			result.append({"kind": "number", "value": float(number_text), "raw": number_text, "position": start})
			continue
		var two_character := character + next_character
		if ["==", "!=", ">=", "<=", "&&", "||"].has(two_character):
			result.append({"kind": "symbol", "value": two_character, "position": index})
			index += 2
			continue
		if character == "&":
			result.append({"kind": "symbol", "value": "&&", "position": index})
			index += 1
			continue
		if character == "|":
			result.append({"kind": "symbol", "value": "||", "position": index})
			index += 1
			continue
		if "=+-*/%><!?():,.[]{}".contains(character):
			result.append({"kind": "symbol", "value": character, "position": index})
			index += 1
			continue
		_fail("invalid-character", "Unsupported character '%s'." % character)
		return []
	result.append({"kind": "eof", "value": "", "position": source.length()})
	return result


func _parse_expression(minimum_precedence: int) -> Dictionary:
	var left := _parse_unary()
	while not _is_at_end():
		var operator := str(_peek().get("value", ""))
		var precedence := _precedence(operator)
		if precedence < minimum_precedence:
			break
		_advance()
		if operator == "?":
			var when_true := _parse_expression(0)
			if not _match_value(":"):
				_fail("invalid-ternary", "A ternary expression needs ':' before its false branch.")
				return {"kind": "literal", "value": null}
			var when_false := _parse_expression(precedence)
			left = {"kind": "ternary", "condition": left, "when_true": when_true, "when_false": when_false}
		else:
			var right := _parse_expression(precedence + 1)
			left = {"kind": "binary", "operator": operator, "left": left, "right": right}
	return left


func _parse_unary() -> Dictionary:
	if _match_value("!"):
		return {"kind": "unary", "operator": "!", "value": _parse_unary()}
	if _match_value("-"):
		return {"kind": "unary", "operator": "-", "value": _parse_unary()}
	return _parse_postfix()


func _parse_postfix() -> Dictionary:
	var expression := _parse_primary()
	while true:
		if _match_value("."):
			var field_token: Dictionary = _advance()
			if not ["identifier", "state", "string", "number"].has(field_token.get("kind")):
				_fail("invalid-member", "Expected a field name after '.'.")
				return expression
			var field_name := str(field_token.get("raw", field_token.get("value", "")))
			if field_token.get("kind") == "state":
				field_name = str(field_token.get("value", ""))
			expression = {"kind": "member", "object": expression, "field": field_name}
		elif _match_value("["):
			var index_expression := _parse_expression(0)
			if not _match_value("]"):
				_fail("missing-close", "Expected ']' after the index expression.")
				return expression
			expression = {"kind": "index", "object": expression, "index": index_expression}
		else:
			break
	return expression


func _parse_primary() -> Dictionary:
	if _match_value("("):
		var expression := _parse_expression(0)
		if not _match_value(")"):
			_fail("missing-close", "Expected ')' after the grouped expression.")
		return expression
	if _match_value("["):
		var items: Array = []
		while not _is_at_end() and not _check_value("]"):
			if _match_value(","):
				if _check_value("]"):
					break
			var before := _cursor
			items.append(_parse_expression(0))
			if _cursor == before:
				_fail("invalid-array", "Could not parse the next array item.")
				break
		if not _match_value("]"):
			_fail("missing-close", "Expected ']' after the array.")
		return {"kind": "array", "items": items}
	if _match_value("{"):
		var entries: Dictionary = {}
		while not _is_at_end() and not _check_value("}"):
			if _match_value(","):
				if _check_value("}"):
					break
			var key_token: Dictionary = _advance()
			if not ["identifier", "state", "string", "number"].has(key_token.get("kind")):
				_fail("invalid-object-key", "Expected a simple key in the object literal.")
				return {"kind": "object", "entries": entries}
			var key := str(key_token.get("raw", key_token.get("value", "")))
			if key_token.get("kind") == "state":
				key = str(key_token.get("value", ""))
			if not _match_value(":"):
				_fail("invalid-object", "Expected ':' after object key '%s'." % key)
				return {"kind": "object", "entries": entries}
			entries[key] = _parse_expression(0)
		if not _match_value("}"):
			_fail("missing-close", "Expected '}' after the object.")
		return {"kind": "object", "entries": entries}

	var token: Dictionary = _advance()
	match token.get("kind", ""):
		"string", "number":
			return {"kind": "literal", "value": token.get("value")}
		"state":
			return {"kind": "state_reference", "name": "$" + str(token.get("value", ""))}
		"function":
			return _parse_call(str(token.get("value", "")), true)
		"identifier":
			var name := str(token.get("value", ""))
			if name == "true":
				return {"kind": "literal", "value": true}
			if name == "false":
				return {"kind": "literal", "value": false}
			if name == "null":
				return {"kind": "literal", "value": null}
			if _check_value("("):
				return _parse_call(name, false)
			return {"kind": "reference", "name": name}
		"eof":
			_fail("missing-expression", "Expected an expression.")
			return {"kind": "literal", "value": null}
		_:
			_fail("invalid-expression", "Unexpected token '%s' in expression." % str(token.get("value", "")))
			return {"kind": "literal", "value": null}


func _parse_call(name: String, is_function: bool) -> Dictionary:
	if not _match_value("("):
		_fail("missing-open", "Expected '(' after call name '%s'." % name)
		return {"kind": "literal", "value": null}
	var arguments: Array = []
	while not _is_at_end() and not _check_value(")"):
		if _match_value(","):
			if _check_value(")"):
				break
		var before := _cursor
		arguments.append(_parse_expression(0))
		if _cursor == before:
			_fail("invalid-call", "Could not parse the next call argument.")
			break
	if not _match_value(")"):
		_fail("missing-close", "Expected ')' after call to '%s'." % name)
	return {"kind": "call", "name": name, "is_function": is_function, "arguments": arguments}


func _precedence(operator: String) -> int:
	match operator:
		"?": return 1
		"||": return 2
		"&&": return 3
		"==", "!=": return 4
		">", "<", ">=", "<=": return 5
		"+", "-": return 6
		"*", "/", "%": return 7
		_: return -1


func _match_value(value: String) -> bool:
	if _check_value(value):
		_advance()
		return true
	return false


func _check_value(value: String) -> bool:
	return not _is_at_end() and str(_peek().get("value", "")) == value


func _advance() -> Dictionary:
	var token: Dictionary = _tokens[min(_cursor, _tokens.size() - 1)]
	if not _is_at_end():
		_cursor += 1
	return token


func _peek() -> Dictionary:
	return _tokens[min(_cursor, _tokens.size() - 1)]


func _is_at_end() -> bool:
	return _tokens.is_empty() or _peek().get("kind") == "eof"


func _fail(code: String, message: String) -> void:
	_errors.append({"code": code, "message": message})


func _opening_for(closing: String) -> String:
	match closing:
		")": return "("
		"]": return "["
		"}": return "{"
		_: return ""


func _closing_for(opening: String) -> String:
	match opening:
		"(": return ")"
		"[": return "]"
		"{": return "}"
		_: return ""


func _hex_codepoint(value: String) -> int:
	if value.length() != 4:
		return -1
	var result := 0
	for index in range(value.length()):
		var digit := "0123456789abcdef".find(value.substr(index, 1).to_lower())
		if digit < 0:
			return -1
		result = result * 16 + digit
	return result
