class_name FlatGutExternalRunner
extends RefCounted
## @GenDomain: [addons][flat_gut][ExternalProcess][Rev: 1] Parent-owned child process watchdog
## @GenChain: [EditorPlugin] -> (spawn -> drain -> wall-clock/no-progress watchdog -> kill) -> [result dictionary]
## @GenUnit: Return: Child stdout, stderr, exit code, and timeout state | SafeOverflow: Kill the exact child and return infrastructure exit 2
## @Invariant: Authority: Parent process owns the watchdog | LegalPath: OS.execute_with_pipe -> poll -> OS.kill | Never: Wait synchronously or leave an unbounded child process

const DEFAULT_BUDGET_SECONDS := 60.0
const NO_PROGRESS_SECONDS := 30.0


func run(arguments: Array[String], budget_seconds: float = DEFAULT_BUDGET_SECONDS) -> Dictionary:
	var process := OS.execute_with_pipe(OS.get_executable_path(), arguments, false)
	var pid := int(process.get("pid", -1))
	if pid <= 0:
		return _failure("spawn", "Flat GUT process could not be started", "")
	var stdout := ""
	var stderr := ""
	var started := Time.get_ticks_msec()
	var last_progress := started
	var tree := Engine.get_main_loop() as SceneTree
	while OS.is_process_running(pid):
		var before := stdout.length() + stderr.length()
		stdout += _drain(process.get("stdio", null))
		stderr += _drain(process.get("stderr", null))
		if stdout.length() + stderr.length() > before:
			last_progress = Time.get_ticks_msec()
		var now := Time.get_ticks_msec()
		if float(now - started) / 1000.0 >= maxf(budget_seconds, 1.0):
			return _terminate(pid, process, stdout, stderr, "watchdog_timeout", "Flat GUT exceeded its fixed process budget")
		if float(now - last_progress) / 1000.0 >= NO_PROGRESS_SECONDS:
			return _terminate(pid, process, stdout, stderr, "watchdog_no_progress", "Flat GUT produced no output progress")
		if tree == null:
			OS.delay_msec(25)
		else:
			await tree.process_frame
	stdout += _drain(process.get("stdio", null))
	stderr += _drain(process.get("stderr", null))
	var process_exit_code := OS.get_process_exit_code(pid)
	var child_result := _decode_result(stdout)
	var exit_code := process_exit_code
	var ok := process_exit_code == 0
	var error_type := "" if ok else "child_process"
	var message := ""
	if not child_result.is_empty():
		var reported_exit_code := int(child_result.get("exit_code", process_exit_code))
		if process_exit_code == 0 or reported_exit_code != 0:
			exit_code = reported_exit_code
			ok = bool(child_result.get("ok", exit_code == 0)) and exit_code == 0
			error_type = String(child_result.get("error_type", "")) if exit_code != 0 else ""
			message = String(child_result.get("message", ""))
	return {
		"ok": ok,
		"exit_code": exit_code,
		"process_exit_code": process_exit_code,
		"error_type": error_type,
		"message": message,
		"stdout": stdout,
		"stderr": stderr,
		"child_result": child_result,
		"timed_out": false,
		"termination_failed": false
	}


func _terminate(
	pid: int,
	process: Dictionary,
	stdout: String,
	stderr: String,
	error_type: String,
	message: String
) -> Dictionary:
	OS.kill(pid)
	var deadline := Time.get_ticks_msec() + 1000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(25)
	var termination_failed := OS.is_process_running(pid)
	stdout += _drain(process.get("stdio", null))
	stderr += _drain(process.get("stderr", null))
	return {
		"ok": false,
		"exit_code": 2,
		"error_type": error_type,
		"message": message,
		"stdout": stdout,
		"stderr": stderr,
		"timed_out": true,
		"termination_failed": termination_failed
	}


func _failure(error_type: String, message: String, output: String) -> Dictionary:
	return {
		"ok": false,
		"exit_code": 2,
		"error_type": error_type,
		"message": message,
		"stdout": output,
		"stderr": "",
		"timed_out": false,
		"termination_failed": false
	}


func _drain(pipe: Variant) -> String:
	if not pipe is FileAccess:
		return ""
	var file := pipe as FileAccess
	var output := ""
	while not file.eof_reached():
		var chunk := file.get_buffer(4096)
		if chunk.is_empty():
			break
		output += chunk.get_string_from_utf8()
	return output


func _decode_result(output: String) -> Dictionary:
	var lines := output.split("\n", false)
	for index in range(lines.size() - 1, -1, -1):
		var line := lines[index].strip_edges()
		if line.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary and parsed.has("exit_code"):
			return parsed
	return {}
