extends RefCounted
class_name OpenUIStream

## Incremental line collector for OpenUI Lang.
## Completed statements are parsed once. Only the unfinished tail is reparsed as
## chunks arrive. Forward references are resolved later by OpenUIRuntime.

var _parser: OpenUIParser = OpenUIParser.new()
var _source := ""
var _prepared_source := ""
var _scan_source := ""
var _cursor := 0
var _pending := ""
var _brackets: Array[String] = []
var _quote := ""
var _escaped := false
var _comment := false
var _ternary_balance := 0
var _finished := false
var _statements: Array = []
var _bindings: Dictionary = {}
var _errors: Array = []


func reset() -> void:
	_source = ""
	_prepared_source = ""
	_scan_source = ""
	_reset_program_state()
	_finished = false


func _reset_program_state() -> void:
	_cursor = 0
	_pending = ""
	_brackets.clear()
	_quote = ""
	_escaped = false
	_comment = false
	_ternary_balance = 0
	_statements.clear()
	_bindings.clear()
	_errors.clear()


func push_chunk(chunk: String) -> Dictionary:
	if _finished:
		reset()
	_source += chunk
	_apply_prepared_source(_extract_program(_source, false), false)
	return snapshot()


func finish() -> Dictionary:
	if _finished:
		return snapshot()
	_apply_prepared_source(_extract_program(_source, true), true)
	_consume_available_text(true)
	if not _pending.strip_edges().is_empty():
		_accept_statement(_pending, true)
	_pending = ""
	_finished = true
	return snapshot()


func set_text(text: String, complete := true) -> Dictionary:
	reset()
	push_chunk(text)
	return finish() if complete else snapshot()


func snapshot() -> Dictionary:
	var visible_bindings: Dictionary = _bindings.duplicate(true)
	if not _pending.strip_edges().is_empty():
		var provisional: Dictionary = _parser.parse_statement(_pending, true)
		if provisional.get("ok", false):
			var statement: Dictionary = provisional["statement"]
			var statement_name := str(statement["name"])
			# A temporary implicit close never replaces an already completed value.
			if not _bindings.has(statement_name):
				visible_bindings[statement_name] = statement
	return {
		"bindings": visible_bindings,
		"statements": _statements.duplicate(true),
		"errors": _errors.duplicate(true),
		"source": _source,
		"program": _prepared_source,
		"pending": _pending,
		"complete": _finished,
	}


func _apply_prepared_source(next_source: String, final_input: bool) -> void:
	if next_source == _prepared_source:
		return
	if not next_source.begins_with(_prepared_source):
		# A later code fence can change which part of the response is the program.
		# In that case discard the old statement cache and reconcile from the start.
		_reset_program_state()
	_scan_source = next_source
	_prepared_source = next_source
	_consume_available_text(final_input)


func _extract_program(source: String, final_input: bool) -> String:
	var lines: PackedStringArray = source.split("\n", true)
	var outside: Array[String] = []
	var fenced_blocks: Array[String] = []
	var active_lines: Array[String] = []
	var in_fence := false
	var skip_fence := false
	var found_fence := false
	var block_has_statement := false
	var any_block_has_statement := false
	var outside_text := ""
	for line_index in range(lines.size()):
		var line := str(lines[line_index])
		var trimmed := line.strip_edges()
		if not in_fence:
			if trimmed.begins_with("```"):
				found_fence = true
				in_fence = true
				var fence_tail := trimmed.trim_prefix("```").strip_edges()
				var tag := ""
				var inline_code := ""
				if not fence_tail.is_empty():
					var parts := fence_tail.split(" ", true, 1)
					tag = str(parts[0]).to_lower()
					if parts.size() > 1:
						inline_code = str(parts[1])
				skip_fence = tag == "openui-js"
				active_lines.clear()
				block_has_statement = false
				if not skip_fence and not inline_code.is_empty():
					active_lines.append(inline_code)
					block_has_statement = _looks_like_statement(inline_code)
				continue
			outside.append(line)
			continue
		if trimmed.begins_with("```") and trimmed.trim_prefix("```").strip_edges().is_empty():
			if not skip_fence:
				var block := "\n".join(active_lines)
				fenced_blocks.append(block)
				any_block_has_statement = any_block_has_statement or block_has_statement or _looks_like_statement(block)
			in_fence = false
			skip_fence = false
			active_lines.clear()
			continue
		if not skip_fence:
			active_lines.append(line)
			block_has_statement = block_has_statement or _looks_like_statement(line)
	if in_fence and not skip_fence:
		var unfinished_block := "\n".join(active_lines)
		fenced_blocks.append(unfinished_block)
		any_block_has_statement = any_block_has_statement or block_has_statement or _looks_like_statement(unfinished_block)
	outside_text = "\n".join(outside)
	if not found_fence:
		return source
	if any_block_has_statement or (not final_input and in_fence):
		return "\n".join(fenced_blocks)
	if _looks_like_statement(outside_text):
		return outside_text
	return "\n".join(fenced_blocks)


func _looks_like_statement(text: String) -> bool:
	var matcher := RegEx.new()
	matcher.compile("(?m)^\\s*(?:\\$)?[A-Za-z_][A-Za-z0-9_]*\\s*=")
	return matcher.search(text) != null


func _consume_available_text(final_input := false) -> void:
	while _cursor < _scan_source.length():
		var character := _scan_source.substr(_cursor, 1)
		var next_character := _scan_source.substr(_cursor + 1, 1) if _cursor + 1 < _scan_source.length() else ""
		if not _quote.is_empty():
			_pending += character
			if _escaped:
				_escaped = false
			elif character == "\\":
				_escaped = true
			elif character == _quote:
				_quote = ""
			_cursor += 1
			continue
		if _comment:
			if character != "\n":
				_pending += character
				_cursor += 1
				continue
			_comment = false
		if character == "/" and next_character.is_empty() and not final_input:
			# A line comment can be split exactly between its two slashes.
			break
		if character == "#" or (character == "/" and next_character == "/"):
			_pending += character
			_cursor += 1
			if character == "/":
				_pending += "/"
				_cursor += 1
			_comment = true
			continue
		if character == "\n":
			if not _brackets.is_empty() or _ternary_balance > 0:
				_pending += character
				_cursor += 1
				continue
			var next_non_whitespace := _next_non_whitespace(_cursor + 1)
			if next_non_whitespace == -1 and not final_input:
				# The next line can begin with '?' and continue this statement.
				break
			var next_token := _scan_source.substr(next_non_whitespace, 1) if next_non_whitespace >= 0 else ""
			_pending += character
			_cursor += 1
			if next_token == "?":
				continue
			_finalize_pending()
			continue
		_pending += character
		if character == "\"" or character == "'":
			_quote = character
		elif character == "(" or character == "[" or character == "{":
			_brackets.append(character)
		elif character == ")" or character == "]" or character == "}":
			var matching_open := _opening_for(character)
			if not _brackets.is_empty() and _brackets.back() == matching_open:
				_brackets.pop_back()
		elif _brackets.is_empty() and character == "?":
			_ternary_balance += 1
		elif _brackets.is_empty() and character == ":" and _ternary_balance > 0:
			_ternary_balance -= 1
		_cursor += 1
	if final_input and _cursor < _scan_source.length():
		# This path is reserved for a final slash with no second slash to form a comment.
		_pending += _scan_source.substr(_cursor)
		_cursor = _scan_source.length()


func _next_non_whitespace(start: int) -> int:
	var index := start
	while index < _scan_source.length():
		var character := _scan_source.substr(index, 1)
		if character != " " and character != "\t" and character != "\r" and character != "\n":
			return index
		index += 1
	return -1


func _finalize_pending() -> void:
	var source_line := _pending.strip_edges()
	if not source_line.is_empty():
		_accept_statement(source_line, false)
	_pending = ""


func _accept_statement(source_line: String, allow_implicit_close: bool) -> void:
	var parsed: Dictionary = _parser.parse_statement(source_line, allow_implicit_close)
	if parsed.get("skip", false):
		return
	if not parsed.get("ok", false):
		for error in parsed.get("errors", []):
			var recorded: Dictionary = error.duplicate(true)
			recorded["source"] = source_line
			_errors.append(recorded)
		return
	var statement: Dictionary = parsed["statement"]
	var name := str(statement["name"])
	if _bindings.has(name):
		_statements.erase(_bindings[name])
	_bindings[name] = statement
	_statements.append(statement)


func _opening_for(closing: String) -> String:
	match closing:
		")": return "("
		"]": return "["
		"}": return "{"
		_: return ""
