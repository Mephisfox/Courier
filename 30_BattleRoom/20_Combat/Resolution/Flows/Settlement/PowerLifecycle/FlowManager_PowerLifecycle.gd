class_name FlowManager_PowerLifecycle
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerLifecycle][Rev: 3] Settle each starting mount or due instance at its owning boundary
## @GenChain: [Starting mounts or captured clock participants] -> (install or advance, await expiry response) -> [Boundary continuation]
## @GenUnit: Return: Actual application receipt or completion of the captured batch
## @Invariant: Authority: Mount and expiry delivery order | LegalPath: Remove an expired instance before responding from its snapshot | Never: Tick a mount created after capture


static func application_task(run: BattleCandidate, source: String, holder: String,
		definition: BattlePowerDefinition, stage: String, temporary := false) -> EX_Frame:
	return EX_Frame.leaf(&"apply_power", Resolve_InstallPower.apply.bind(run, source, holder, definition, stage, temporary))


static func starting_task(run: BattleCandidate) -> EX_Frame:
	return Starting.new(run)


static func tick_task(run: BattleCandidate, due: Array[PL_DuePower], stage: String) -> EX_Frame:
	return Clock.new(run, due, stage)


class Starting extends EX_Frame:
	var run: BattleCandidate
	var mounts: Array[PL_StartingPower]
	var index := 0

	func _init(candidate: BattleCandidate) -> void:
		run = candidate
		start(&"starting_powers", _capture_mounts)

	func _capture_mounts() -> void:
		mounts = Flow_PowerLifecycle.mounts(run)
		advance(_install_next)

	func _install_next() -> void:
		if index == mounts.size():
			finish()
			return
		var mount := mounts[index]
		call_child(FlowManager_PowerLifecycle.application_task(run, mount.holder, mount.holder,
			mount.definition, Flow_BoundaryRules.STAGE), _record_install)

	func _record_install() -> void:
		Flow_PowerLifecycle.record_initial(run, mounts[index], returned as PL_Application)
		index += 1
		advance(_install_next)


class Clock extends EX_Frame:
	var run: BattleCandidate
	var participants: Array[PL_DuePower]
	var stage: String
	var index := 0

	func _init(candidate: BattleCandidate, due: Array[PL_DuePower], at_stage: String) -> void:
		run = candidate
		participants = due
		stage = at_stage
		start(&"power_clock", _tick_next)

	func _tick_next() -> void:
		if index == participants.size():
			finish()
			return
		var departure := Resolve_PowerClock.advance(run, participants[index], stage)
		index += 1
		if departure == null:
			advance(_tick_next)
			return
		var expired := Flow_PowerLifecycle.publish(run, departure)
		call_child(FlowManager_PowerResponses.task(run, expired), _tick_next)
