class_name FlowManager_Boundaries
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Flow][Rev: 1] Route progression boundaries to automatic rules and their response windows
## @GenChain: [Opening, clock or seat change] -> (capture, publish, respond, deliver, tick) -> [Progression resumes]
## @GenUnit: Return: Boundary completely settled or candidate failure
## @Invariant: Authority: Order at each automatic boundary | LegalPath: Wait for children before pending work | Never: Inspect seats, calculate recovery or evaluate a Power


static func opening(run: BattleCandidate) -> void:
	Flow_BoundaryRules.record_participants(run)
	for values in Flow_BoundaryRules.opening_values(run):
		var energy := ResolveManager_Energy.apply(run, values.recipient, values.energy_delta)
		var charge := Resolve_Charge.add(run, values.recipient, values.charge_delta)
		Flow_BoundaryRules.record_opening_values(run, values, energy, charge)
	FlowManager_PowerLifecycle.starting_powers(run)


static func round_started(run: BattleCandidate, boundary: BD_Boundary) -> void:
	var due := Resolve_PowerClock.capture(run, Flow_BoundaryRules.faction_members(run, boundary), "round_prepare")
	FlowManager_PowerLifecycle.tick(run, due, boundary.contract.stage)
	if not run.failure.is_empty():
		return
	var cycle := Flow_BoundaryRules.on_allied_round(run, boundary)
	if cycle != null:
		respond_and_deliver(run, cycle)
	if run.failure.is_empty():
		respond_and_deliver(run, boundary)
	if run.failure.is_empty():
		FlowManager_FollowUps.settle(run)
	if run.failure.is_empty():
		Flow_BoundaryRules.publish_budget(run, boundary)


static func turn_started(run: BattleCandidate, boundary: BD_Boundary) -> void:
	clock_boundary(run, boundary, Resolve_PowerClock.capture(run, Flow_BoundaryRules.regular_actor(boundary), "turn_prepare"))


static func round_ended(run: BattleCandidate, boundary: BD_Boundary) -> void:
	clock_boundary(run, boundary, Resolve_PowerClock.capture(run, Flow_BoundaryRules.faction_members(run, boundary), "round"))


static func cycle_ended(run: BattleCandidate, boundary: BD_Boundary) -> void:
	clock_boundary(run, boundary, Resolve_PowerClock.capture(run, Flow_BoundaryRules.all_members(run), "cycle"))


static func turn_ended(run: BattleCandidate, boundary: BD_Boundary) -> void:
	var due := Resolve_PowerClock.capture(run, Flow_BoundaryRules.regular_actor(boundary), "turn_finish")
	respond_and_deliver(run, boundary)
	if not run.failure.is_empty():
		return
	FlowManager_PowerLifecycle.tick(run, due, boundary.contract.stage)
	if not run.failure.is_empty():
		return
	var recovery := Flow_BoundaryRules.recovery_amount(run, boundary)
	if recovery != 0:
		var change := FlowManager_EnergyChange.change(run, boundary.fields.actor, boundary.fields.actor, recovery, boundary.contract.stage)
		if not run.failure.is_empty():
			return
		Flow_BoundaryRules.record_recovery(run, boundary, change)
	FlowManager_FollowUps.settle(run)


static func unit_entered(run: BattleCandidate, boundary: BD_Boundary) -> void:
	respond_and_deliver(run, boundary)
	if run.failure.is_empty():
		FlowManager_FollowUps.settle(run)


static func clock_boundary(run: BattleCandidate, boundary: BD_Boundary, due: Array[PL_DuePower]) -> void:
	respond_and_deliver(run, boundary)
	if not run.failure.is_empty():
		return
	FlowManager_PowerLifecycle.tick(run, due, boundary.contract.stage)
	if run.failure.is_empty():
		FlowManager_FollowUps.settle(run)


static func respond_and_deliver(run: BattleCandidate, boundary: BD_Boundary) -> void:
	var fact := Flow_BoundaryFacts.publish(run, boundary)
	FlowManager_PowerResponses.respond(run, fact)
	if not run.failure.is_empty():
		return
	for request in run.requests.take_turn_damage_batch(run, "turn_effects"):
		FlowManager_DealDamage.settle(run, request)
		if not run.failure.is_empty():
			return
