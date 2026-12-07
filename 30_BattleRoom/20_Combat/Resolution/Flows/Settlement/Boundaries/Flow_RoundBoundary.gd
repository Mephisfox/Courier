class_name Flow_RoundBoundary
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][FactionBoundary][Rev: 1] Settle faction Prepare, Finish and cycle Finish
## @GenChain: [Reached faction or cycle handoff] -> (capture clocks, deliver the named facts, await deferred casts) -> [Progression]
## @GenUnit: Return: Completed faction boundary
## @Invariant: Authority: Clock, response and deferred delivery order | LegalPath: On Prepare expire captured mounts before cycle and round responses | Never: Grant a personal turn

var run: BattleCandidate
var boundary: BD_Boundary
var due: Array[PL_DuePower]


static func task(candidate: BattleCandidate, entered: BD_Boundary) -> EX_Frame:
	var frame := Flow_RoundBoundary.new()
	frame.run = candidate
	frame.boundary = entered
	if entered.contract.event == "round_started":
		return frame.start(&"round_prepare", frame._prepare_clock)
	return frame.start(entered.contract.event, frame._finish_response)


func _prepare_clock() -> void:
	var members := Flow_BoundaryRules.faction_members(run, boundary)
	due = Resolve_PowerClock.capture(run, members, "round_prepare")
	call_child(FlowManager_PowerLifecycle.tick_task(run, due, boundary.contract.stage), _start_cycle)


func _start_cycle() -> void:
	var cycle := Flow_BoundaryRules.on_allied_round(run, boundary)
	if cycle != null:
		call_child(FlowManager_Boundaries.response(run, cycle), _start_round)
	else:
		advance(_start_round)


func _start_round() -> void:
	call_child(FlowManager_Boundaries.response(run, boundary), _prepare_follow_ups)


func _prepare_follow_ups() -> void:
	call_child(FlowManager_DerivedActions.task(run), _publish_budget)


func _publish_budget() -> void:
	Flow_BoundaryRules.publish_budget(run, boundary)
	finish()


func _finish_response() -> void:
	if boundary.contract.event == "cycle_ended":
		due = Resolve_PowerClock.capture(run, Flow_BoundaryRules.all_members(run), "cycle")
	else:
		due = Resolve_PowerClock.capture(run, Flow_BoundaryRules.faction_members(run, boundary), "round_finish")
	call_child(FlowManager_Boundaries.response(run, boundary), _finish_clock)


func _finish_clock() -> void:
	call_child(FlowManager_PowerLifecycle.tick_task(run, due, boundary.contract.stage), _finish_follow_ups)


func _finish_follow_ups() -> void:
	call_child(FlowManager_DerivedActions.task(run), finish)
