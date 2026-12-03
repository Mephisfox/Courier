extends Logger
## @GenDomain: [addons][flat_gut][Logger][Rev: 1] Script-error capture for one child process
## @GenChain: [Godot Logger] -> (capture script errors) -> [FlatGutRunner test attribution]
## @GenUnit: Return: Monotonic error messages | SafeOverflow: Capture is bounded to one process and never changes production state
## @Invariant: Authority: Flat GUT child process | LegalPath: CLI attaches logger -> runner reads baseline/delta -> CLI detaches logger | Never: Treat warnings or ordinary push_error as script failures

const SCRIPT_ERROR_TYPE := 2
const MAX_MESSAGES := 128

var _mutex := Mutex.new()
var _messages: Array[String] = []


func _log_error(
	function: String,
	file: String,
	line: int,
	code: String,
	rationale: String,
	_editor_notify: bool,
	error_type: int,
	_script_backtraces: Array,
) -> void:
	if error_type != SCRIPT_ERROR_TYPE:
		return
	var message := rationale if not rationale.is_empty() else code
	if not file.is_empty():
		message = "%s (%s:%d)" % [message, file, line]
	_mutex.lock()
	if _messages.size() >= MAX_MESSAGES:
		_messages.pop_front()
	_messages.append(message)
	_mutex.unlock()


func count() -> int:
	_mutex.lock()
	var value := _messages.size()
	_mutex.unlock()
	return value


func messages_since(index: int) -> Array[String]:
	_mutex.lock()
	var start := clampi(index, 0, _messages.size())
	var value: Array[String] = []
	for i in range(start, _messages.size()):
		value.append(_messages[i])
	_mutex.unlock()
	return value
