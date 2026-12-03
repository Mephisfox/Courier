class_name Ctx_RequestQueues
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Requests][Rev: 5] Capture deferred skills, personal turns and boundary damage within one candidate
## @GenChain: [Bound selection and emitting cause] -> (assign request identity and queue) -> [Request delivered at the receiving stage]
## @GenUnit: Return: Ordered request batches and follow-up FIFO
## @Invariant: Authority: Request storage and delivery trace | LegalPath: Take only at the boundary that owns execution | Never: Choose when a request becomes gameplay

var _actions: Array[FU_Request] = []
var _turn_damage: Array[DD_Request] = []
var _turn_requests: Array[Dictionary] = []
var _request_serial := 0
var _action_head := 0


func enqueue_action(context: BattleCandidate, stage: String, request: FU_Request) -> void:
	request.request_id = _next_request_id(context.attempt_id)
	context.register_request(request.request_id, "follow_up_skill", request.operation_source)
	_actions.append(request)
	context.record(stage, "action_request_enqueued", request.fields(), "communication")


func pending_actions() -> int:
	return _actions.size() - _action_head


func finish_action_delivery() -> void:
	_actions.clear()
	_action_head = 0


func enqueue_regular_turn(context: BattleCandidate, actor: String, stage: String) -> Dictionary:
	var request := {"actor": actor, "request_id": _next_request_id(context.attempt_id),
		"source": context.operation_source.duplicate(true)}
	context.register_request(request["request_id"], "additional_turn", context.operation_source)
	_turn_requests.append(request)
	context.record(stage, "turn_request_enqueued", request, "communication")
	return request


func take_turn_requests() -> Array[Dictionary]:
	var batch := _turn_requests
	_turn_requests = []
	return batch


func take_next_action(context: BattleCandidate, stage: String) -> FU_Request:
	var request := _actions[_action_head]
	_action_head += 1
	context.record(stage, "action_request_taken", request.fields(), "communication")
	return request


func enqueue_turn_damage(context: BattleCandidate, stage: String,
		request: DD_Request) -> void:
	request.request_id = _next_request_id(context.attempt_id)
	context.register_request(request.request_id, "boundary_damage", request.operation_source)
	_turn_damage.append(request)
	context.record(stage, "turn_damage_request_enqueued", request.fields(), "communication")


func take_turn_damage_batch(context: BattleCandidate, stage: String) -> Array[DD_Request]:
	var batch := _turn_damage
	_turn_damage = []
	if not batch.is_empty():
		var requests := batch.map(func(request: DD_Request) -> Dictionary: return request.fields())
		context.record(stage, "turn_damage_batch_taken", {"requests": requests}, "communication")
	return batch


func _next_request_id(attempt_id: String) -> String:
	_request_serial += 1
	return "%s/request/%d" % [attempt_id, _request_serial]
