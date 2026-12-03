class_name BattleCandidate
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Transaction][Rev: 18] Isolate one attempt, its domain writes and causal identities
## @GenChain: [Committed table and admitted input] -> (bind causal identities and observe newly recorded facts inside this candidate) -> [Isolated settlement and evidence]
## @GenUnit: Return: Candidate and ordered records tied to one attempt
## @Invariant: Authority: Correlation IDs during an attempt | LegalPath: Capture reads and results at the producing operation | Never: Infer execution identity from the final table

var table: Dictionary
var catalog: BattleCatalog
var input_record := InputRecord.new()
var requests := Ctx_RequestQueues.new()
var limits := Ctx_ResolutionLimits.new()
var action: Ctx_ActionInstance
var damage: DD_HitIdentity
var failure := ""
var operation_source: Dictionary = {}

var command_id: String
var attempt_id: String
var _step: int
var _prefix: String
var _insertion_serial := 0
var _action_serial := 0
var _damage_serial := 0
var _event_serial := 0
var _power_serial := 0
var _event_id := ""
var _event := ""
var _event_stage := ""
var _active_causes: Array[String] = []
var _last_response := 0
var _parents: Dictionary = {}
var _damage_stack: Array[DD_HitIdentity] = []
var _events: Array[Dictionary] = []


func _init(previous: Dictionary, content: BattleCatalog, submitted_id: String, id: String) -> void:
	table = previous.duplicate(true)
	catalog = content
	_step = int(previous["step"]) + 1
	attempt_id = id
	_prefix = "%s/%d" % [previous["table_id"], _step]
	command_id = submitted_id
	input_record.fact_appended.connect(_observe_fact)


func _observe_fact(fact: Dictionary) -> void:
	UltimateCounter.observe(self, fact)


func insertion_id(kind: String) -> String:
	_insertion_serial += 1
	return "%s/%s/%d" % [attempt_id, kind, _insertion_serial]


func begin_action(request: Dictionary) -> void:
	_action_serial += 1
	action = Ctx_ActionInstance.new("%s/action/%d" % [_prefix, _action_serial], BattleTurnState.turn_id(table), request)
	var parent := action.request_id if not action.request_id.is_empty() else _current_cause()
	_parents[action.id] = {"parent_id": parent, "kind": "action", "skill": action.skill}
	_active_causes.append(action.id)


func end_action() -> void:
	_active_causes.pop_back()
	action = null


func begin_damage(instance: DD_HitIdentity) -> void:
	_damage_stack.append(damage)
	_damage_serial += 1
	instance.id = "%s/damage/%d" % [_prefix, _damage_serial]
	var parent := instance.request.request_id if not instance.request.request_id.is_empty() else _current_cause()
	_parents[instance.id] = {"parent_id": parent, "kind": "damage", "recipient": instance.request.requested_target,
		"segment": operation_source.get("segment", 0), "target_index": operation_source.get("target_index", 0)}
	_active_causes.append(instance.id)
	damage = instance


func end_damage() -> void:
	_active_causes.pop_back()
	damage = _damage_stack.pop_back() if not _damage_stack.is_empty() else null


func begin_event(event_name: String, stage: String) -> void:
	_event_serial += 1
	var id := "%s/event/%d" % [_prefix, _event_serial]
	_parents[id] = {"parent_id": _current_cause(), "kind": "fact", "event": event_name, "stage": stage}
	enter_event(id)


func enter_event(id: String) -> void:
	_events.append({"id": _event_id, "name": _event, "stage": _event_stage})
	_active_causes.append(id)
	_event_id = id
	_event = _parents[id]["event"]
	_event_stage = _parents[id]["stage"]


func current_event_id() -> String:
	return _event_id


func current_action_id() -> String:
	return action.id if action != null else ""


func current_request_id() -> String:
	if damage != null:
		return damage.deferred_request_id
	return action.request_id if action != null else ""


func current_request_source() -> Dictionary:
	if damage != null:
		return damage.deferred_request_source
	return action.request_operation_source if action != null else {}


func current_damage_id() -> String:
	return damage.id if damage != null else ""


func _current_hit_index() -> int:
	return damage.request.index if damage != null and damage.request.confirms_hit else 0


func next_power_id() -> String:
	_power_serial += 1
	return "%s/power/%d" % [_prefix, _power_serial]


func end_event() -> void:
	_active_causes.pop_back()
	var previous: Dictionary = _events.pop_back() if not _events.is_empty() else {}
	_event_id = previous.get("id", "")
	_event = previous.get("name", "")
	_event_stage = previous.get("stage", "")


func _current_cause() -> String:
	return _active_causes.back() if not _active_causes.is_empty() else attempt_id


func register_request(request_id: String, request_kind: String, origin: Dictionary) -> void:
	_parents[request_id] = {"parent_id": _current_cause(), "kind": request_kind,
		"power_instance_id": origin.get("power_instance_id", ""), "reaction_id": origin.get("reaction_id", "")}


func begin_response(info: Dictionary) -> bool:
	_last_response += 1
	var response_id := "%s/response/%d" % [_prefix, _last_response]
	_parents[response_id] = {"parent_id": _event_id, "kind": "response", "reaction_id": info["reaction_id"],
		"power_instance_id": info["power_instance_id"], "power_id": info["power_id"]}
	if not _admit(response_id):
		return false
	_active_causes.append(response_id)
	return true


func end_response() -> void:
	_active_causes.pop_back()


func admit_follow_up(request: Dictionary) -> bool:
	return _admit(request["request_id"])


func _admit(cause_id: String) -> bool:
	if not failure.is_empty():
		return false
	var details := limits.admit(cause_id, _events.size())
	if details.is_empty():
		return true
	var chain: Array[Dictionary] = []
	var ancestor := cause_id
	while _parents.has(ancestor):
		var step: Dictionary = _parents[ancestor].duplicate()
		step["id"] = ancestor
		chain.push_front(step)
		ancestor = step["parent_id"]
	details["cause_chain"] = chain
	record("resolution_limit", "resolution_limit", details)
	failure = "本次结算的响应或派生超出结算上限"
	return false


func record(stage: String, kind: String, details: Dictionary = {}, dimension: String = "logic", fact_sequence := 0) -> void:
	input_record.append_trace(_execution_context(details), stage, kind, details, dimension, fact_sequence)


func add_fact(fact: Dictionary, stage: String = "", event_details: Dictionary = {}) -> Dictionary:
	var fact_stage := _event_stage if stage.is_empty() else stage
	return input_record.append_fact(_execution_context(fact), fact, fact_stage, event_details)


func _execution_context(details: Dictionary) -> Dictionary:
	var turn := BattleTurnState.active(table)
	var fields := {
		"attempt_id": attempt_id, "command_id": command_id, "step": _step,
		"cause_id": _current_cause(), "parent_cause_id": _parents.get(_current_cause(), {}).get("parent_id", ""),
		"round": table["round"], "phase": table["phase"], "round_id": table.get("round_id", ""),
		"turn_id": turn.get("id", ""), "turn_kind": turn.get("kind", ""), "turn_actor": turn.get("actor", ""),
		"playback_id": details.get("playback_id", table.get("playback_id", "")),
		"actor": details.get("actor", action.actor if action != null else ""),
		"action_id": current_action_id(), "parent_action_id": action.parent_action_id if action != null else "",
		"damage_id": current_damage_id(), "hit_index": _current_hit_index(),
		"share_id": details.get("share_id", ""),
		"event_id": _event_id, "event": _event, "request_id": details.get("request_id", current_request_id()),
		"operation_source": operation_source.duplicate(true), "request_operation_source": current_request_source().duplicate(true),
	}
	return fields.merged(table.get("replacement_execution", {}))


func add_resource_fact(unit: Dictionary, stage: String = "") -> void:
	add_fact({"kind": "resources", "target": unit["id"], "energy": unit["energy"], "charge": unit["charge"]}, stage)


func seal_candidate() -> void:
	table["step"] = _step
	input_record.bind_playback(table.get("playback_id", ""))
