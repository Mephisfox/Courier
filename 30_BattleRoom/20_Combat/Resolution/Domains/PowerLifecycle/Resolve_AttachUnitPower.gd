class_name Resolve_AttachUnitPower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PowerAttach][Rev: 2] Install or refresh a Power instance held by a unit
## @GenChain: [Starting Power or resolved holder, source and definition] -> (write a new instance at its attachment key) -> [Power change fact and trace]
## @GenUnit: Return: Attachment identity and before/after values
## @Invariant: Authority: Unit Power attachment | LegalPath: Write to the resolved holder's candidate unit | Never: Attach an ActionPower to a unit


static func attach(run: BattleCandidate, holder: String, source: String,
		definition: BattlePowerDefinition, stage: String = "") -> Dictionary:
	assert(definition.mount_location == "unit")
	var powers: Dictionary = run.table["units"][holder]["powers"]
	var power_key := BattlePowerInstance.key(definition, holder, source)
	var previous: Dictionary = powers.get(power_key, {}).duplicate(true)
	var instance := BattlePowerInstance.make_instance(holder, source, definition, power_key, run.next_power_id(), previous)
	powers[power_key] = instance
	var change := BattlePowerInstance.change_fact(previous, instance)
	run.add_fact(change, stage)
	run.record(stage, "power_changed", change.merged({"power_resource_path": definition.resource_path}))
	return {"key": power_key, "before": previous, "after": instance.duplicate(true)}
