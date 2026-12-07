class_name Flow_Opening
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][Opening][Rev: 2] Mount starting Powers before settling opening resource adjustments
## @GenChain: [Prepared candidate] -> (record participants, await initial mounts, settle adjustments and due actions) -> [Progression]
## @GenUnit: Return: Opening completed on the candidate
## @Invariant: Authority: Opening order | LegalPath: Apply independent energy and charge adjustments in the equipped state | Never: Spend an authored opening adjustment as a cast cost

var run: BattleCandidate


static func task(candidate: BattleCandidate) -> EX_Frame:
	var opening := Flow_Opening.new()
	opening.run = candidate
	return opening.start(&"opening", opening._install_starting_powers)


func _install_starting_powers() -> void:
	Flow_BoundaryRules.record_participants(run)
	call_child(FlowManager_PowerLifecycle.starting_task(run), _apply_values)


func _apply_values() -> void:
	for values in Flow_BoundaryRules.opening_values(run):
		var energy := Resolve_Energy.apply(run, values.recipient, values.energy_delta)
		var charge := Resolve_Charge.add(run, values.recipient, values.charge_delta)
		Flow_BoundaryRules.record_opening_values(run, values, energy, charge)
	call_child(FlowManager_DerivedActions.task(run), finish)
