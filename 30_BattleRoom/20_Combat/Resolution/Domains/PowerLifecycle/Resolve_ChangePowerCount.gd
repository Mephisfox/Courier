class_name Resolve_ChangePowerCount
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerLifecycle][Rev: 3] Change the counter of the exact responding attachment
## @GenChain: [Mounted identity and requested delta] -> (look up the instance and clamp its counter) -> [Actual change]
## @GenUnit: Return: Counter update or obsolete mount
## @Invariant: Authority: Mounted instance counter | LegalPath: Recheck exact instance identity before writing | Never: Update a replacement's counter

static func change(run: BattleCandidate, power: Dictionary, delta: int, stage: String) -> PL_CountChange:
	var holder: String = power["holder"]
	var live := BattlePowerInstance.active_at(run, power["ownership"], holder, power["power_key"], power["instance_id"])
	if live.is_empty():
		return PL_CountChange.new(0, 0, 0, "power_no_longer_active")
	var before: int = live["count"]
	var after := clampi(before + delta, 0, live["max_count"])
	var receipt := PL_CountChange.new(before, after, live["max_count"])
	if after == before:
		return receipt
	var previous := live.duplicate(true)
	live["count"] = after
	run.add_fact(BattlePowerInstance.change_fact(previous, live), stage)
	return receipt
