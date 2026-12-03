class_name FlowManager_PowerLifecycle
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Visit starting mounts and complete each clock participant before the next
## @GenChain: [Opening or due powers] -> (apply each mount or tick, publish and settle expiry) -> [Completed boundary]
## @GenUnit: Return: Control after all requested participants
## @Invariant: Authority: Starting and expiry order | LegalPath: Route one result before taking the next | Never: Inspect a unit or select which mount expires

static func starting_powers(run: BattleCandidate) -> void:
	for mount in Flow_PowerLifecycle.mounts(run):
		var receipt := ResolveManager_PowerLifecycle.apply(run, mount.holder, mount.holder,
			mount.definition, "battle_preparation")
		if not run.failure.is_empty():
			return
		Flow_PowerLifecycle.record_initial(run, mount, receipt)


static func tick(run: BattleCandidate, due: Array[PL_DuePower], stage: String) -> void:
	for item in due:
		var departure := Resolve_PowerClock.advance(run, item, stage)
		if departure != null:
			var fact := Flow_PowerLifecycle.publish(run, departure)
			FlowManager_PowerResponses.respond(run, fact)
			if not run.failure.is_empty():
				return
