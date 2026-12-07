class_name Flow_TurnBoundary
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][TurnBoundary][Rev: 1] Settle personal Prepare or Finish before returning to Progression
## @GenChain: [Turn boundary] -> (capture participants, await the response, tick captured mounts, settle recovery and deferred skills) -> [Turn progression]
## @GenUnit: Return: Completed personal boundary
## @Invariant: Authority: Turn-boundary rule order | LegalPath: Recover after Finish responses and expiry | Never: Close the Turn or count its completion

var run: BattleCandidate
var boundary: BD_Boundary
var due: Array[PL_DuePower]


static func task(candidate: BattleCandidate, entered: BD_Boundary) -> EX_Frame:
	var turn := Flow_TurnBoundary.new()
	turn.run = candidate
	turn.boundary = entered
	return turn.start(entered.contract.event, turn._respond)


func _respond() -> void:
	var clock := "turn_prepare" if boundary.contract.event == "turn_started" else "turn_finish"
	due = Resolve_PowerClock.capture(run, Flow_BoundaryRules.regular_actor(boundary), clock)
	call_child(FlowManager_Boundaries.response(run, boundary), _tick)


func _tick() -> void:
	var next := _recover if boundary.contract.event == "turn_ended" else _follow_ups
	call_child(FlowManager_PowerLifecycle.tick_task(run, due, boundary.contract.stage), next)


func _recover() -> void:
	var amount := Flow_BoundaryRules.recovery_amount(run, boundary)
	if amount == 0:
		advance(_follow_ups)
		return
	var actor: String = boundary.fields.actor
	call_child(FlowManager_EnergyChange.task(run, actor, actor, amount, boundary.contract.stage,
		FlowManager_EnergyChange.Delivery.BY_ENERGY_FLOW), _record_recovery)


func _record_recovery() -> void:
	Flow_BoundaryRules.record_recovery(run, boundary, returned as EC_ActualChange)
	advance(_follow_ups)


func _follow_ups() -> void:
	call_child(FlowManager_DerivedActions.task(run), finish)
