class_name Ctx_FactRecorder
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Facts][Rev: 6] Record one settled result with its causal identity
## @GenChain: [Owner's contract and actual result] -> (stamp fact and trace together, freeze the delivered fact) -> [Fact available to the enclosing flow]
## @GenUnit: Return: Recorded fact with identity and sequence
## @Invariant: Authority: Fact recording | LegalPath: Snapshot the producer's actual result | Never: Dispatch rules or change gameplay state


static func publish(run: BattleCandidate, contract: Dictionary, fields: Dictionary) -> PR_PublishedFact:
	if not run.failure.is_empty():
		return null
	var stage: String = contract["stage"]
	var event_name: String = contract["event"]
	run.begin_event(event_name, stage)
	var details := fields.merged({"target_field": contract["target_field"]})
	if contract.has("delivery_unit"):
		details["delivery_unit"] = contract["delivery_unit"]
		details["response_scopes"] = Ctx_FactContractIndex.scopes(contract)
	var published := run.add_fact(fields.merged({"kind": event_name}, true), stage, details)
	_freeze(published)
	run.end_event()
	return PR_PublishedFact.new(contract, published)


static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for child: Variant in value.values():
			_freeze(child)
		value.make_read_only()
	elif value is Array:
		for child: Variant in value:
			_freeze(child)
		value.make_read_only()
