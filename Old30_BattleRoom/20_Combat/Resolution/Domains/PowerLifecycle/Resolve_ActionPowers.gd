class_name Resolve_ActionPowers
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ActionPower][Rev: 3] Own the eligibility and lifetime of attachments limited to one action
## @GenChain: [Compatible lifetime, active action and holder] -> (mount at a holder-scoped key and retire at action finish) -> [Effects within the same action]
## @GenUnit: Return: Before and after attachment snapshots and retirement records
## @Invariant: Authority: Action-scoped Power lifetime | LegalPath: Retire every attachment at Action.Finish | Never: Write ActionPower into the unit table


static func accepts_lifetime(definition: BattlePowerDefinition) -> bool:
	return definition.duration_clock == "battle" and definition.duration == 0 and definition.use_scope == "none" and definition.uses == 0


static func attach(run: BattleCandidate, holder: String, source: String,
		definition: BattlePowerDefinition, stage: String) -> Dictionary:
	var action := run.action
	var key := BattlePowerInstance.key(definition, holder, source, true)
	var before: Dictionary = action.powers.get(key, {}).duplicate(true)
	var instance := BattlePowerInstance.make_instance(holder, source, definition, key, run.next_power_id(), before)
	instance["ownership"] = "action"
	action.powers[key] = instance
	run.record(stage, "action_power_attached", {
		"power_key": key, "power_instance_id": instance["instance_id"], "holder": holder,
		"definition": definition.id, "resource_path": definition.resource_path, "before": before, "after": instance,
	})
	return {"key": key, "before": before, "after": instance.duplicate(true)}


static func retire(run: BattleCandidate, action: Ctx_ActionInstance, stage: String) -> void:
	for key: String in action.powers:
		var instance: Dictionary = action.powers[key]
		run.record(stage, "action_power_cleared", {
			"power_key": key, "power_instance_id": instance["instance_id"], "holder": instance["holder"],
			"before": instance,
		})
	action.powers.clear()
