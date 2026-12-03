class_name Flow_EffectReport
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Trace][Rev: 1] Record committed operation visits under their correct causal source
## @GenChain: [Bound effect and results of actual visits] -> (scope each write and record its source and outcome) -> [Operation record for the candidate]
## @GenUnit: Return: Detached operation audit fields
## @Invariant: Authority: Operation provenance | LegalPath: Restore the previous source after children return | Never: Choose targets or decide which rule executes next

var _effect: ES_BoundEffect
var _previous_origin: Dictionary
var _visits: Array[Dictionary] = []


func _init(run: BattleCandidate, effect: ES_BoundEffect) -> void:
	_effect = effect
	_previous_origin = run.operation_source
	run.operation_source = effect.origin


func enter_visit(run: BattleCandidate, segment: int, visit: Flow_EffectTargets.Visit, sequence: int) -> void:
	if _effect.visits_units():
		run.operation_source = _effect.origin.merged({"segment": segment, "target_index": visit.index,
			"effect_target": visit.recipient}, true)
		var details := visit.sample.merged({"operation": _effect.spec.op,
			"distribution": BattleOperationSpec.Distribution.find_key(_effect.spec.distribution),
			"segment": segment, "target_index": visit.index, "index": sequence,
			"primary_target": _effect.target, "requested_target": visit.recipient})
		if not visit.available:
			details.reason = "target_unavailable"
		run.record(_effect.stage, "effect_target", details)


func leave_visit(run: BattleCandidate, segment: int, visit: Flow_EffectTargets.Visit, written: Dictionary) -> void:
	run.operation_source = _effect.origin
	if run.failure.is_empty():
		if _effect.visits_units():
			_visits.append(written.merged({"recipient": visit.recipient, "segment": segment, "target_index": visit.index}))
		else:
			_visits.append(written)


func finish(run: BattleCandidate) -> Dictionary:
	var result: Dictionary = {}
	if run.failure.is_empty():
		result = _outcome()
		var reads: Dictionary = result.get("reads", {})
		result.reads = reads.merged({"target_selector": _effect.spec.target, "target": _effect.target})
		result.merge({"operation": _effect.spec.op, "arguments": _effect.spec.arguments.duplicate(true), "changes": {}})
		if not str(result.get("reason", "")).is_empty():
			result.outcome = "skipped"
		run.record(_effect.stage, "operation", result)
	run.operation_source = _previous_origin
	return result


func _outcome() -> Dictionary:
	if not _effect.skip_reason.is_empty():
		return {"reason": _effect.skip_reason}
	if _visits.is_empty():
		return {"visits": [], "reason": "no_target"}
	if not _effect.visits_units():
		return _visits.front()
	var outcome := "unchanged"
	for entry in _visits:
		if not str(entry.get("damage_id", "")).is_empty():
			outcome = "settled"
			break
		if entry.get("actual", 0) != 0 or entry.get("outcome", "") == "write":
			outcome = "write"
	var result := {"outcome": outcome, "visits": _visits}
	if _visits.all(func(entry: Dictionary) -> bool: return not str(entry.get("reason", "")).is_empty()):
		result.reason = _visits[0].reason
	return result
