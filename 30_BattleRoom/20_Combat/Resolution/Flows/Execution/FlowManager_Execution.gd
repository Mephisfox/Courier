class_name FlowManager_Execution
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 2] Run one root and restore each parent at its declared continuation
## @GenChain: [Root frame] -> (step, push child, return receipt, resume, record crossings) -> [Root result and actual execution route]
## @GenUnit: Return: RS_Result on completion or failure with ordered handoff evidence
## @Invariant: Authority: Active stack and deferred work | LegalPath: Only the settlement authorizes dequeue | Never: Decide the next gameplay stage

var _stack: Array[EX_Frame] = []
var _actions: Array[FU_Request] = []
var _turns: Array[RS_TurnRequest] = []
var _serial := 0
var _frame_serial := 0
var _frame_routes: Dictionary[EX_Frame, FrameRoute] = {}
var _current_route: FrameRoute


class FrameRoute:
	var id: int
	var root_id: int
	var task: String
	var parent_frame_id := 0
	var parent_task := ""
	var caller_step := ""
	var resume_step := ""
	var step := ""
	var started := false
	var child_frame_id := 0
	var child_task := ""


func trace_context() -> Dictionary:
	if _current_route == null:
		return {}
	return {"root_id": _current_route.root_id, "frame_id": _current_route.id, "frame_step": _current_route.step}


func settle(run: BattleCandidate, root: EX_Frame) -> RS_Result:
	if not _stack.is_empty():
		run.failure = "结算尚未返回，不能重入根入口"
		return RS_Result.new(run.failure)
	var root_route := _push(root)
	while not _stack.is_empty() and run.failure.is_empty():
		var frame := _stack.back() as EX_Frame
		_current_route = _frame_routes[frame]
		if frame.finished:
			var value: Variant = frame.result
			frame.leave()
			_stack.pop_back()
			_frame_routes.erase(frame)
			if not _stack.is_empty():
				var parent := _stack.back() as EX_Frame
				parent.returned = value
				if _current_route.started:
					var parent_route := _frame_routes[parent]
					parent_route.child_frame_id = _current_route.id
					parent_route.child_task = _current_route.task
			continue
		var step := frame.next_step
		if not step.is_valid():
			run.failure = "结算任务缺少继续位置：%s" % frame.label
			break
		frame.next_step = Callable()
		_record_running_step(run, _current_route, str(step.get_method()), frame)
		step.call()
		if frame.child != null:
			_push(frame.child, _current_route, str(frame.next_step.get_method()))
			frame.child = null
	if run.failure.is_empty() and not _actions.is_empty():
		run.failure = "根结算离开时仍有到界未处理的派生请求"
	while not _stack.is_empty():
		var failed_frame: EX_Frame = _stack.pop_back()
		_current_route = _frame_routes[failed_frame]
		run.record("execution", "route_exit", {"task": _current_route.task, "step": _current_route.step,
			"parent_frame_id": _current_route.parent_frame_id, "started": _current_route.started,
			"reason": run.failure}, "route")
		failed_frame.leave()
		_frame_routes.erase(failed_frame)
	var outgoing: Array[RS_TurnRequest] = []
	if run.failure.is_empty():
		outgoing.assign(_turns)
	_actions.clear()
	_turns.clear()
	_current_route = root_route
	run.record("execution", "route_root_end", {"task": root_route.task, "step": root_route.step,
		"status": "settled" if run.failure.is_empty() else "failed", "reason": run.failure}, "route")
	_current_route = null
	return RS_Result.new(run.failure, outgoing)


func _push(frame: EX_Frame, parent: FrameRoute = null, continuation := "") -> FrameRoute:
	_stack.append(frame)
	_frame_serial += 1
	var route := FrameRoute.new()
	route.id = _frame_serial
	route.task = str(frame.label)
	route.root_id = route.id
	if parent != null:
		route.root_id = parent.root_id
		route.parent_frame_id = parent.id
		route.parent_task = parent.task
		route.caller_step = parent.step
		route.resume_step = continuation
	_frame_routes[frame] = route
	return route


func _record_running_step(run: BattleCandidate, route: FrameRoute, method: String, frame: EX_Frame) -> void:
	route.step = method
	# A pushed frame may be discarded before it runs. Record entry only at dispatch.
	if not route.started:
		route.started = true
		run.record("execution", "route_enter", {"task": route.task, "step": method,
			"frame_script": frame.get_script().resource_path,
			"parent_frame_id": route.parent_frame_id, "parent_task": route.parent_task,
			"caller_step": route.caller_step, "resume_step": route.resume_step}, "route")
	elif route.child_frame_id > 0:
		# A finished child alone does not prove the parent resumed.
		var details := {"task": route.task, "step": method, "child_frame_id": route.child_frame_id,
			"child_task": route.child_task}
		var receipt := _receipt_fields(frame.returned)
		if not receipt.is_empty():
			details["receipt"] = receipt
		run.record("execution", "route_resume", details, "route")
		route.child_frame_id = 0
		route.child_task = ""


func _receipt_fields(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	# Existing communication carriers expose their recorded results through fields().
	if value is RefCounted and value.has_method("fields"):
		var fields: Variant = value.fields()
		if fields is Dictionary:
			return fields
	return {}


func submit_action(run: BattleCandidate, stage: String, request: FU_Request) -> Dictionary:
	request.request_id = _request_id(run)
	run.register_request(request.request_id, "follow_up_skill", request.operation_source)
	_actions.append(request)
	var fields := request.fields()
	run.record(stage, "action_request_enqueued", fields, "communication")
	return fields


func next_action(run: BattleCandidate) -> FU_Request:
	if _actions.is_empty():
		return null
	var request: FU_Request = _actions.pop_front()
	run.record("derived_actions", "action_request_taken", request.fields(), "communication")
	return request


func pending_actions() -> int:
	return _actions.size()


func submit_turn(run: BattleCandidate, actor: String, stage: String, origin: Dictionary) -> Dictionary:
	var request := RS_TurnRequest.new(actor, _request_id(run), origin)
	run.register_request(request.request_id, "additional_turn", origin)
	_turns.append(request)
	var fields := request.fields()
	run.record(stage, "turn_request_enqueued", fields, "communication")
	return fields


func _request_id(run: BattleCandidate) -> String:
	_serial += 1
	return "%s/request/%d" % [run.attempt_id, _serial]
