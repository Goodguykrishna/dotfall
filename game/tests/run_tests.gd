extends Node
## Runs every tests/test_*.gd. Each test file extends tests/test_base.gd and defines test_*().
## Run: Godot --headless --path game -- --scene=res://tests/run_tests.gd
## Exit code 0 = all passed.


const TIMEOUT_S := 90.0

var _current := ""


func _ready() -> void:
	# never hang the shared Godot lock: bail out if a test stalls
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(TIMEOUT_S, true, false, true).timeout.connect(func():
		printerr("TIMEOUT after %ds in %s" % [TIMEOUT_S, _current])
		get_tree().quit(2))
	var failed := 0
	var passed := 0
	for f in DirAccess.get_files_at("res://tests"):
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_base.gd":
			continue
		var script = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			failed += 1
			printerr("FAIL %s  (does not compile)" % f)
			continue
		var suite: Node = script.new()
		add_child(suite)
		for m in suite.get_method_list():
			if not m.name.begins_with("test_"):
				continue
			_current = "%s::%s" % [f, m.name]
			suite.failures.clear()
			GameState.new_game()
			await suite.call(m.name)
			if suite.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for msg in suite.failures:
					printerr("FAIL %s::%s  %s" % [f, m.name, msg])
		suite.queue_free()
	print("tests: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
