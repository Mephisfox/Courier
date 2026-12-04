class_name InputRecord
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Record][Rev: 4] Collect ordered facts and trace rows for publication
## @GenChain: [Execution identity captured at the write] -> (stamp local sequences, link facts and attach frame identity to trace rows) -> [Publication evidence]
## @GenUnit: Return: Ordered facts and execution trace
## @Invariant: Authority: Per-input sequences | LegalPath: Stamp rows at their producer | Never: Run reactions or observe future state

var facts: Array[Dictionary] = []
var trace: Array[Dictionary] = []


func append_trace(fields: Dictionary, stage: String, kind: String, details: Dictionary,
		dimension: String, fact_sequence: int) -> void:
	fields.merge({"sequence": trace.size() + 1, "stage": stage, "dimension": dimension,
		"kind": kind, "details": details.duplicate(true)})
	if fact_sequence > 0:
		fields["fact_sequence"] = fact_sequence
	trace.append(fields)


func append_fact(fields: Dictionary, fact: Dictionary, stage: String, event_details: Dictionary = {},
		trace_context: Dictionary = {}) -> Dictionary:
	var row := fact.duplicate(true)
	row.merge(fields, true)
	row["fact_sequence"] = facts.size() + 1
	row["stage"] = stage
	facts.append(row)
	if not event_details.is_empty():
		append_trace(fields.merged(trace_context), stage, "event", event_details, "communication", row.fact_sequence)
	return row


func bind_playback(playback_id: String) -> void:
	if not playback_id.is_empty():
		for index in facts.size():
			facts[index] = facts[index].merged({"playback_id": playback_id}, true)
