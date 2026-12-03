class_name FlowManager_Execution
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 1] Run one root and restore each parent at its declared continuation
## @GenChain: [Root frame] -> (step, push child, return receipt, resume) -> [Root result with outward Turn requests]
## @GenUnit: Return: RS_Result on completion or failure
## @Invariant: Authority: Active stack and deferred work | LegalPath: Only the settlement authorizes dequeue | Never: Decide the next gameplay stage

var _stack: Array[EX_Frame] = []
var _actions: Array[FU_Request] = []
var _turns: Array[RS_TurnRequest] = []
var _serial := 0


func settle(run: BattleCandidate, root: EX_Frame) -> RS_Result:
	if not _stack.is_empty():
		run.failure = "结算尚未返回，不能重入根入口"
		return RS_Result.new(run.failure)
	_stack.append(root)
	while not _stack.is_empty() and run.failure.is_empty():
		var frame := _stack.back() as EX_Frame
		if frame.finished:
			var value: Variant = frame.result
			frame.leave()
			_stack.pop_back()
			if not _stack.is_empty():
				_stack.back().returned = value
			continue
		var step := frame.next_step
		if not step.is_valid():
			run.failure = "结算任务缺少继续位置：%s" % frame.label
			break
		frame.next_step = Callable()
		step.call()
		if frame.child != null:
			_stack.append(frame.child)
			frame.child = null
	if run.failure.is_empty() and not _actions.is_empty():
		run.failure = "根结算离开时仍有到界未处理的派生请求"
	while not _stack.is_empty():
		var failed_frame: EX_Frame = _stack.pop_back()
		failed_frame.leave()
	var outgoing: Array[RS_TurnRequest] = []
	if run.failure.is_empty():
		outgoing.assign(_turns)
	_actions.clear()
	_turns.clear()
	return RS_Result.new(run.failure, outgoing)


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
