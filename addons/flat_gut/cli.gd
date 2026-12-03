extends SceneTree
## @GenDomain: [addons][flat_gut][CLI][Rev: 1] Headless test process boundary
## @GenChain: [Godot --script] -> (parse fixed args -> FlatGutRunner) -> [stdout JSON + exit code]
## @GenUnit: Return: Process exit 0/1/2 | SafeOverflow: Unknown arguments, discovery errors, or watchdog timeout exit 2
## @Invariant: Authority: One child process owns one suite run | LegalPath: CLI -> runner -> tests | Never: Attach to editor debugger or execute dynamic source payloads
## Usage: Run with exactly one of --tier=gold|silver|copper, --suite=name, or --all; pass --help for syntax.

const FlatGutRunner := preload("res://addons/flat_gut/runner.gd")
const FlatGutLogger := preload("res://addons/flat_gut/logger.gd")

var _logger: FlatGutLogger


func _init() -> void:
	_logger = FlatGutLogger.new()
	OS.add_logger(_logger)
	call_deferred("_run")


func _run() -> void:
	var options := parse_options(OS.get_cmdline_user_args())
	if String(options["error"]).is_empty() and bool(options["help"]):
		print(usage())
		OS.remove_logger(_logger)
		quit(0)
		return
	if not String(options["error"]).is_empty():
		_print_and_quit({
			"ok": false,
			"exit_code": 2,
			"error_type": "arguments",
			"message": options["error"],
			"selection": {
				"mode": String(options["scope_mode"]) if not String(options["scope_mode"]).is_empty() else "none",
				"value": String(options["scope_value"]),
				"tiers": [],
				"test": String(options["test"]),
				"eligible_suites": []
			},
			"selected_suites": [],
			"suite_count": 0,
			"test_count": 0,
			"passed": 0,
			"failed": 0,
			"skipped": 0,
			"tests": []
		})
		return
	var runner := FlatGutRunner.new(_logger)
	var result: Dictionary = await runner.run(
		String(options["directory"]),
		String(options["scope_mode"]),
		String(options["scope_value"]),
		String(options["test"])
	)
	_print_and_quit(result, String(options["json"]))


func _print_and_quit(result: Dictionary, json_path: String = "") -> void:
	if not json_path.is_empty():
		var file := FileAccess.open(json_path, FileAccess.WRITE)
		if file == null:
			result["ok"] = false
			result["exit_code"] = 2
			result["error_type"] = "result_write"
			result["message"] = "could not write %s" % json_path
		else:
			file.store_string(JSON.stringify(result))
	OS.remove_logger(_logger)
	var output := JSON.stringify(result)
	print(output)
	quit(int(result.get("exit_code", 2)))


static func parse_options(args: PackedStringArray) -> Dictionary:
	var options := {
		"directory": "res://tests",
		"scope_mode": "",
		"scope_value": "",
		"test": "",
		"json": "",
		"help": false,
		"error": ""
	}
	for arg in args:
		if arg.begins_with("--dir="):
			options["directory"] = arg.trim_prefix("--dir=")
		elif arg == "--all":
			_set_scope(options, "all", "")
		elif arg.begins_with("--tier="):
			var tier := arg.trim_prefix("--tier=")
			if not ["gold", "silver", "copper"].has(tier):
				options["error"] = "unknown tier: %s (choose gold, silver, or copper)" % tier
			else:
				_set_scope(options, "tier", tier)
		elif arg.begins_with("--suite="):
			var suite := arg.trim_prefix("--suite=")
			if suite.is_empty():
				options["error"] = "--suite requires a suite name"
			else:
				_set_scope(options, "suite", suite)
		elif arg.begins_with("--test="):
			var test_filter := arg.trim_prefix("--test=")
			if test_filter.is_empty():
				options["error"] = "--test requires a non-empty method-name substring"
			else:
				options["test"] = test_filter
		elif arg.begins_with("--json="):
			options["json"] = arg.trim_prefix("--json=")
		elif arg == "--help":
			options["help"] = true
		elif not arg.is_empty():
			options["error"] = "unknown argument: %s" % arg
	if String(options["error"]).is_empty() and not bool(options["help"]) and String(options["scope_mode"]).is_empty():
		options["error"] = "select a range with --tier=gold|silver|copper, --suite=name, or --all; --test alone is not a range"
	return options


static func usage() -> String:
	return "Flat GUT usage:\n  --tier=gold|silver|copper  Run one tier\n  --suite=name              Run test_<name>.gd from any tier folder\n  --all                     Run gold and silver only\n  --test=substring          Filter test method names within the selected scope\n  --dir=res://tests         Select the tests root\n  --json=path               Write the structured result to a file\n\nTiers: gold=frozen authoritative baseline; silver=continuing behavior contract; copper=current-task acceptance or investigation.\nEvery suite declares @TestTier and @TestBasis in its header and lives in the matching tier folder. `support/` is helpers, not a tier.\nExit codes: 0 passed, 1 test failures, 2 command or infrastructure failure."


static func _set_scope(options: Dictionary, mode: String, value: String) -> void:
	if not String(options["scope_mode"]).is_empty():
		options["error"] = "choose only one range selector: --tier, --suite, or --all"
		return
	options["scope_mode"] = mode
	options["scope_value"] = value
