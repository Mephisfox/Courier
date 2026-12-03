class_name FlowManager_Boundaries
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Boundaries][Rev: 3] Start the named settlement for an arrived battle boundary
## @GenChain: [Progression boundary] -> (select its settlement, deliver its frozen fact when requested) -> [Root execution]
## @GenUnit: Return: Boundary task with its own completion point
## @Invariant: Authority: Boundary entry selection | LegalPath: Each boundary owns clock and response order | Never: Decide the next external opportunity


static func task(run: BattleCandidate, boundary: BD_Boundary) -> EX_Frame:
	if boundary == null:
		return Flow_Opening.task(run)
	match boundary.contract.event:
		"round_started", "round_ended", "cycle_ended":
			return Flow_RoundBoundary.task(run, boundary)
		"turn_started", "turn_ended":
			return Flow_TurnBoundary.task(run, boundary)
		"unit_entered":
			return Flow_UnitEntered.task(run, boundary)
	return EX_Frame.leaf(&"unsupported_boundary", _fail.bind(run, boundary.contract.event))


static func response(run: BattleCandidate, boundary: BD_Boundary) -> EX_Frame:
	var fact := Flow_BoundaryFacts.publish(run, boundary)
	return FlowManager_PowerResponses.task(run, fact)


static func _fail(run: BattleCandidate, event: String) -> void:
	run.failure = "未知的战斗边界：%s" % event
