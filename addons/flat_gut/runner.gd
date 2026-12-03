class_name FlatGutRunner
extends RefCounted
## @GenDomain: [addons][flat_gut][Runner][Rev: 3] Explicit tier/suite selection and asynchronous lifecycle
## @GenChain: [tests directory] -> (discover tier folders -> read suite metadata -> select explicit scope -> run -> report) -> [structured suite result]
## @GenUnit: Return: JSON-ready result and exit code 0/1/2 | SafeOverflow: Parse, discovery, metadata, and fixture errors become infrastructure failures
## @Invariant: Authority: One runner process owns test execution | LegalPath: CLI -> FlatGutRunner | Never: Evaluate arbitrary source strings or share state across test processes

const EXIT_OK := 0
const EXIT_ASSERTION_FAILURE := 1
const EXIT_INFRASTRUCTURE_FAILURE := 2
const VALID_TIERS := [&"gold", &"silver", &"copper"]
const ALL_TIERS := [&"gold", &"silver"]

var _abort_requested := false
var _logger: RefCounted


func _init(logger: RefCounted = null) -> void:
	_logger = logger


func request_abort() -> void:
	_abort_requested = true


func run(
	directory: String,
	scope_mode: String = "",
	scope_value: String = "",
	test_filter: String = ""
) -> Dictionary:
	var started := Time.get_ticks_msec()
	var selection := _selection(scope_mode, scope_value, test_filter)
	var scope_error := _validate_scope(scope_mode, scope_value)
	if not scope_error.is_empty():
		return _failure_result("arguments", scope_error, started, [], selection)
	var paths := _discover(directory, scope_mode, scope_value)
	if paths.is_empty():
		var empty_message := "No test suites found in the selected folders under %s" % directory
		if scope_mode == "suite":
			empty_message = "suite not found: %s" % scope_value
		elif scope_mode == "tier":
			empty_message = "no suites found for tier: %s" % scope_value
		elif scope_mode == "all":
			empty_message = "no gold or silver suites found"
		return _failure_result("discovery", empty_message, started, [], selection)
	var suite_paths: Dictionary[String, String] = {}
	var suite_records: Array[Dictionary] = []
	for path in paths:
		var suite := _suite_name(path)
		if suite.is_empty():
			return _failure_result("discovery", "Empty suite name: %s" % path, started, [], selection)
		if suite_paths.has(suite):
			return _failure_result("discovery", "Duplicate suite name %s: %s and %s" % [
				suite, suite_paths[suite], path], started, [], selection)
		suite_paths[suite] = path
		if scope_mode == "suite" and suite != scope_value:
			continue
		var metadata := _read_metadata(path, directory)
		if not bool(metadata["ok"]):
			return _failure_result("discovery", String(metadata["error"]), started, [], selection)
		metadata["suite"] = suite
		metadata["path"] = path
		suite_records.append(metadata)

	var selected_records := select_suites(suite_records, scope_mode, scope_value)
	if selected_records.is_empty():
		var no_match := "no suites matched the selected range"
		if scope_mode == "suite":
			no_match = "suite not found: %s" % scope_value
		elif scope_mode == "tier":
			no_match = "no suites found for tier: %s" % scope_value
		elif scope_mode == "all":
			no_match = "no gold or silver suites found"
		return _failure_result("discovery", no_match, started, [], selection)
	var candidate_suites: Array[Dictionary] = []
	for record in selected_records:
		candidate_suites.append({
			"suite": String(record["suite"]),
			"tier": String(record["tier"]),
			"basis": String(record["basis"])
		})
	selection["eligible_suites"] = candidate_suites

	var selected_suite_count := 0
	var selected_test_count := 0
	var passed_count := 0
	var failed_count := 0
	var skipped_count := 0
	var infrastructure_error := ""
	var infrastructure_error_type := "infrastructure"
	var test_results: Array[Dictionary] = []
	var executed_suites: Array[Dictionary] = []
	for record in selected_records:
		if _abort_requested:
			infrastructure_error = "runner aborted by watchdog"
			break
		var path := String(record["path"])
		var load_error_baseline := _script_error_count()
		var script := load(path) as Script
		var load_errors := _script_errors_since(load_error_baseline)
		if script == null or not script.can_instantiate() or not load_errors.is_empty():
			infrastructure_error_type = "test_load"
			infrastructure_error = "could not load %s" % path
			if not load_errors.is_empty():
				infrastructure_error = "%s: %s" % [infrastructure_error, "; ".join(load_errors)]
			break
		var instance := script.new() as GutTest
		if instance == null:
			infrastructure_error = "%s does not extend GutTest" % path
			break
		var suite := String(record["suite"])
		var tests := _test_names(instance, test_filter)
		if tests.is_empty():
			if scope_mode == "suite":
				infrastructure_error = "no selected tests in suite %s" % suite
				break
			continue
		var suite_setup_baseline := _script_error_count()
		var setup_ok := await _invoke_hook(instance, &"suite_setup")
		var suite_setup_errors := _script_errors_since(suite_setup_baseline)
		if not setup_ok or not suite_setup_errors.is_empty():
			infrastructure_error = "suite_setup failed for %s" % suite
			if not suite_setup_errors.is_empty():
				infrastructure_error = "%s: %s" % [infrastructure_error, "; ".join(suite_setup_errors)]
			var setup_teardown_baseline := _script_error_count()
			var setup_teardown_ok := await _invoke_hook(instance, &"suite_teardown")
			var setup_teardown_errors := _script_errors_since(setup_teardown_baseline)
			if not setup_teardown_ok or not setup_teardown_errors.is_empty():
				infrastructure_error = "%s; suite_teardown failed" % infrastructure_error
			break
		selected_suite_count += 1
		executed_suites.append({
			"suite": suite,
			"tier": String(record["tier"]),
			"basis": String(record["basis"]),
			"test_count": tests.size()
		})
		for test_name in tests:
			selected_test_count += 1
			var result := await _run_test(instance, suite, test_name)
			test_results.append(result)
			if bool(result["skipped"]):
				skipped_count += 1
			elif bool(result["passed"]):
				passed_count += 1
			else:
				failed_count += 1
			if _abort_requested:
				infrastructure_error = "runner aborted by watchdog"
				break
		var teardown_baseline := _script_error_count()
		var teardown_ok := await _invoke_hook(instance, &"suite_teardown")
		var teardown_errors := _script_errors_since(teardown_baseline)
		if not teardown_ok or not teardown_errors.is_empty():
			infrastructure_error = "suite_teardown failed for %s" % suite
			if not teardown_errors.is_empty():
				infrastructure_error = "%s: %s" % [infrastructure_error, "; ".join(teardown_errors)]
		if not infrastructure_error.is_empty():
			break
	if not infrastructure_error.is_empty():
		return _failure_result(
			infrastructure_error_type,
			infrastructure_error,
			started,
			test_results,
			selection,
			executed_suites,
			selected_suite_count,
			selected_test_count,
			passed_count,
			failed_count,
			skipped_count
		)
	if selected_test_count == 0:
		return _failure_result("selection", "no tests matched the selected range and --test filter", started, [], selection)
	var exit_code := EXIT_ASSERTION_FAILURE if failed_count > 0 else EXIT_OK
	return {
		"ok": exit_code == EXIT_OK,
		"exit_code": exit_code,
		"error_type": "",
		"message": "",
		"selection": selection,
		"selected_suites": executed_suites,
		"suite_count": selected_suite_count,
		"test_count": selected_test_count,
		"passed": passed_count,
		"failed": failed_count,
		"skipped": skipped_count,
		"duration_ms": Time.get_ticks_msec() - started,
		"tests": test_results
	}


static func select_suites(
	suites: Array[Dictionary],
	scope_mode: String,
	scope_value: String = ""
) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	for suite in suites:
		var tier := StringName(suite.get("tier", ""))
		var suite_name := String(suite.get("suite", ""))
		var matches := false
		match scope_mode:
			"all":
				matches = ALL_TIERS.has(tier)
			"tier":
				matches = tier == StringName(scope_value)
			"suite":
				matches = suite_name == scope_value
		if matches:
			selected.append(suite)
	return selected


func _validate_scope(scope_mode: String, scope_value: String) -> String:
	if scope_mode.is_empty():
		return "select a range with --tier=gold|silver|copper, --suite=name, or --all; --test alone is not a range"
	if not ["all", "tier", "suite"].has(scope_mode):
		return "unknown range selector: %s" % scope_mode
	if scope_mode == "all":
		if not scope_value.is_empty():
			return "--all cannot be combined with another range selector"
		return ""
	if scope_value.is_empty():
		return "--%s requires a value" % ("tier" if scope_mode == "tier" else "suite")
	if scope_mode == "tier" and not VALID_TIERS.has(StringName(scope_value)):
		return "unknown tier: %s (choose gold, silver, or copper)" % scope_value
	return ""


func _selection(scope_mode: String, scope_value: String, test_filter: String) -> Dictionary:
	var selected_mode := scope_mode if not scope_mode.is_empty() else "none"
	var tiers: Array[String] = []
	if scope_mode == "all":
		tiers = ["gold", "silver"]
	elif scope_mode == "tier" and not scope_value.is_empty():
		tiers = [scope_value]
	return {
		"mode": selected_mode,
		"value": scope_value,
		"tiers": tiers,
		"test": test_filter,
		"eligible_suites": []
	}


func _read_metadata(path: String, directory: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "test file disappeared during discovery: %s" % path}
	return parse_suite_metadata(FileAccess.get_file_as_string(path), path, directory)


static func parse_suite_metadata(source: String, path: String, directory: String) -> Dictionary:
	var tier := ""
	var basis := ""
	var tier_declarations := 0
	var basis_declarations := 0
	var first_line := true
	for line in source.split("\n"):
		var text := String(line).strip_edges()
		if first_line:
			first_line = false
			if not text.begins_with("extends "):
				break
			continue
		if text.is_empty() or not text.begins_with("##"):
			break
		if text.begins_with("## @TestTier:"):
			tier_declarations += 1
			tier = text.trim_prefix("## @TestTier:").strip_edges().to_lower()
		elif text.begins_with("## @TestBasis:"):
			basis_declarations += 1
			basis = text.trim_prefix("## @TestBasis:").strip_edges()
	if tier_declarations != 1:
		return {"ok": false, "error": "%s must declare ## @TestTier exactly once" % path}
	if basis_declarations != 1:
		return {"ok": false, "error": "%s must declare ## @TestBasis exactly once" % path}
	if not VALID_TIERS.has(StringName(tier)):
		return {"ok": false, "error": "%s must declare ## @TestTier: gold|silver|copper" % path}
	if basis.is_empty():
		return {"ok": false, "error": "%s must declare a non-empty ## @TestBasis: ..." % path}
	var folder_tier := ""
	var normalized_path := path.replace("\\", "/")
	var normalized_root := directory.replace("\\", "/").trim_suffix("/")
	for known_tier in VALID_TIERS:
		var folder := normalized_root.path_join(String(known_tier))
		if normalized_path.begins_with(folder + "/"):
			folder_tier = String(known_tier)
			break
	if folder_tier.is_empty():
		return {"ok": false, "error": "%s must be placed under tests/gold, tests/silver, or tests/copper" % path}
	if folder_tier != tier:
		return {"ok": false, "error": "%s declares tier %s but is in the %s folder" % [path, tier, folder_tier]}
	return {"ok": true, "tier": tier, "basis": basis}


func _run_test(instance: GutTest, suite: String, test_name: StringName) -> Dictionary:
	var started := Time.get_ticks_msec()
	instance.begin_test()
	if instance.is_suite_skipped():
		return _test_result(suite, test_name, true, false, instance, started, instance.get_skip_reason())
	var hook_failure := ""
	var error_baseline := _script_error_count()
	if not await _invoke_hook(instance, &"before_each"):
		hook_failure = "before_each failed"
	if hook_failure.is_empty() and not instance.is_test_skipped():
		if not await _invoke_hook(instance, test_name):
			hook_failure = "%s failed" % String(test_name)
	if not await _invoke_hook(instance, &"after_each"):
		if hook_failure.is_empty():
			hook_failure = "after_each failed"
	await instance.run_cleanups()
	var script_errors := _script_errors_since(error_baseline)
	if not script_errors.is_empty():
		hook_failure = "script error: %s" % "; ".join(script_errors)
	var skipped := instance.is_test_skipped()
	var failures := instance.get_failures()
	var passed := not skipped and hook_failure.is_empty() and failures.is_empty()
	var message := instance.get_skip_reason() if skipped else "; ".join(failures)
	if not hook_failure.is_empty():
		message = hook_failure if message.is_empty() else "%s; %s" % [hook_failure, message]
	return _test_result(suite, test_name, skipped, passed, instance, started, message, hook_failure)


func _test_result(
	suite: String,
	test_name: StringName,
	skipped: bool,
	passed: bool,
	instance: GutTest,
	started: int,
	message: String,
	hook_failure: String = ""
) -> Dictionary:
	return {
		"suite": suite,
		"test": String(test_name),
		"passed": passed,
		"skipped": skipped,
		"assertion_count": instance.get_assertion_count(),
		"duration_ms": Time.get_ticks_msec() - started,
		"message": message,
		"error_type": "infrastructure" if not hook_failure.is_empty() else ("assertion" if not passed and not skipped else "")
	}


func _invoke_hook(instance: GutTest, method_name: StringName) -> bool:
	if not instance.has_method(method_name):
		return true
	var value: Variant = await instance.call(method_name)
	return not (value is bool and not value)


func _script_error_count() -> int:
	if _logger == null or not _logger.has_method("count"):
		return 0
	return int(_logger.call("count"))


func _script_errors_since(baseline: int) -> Array[String]:
	if _logger == null or not _logger.has_method("messages_since"):
		return []
	var value: Variant = _logger.call("messages_since", baseline)
	if value is Array:
		var messages: Array[String] = []
		for item: Variant in value:
			messages.append(String(item))
		return messages
	return []


func _test_names(instance: GutTest, test_filter: String) -> Array[StringName]:
	var names: Array[StringName] = []
	for info: Dictionary in instance.get_method_list():
		var name := String(info.get("name", ""))
		if not name.begins_with("test_"):
			continue
		if not test_filter.is_empty() and not name.contains(test_filter):
			continue
		names.append(StringName(name))
	names.sort()
	return names


func _suite_name(path: String) -> String:
	return path.get_file().get_basename().trim_prefix("test_")


func _discover(directory: String, scope_mode: String, scope_value: String) -> Array[String]:
	var tier_names: Array[String] = ["gold", "silver", "copper"]
	if scope_mode == "tier":
		tier_names = [scope_value]
	elif scope_mode == "all":
		tier_names = ["gold", "silver"]
	var paths: Array[String] = []
	for tier in tier_names:
		_collect_directory(directory.path_join(tier), paths)
	paths.sort()
	return paths


func _collect_directory(directory: String, paths: Array[String]) -> void:
	var handle := DirAccess.open(directory)
	if handle == null:
		return
	handle.list_dir_begin()
	var name := handle.get_next()
	while not name.is_empty():
		if name.begins_with("."):
			name = handle.get_next()
			continue
		var path := directory.path_join(name)
		if handle.current_is_dir():
			_collect_directory(path, paths)
		elif name.begins_with("test_") and name.ends_with(".gd"):
			paths.append(path)
		name = handle.get_next()
	handle.list_dir_end()


func _failure_result(
	error_type: String,
	message: String,
	started: int,
	tests: Array[Dictionary] = [],
	selection: Dictionary = {},
	selected_suites: Array[Dictionary] = [],
	suite_count: int = 0,
	test_count: int = -1,
	passed: int = 0,
	failed: int = 0,
	skipped: int = 0
) -> Dictionary:
	return {
		"ok": false,
		"exit_code": EXIT_INFRASTRUCTURE_FAILURE,
		"error_type": error_type,
		"message": message,
		"selection": selection,
		"selected_suites": selected_suites,
		"suite_count": suite_count,
		"test_count": tests.size() if test_count < 0 else test_count,
		"passed": passed,
		"failed": failed,
		"skipped": skipped,
		"duration_ms": Time.get_ticks_msec() - started,
		"tests": tests
	}
