@tool
extends EditorPlugin
## @GenDomain: [addons][flat_gut][EditorPlugin][Rev: 1] Project test command registration
## @GenChain: [Editor Tools menu] -> (spawn Flat GUT child process) -> [JSON result + exit code]
## @GenUnit: Return: Child process ID or failure diagnostic | SafeOverflow: Refuse a missing test directory or invalid executable
## @Invariant: Authority: Flat GUT process boundary | LegalPath: Editor command -> FlatGutExternalRunner | Never: Execute test source in the editor process or own ECS state

const FlatGutExternalRunner := preload("res://addons/flat_gut/external_runner.gd")

var _run_in_progress := false


func _enter_tree() -> void:
	add_tool_menu_item("Run Flat GUT: gold + silver", _run_flat_gut)


func _exit_tree() -> void:
	remove_tool_menu_item("Run Flat GUT: gold + silver")


func _run_flat_gut() -> void:
	if _run_in_progress:
		push_warning("Flat GUT is already running; the second request was ignored.")
		return
	_run_in_progress = true
	_run_flat_gut_async.call_deferred()


func _run_flat_gut_async() -> void:
	var runner := FlatGutExternalRunner.new()
	var project_path := ProjectSettings.globalize_path("res://")
	var args: Array[String] = [
		"--headless",
		"--path",
		project_path,
		"--script",
		"res://addons/flat_gut/cli.gd",
		"--",
		"--dir=res://tests",
		"--all"
	]
	var result: Dictionary = await runner.run(args)
	_run_in_progress = false
	print(JSON.stringify(result))
