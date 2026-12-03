class_name EX_Frame
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 1] Retain the next named step of a single running task
## @GenChain: [Parent settlement] -> (suspend at a continuation or finish one child) -> [Execution resumes the owner]
## @GenUnit: Return: Child receipt at the saved continuation
## @Invariant: Authority: Control position | LegalPath: Each step advances, calls one child or finishes | Never: Store domain rules on the frame

var label: StringName
var next_step: Callable
var child: EX_Frame
var returned: Variant
var result: Variant
var finished := false
var _leaf_work: Callable


static func leaf(task_name: StringName, work: Callable) -> EX_Frame:
	var frame := EX_Frame.new()
	frame._leaf_work = work
	return frame.start(task_name, frame._perform_leaf)


func start(task_name: StringName, first_step: Callable) -> EX_Frame:
	label = task_name
	next_step = first_step
	return self


func advance(continuation: Callable) -> void:
	next_step = continuation


func call_child(task: EX_Frame, continuation: Callable) -> void:
	child = task
	next_step = continuation


func finish(value: Variant = null) -> void:
	result = value
	finished = true


func leave() -> void:
	# Called in reverse stack order on both completion and failure.
	child = null
	next_step = Callable()
	_leaf_work = Callable()
	returned = null


func _perform_leaf() -> void:
	finish(_leaf_work.call())
