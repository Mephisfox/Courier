class_name Resolve_PowerClock
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerTick][Rev: 6] Advance exact Power instances admitted by the progression clock
## @GenChain: [Clock and holders at boundary entry] -> (capture identities, tick one still-current mount and return its departure) -> [Changed lifetimes and pending expiry result]
## @GenUnit: Return: Exact due instances and the actual removal fact for each expiry
## @Invariant: Authority: Lifetime writes and expiry delivery | LegalPath: Remove before delivering to the departed instance | Never: Tick an attachment first applied or replaced during this clock

static func capture(run: BattleCandidate, holders: Array, clock: String) -> Array[PL_DuePower]:
	var table := run.table
	var due: Array[PL_DuePower] = []
	for holder: String in holders:
		if not BattleUnitState.alive(table, holder):
			continue
		for power: Dictionary in table["units"][holder]["powers"].values():
			if power["duration_clock"] == clock:
				due.append(PL_DuePower.new(holder, power["power_key"], power["instance_id"]))
	return due


static func advance(run: BattleCandidate, item: PL_DuePower, stage: String) -> PL_Departure:
	var holder: String = item.holder
	var power_key: String = item.key
	var instance_id: String = item.instance_id
	var instance := BattlePowerInstance.active_at(run, "unit", holder, power_key, instance_id)
	if instance.is_empty() or instance["remaining_duration"] <= 0:
		return null
	var remaining: int = instance.remaining_duration - 1
	var before: Dictionary
	var after := {}
	if remaining == 0:
		before = BattlePowerInstance.detach(run, "unit", holder, power_key, instance_id)
	else:
		before = instance.duplicate(true)
		instance.remaining_duration = remaining
		after = instance
	run.record(stage, "power_duration", {"power_key": power_key,
		"power_instance_id": instance_id, "holder": holder, "before": before, "after": after})
	if remaining == 0:
		return PL_Departure.new(before, remaining)
	run.add_fact(BattlePowerInstance.change_fact(before, after), stage)
	return null
