extends SceneTree

const OpenUIParserScript = preload("res://addons/openui_spatial/openui_parser.gd")
const OpenUIStreamScript = preload("res://addons/openui_spatial/openui_stream.gd")
const OpenUIRuntimeScript = preload("res://addons/openui_spatial/openui_runtime.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for fixture_name in ["basic_dashboard.oui", "postfix_and_objects.oui", "state_action.oui"]:
		var source := FileAccess.get_file_as_string("res://tests/fixtures/" + fixture_name)
		_expect(not source.is_empty(), "fixture loads: " + fixture_name)
		if source.is_empty():
			continue
		var batch := _parse_in_one_chunk(source)
		_expect(batch.get("errors", []).is_empty(), "batch fixture parses: " + fixture_name)
		_expect(batch.get("bindings", {}).has("root"), "fixture has a root binding: " + fixture_name)
		for chunk_size in [1, 2, 3, 7, 17, 41]:
			var streamed := _parse_in_chunks(source, chunk_size)
			_expect(streamed.get("bindings", {}) == batch.get("bindings", {}), "chunk-size %d bindings match: %s" % [chunk_size, fixture_name])
			_expect(streamed.get("errors", []) == batch.get("errors", []), "chunk-size %d errors match: %s" % [chunk_size, fixture_name])
			_expect(streamed.get("statements", []) == batch.get("statements", []), "chunk-size %d statements match: %s" % [chunk_size, fixture_name])

	_test_temporary_close()
	_test_provisional_state_default()
	_test_state_action()
	if _failures == 0:
		print("OpenUI Spatial project-authored checks passed.")
		quit(0)
	else:
		push_error("%d OpenUI Spatial check(s) failed." % _failures)
		quit(1)


func _parse_in_one_chunk(source: String) -> Dictionary:
	var stream = OpenUIStreamScript.new()
	stream.push_chunk(source)
	return stream.finish()


func _parse_in_chunks(source: String, chunk_size: int) -> Dictionary:
	var stream = OpenUIStreamScript.new()
	var offset := 0
	while offset < source.length():
		stream.push_chunk(source.substr(offset, chunk_size))
		offset += chunk_size
	return stream.finish()


func _test_temporary_close() -> void:
	var stream = OpenUIStreamScript.new()
	var snapshot: Dictionary = stream.push_chunk("root = Stack([title")
	_expect(snapshot.get("bindings", {}).has("root"), "implicit closing makes a partial root renderable")
	var final_snapshot: Dictionary = stream.finish()
	_expect(final_snapshot.get("complete", false), "finish marks the stream complete")


func _test_state_action() -> void:
	var source := FileAccess.get_file_as_string("res://tests/fixtures/state_action.oui")
	var snapshot := _parse_in_one_chunk(source)
	var runtime = OpenUIRuntimeScript.new()
	runtime.apply_snapshot(snapshot)
	_expect(is_equal_approx(float(runtime.get_state().get("$gravity", -1.0)), 9.81), "state default initializes")
	runtime.trigger_action_for("root")
	_expect(is_equal_approx(float(runtime.get_state().get("$gravity", -1.0)), 1.62), "allowlisted @Set action updates state")


func _test_provisional_state_default() -> void:
	var stream = OpenUIStreamScript.new()
	var runtime = OpenUIRuntimeScript.new()
	var snapshot: Dictionary = stream.push_chunk('$mission_note = "South r')
	runtime.apply_snapshot(snapshot)
	_expect(not runtime.get_state().has("$mission_note"), "an incomplete string literal is not committed as an OpenUI state default")
	snapshot = stream.push_chunk('idge sample"\nroot = Card([])')
	runtime.apply_snapshot(snapshot)
	_expect(str(runtime.get_state().get("$mission_note", "")) == "South ridge sample", "the complete state declaration becomes the exact initial value")


func _expect(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAILED: " + description)
