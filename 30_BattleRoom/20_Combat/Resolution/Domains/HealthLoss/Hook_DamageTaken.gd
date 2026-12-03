class_name Hook_DamageTaken
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][HealthOpening][Rev: 1] Read the mitigation of a confirmed recipient after every debit
## @GenChain: [Fixed recipient and settled energy] -> (read eligible defense and damage modifiers) -> [Provenance for the health formula]
## @GenUnit: Return: Current mitigation inputs and contributing sources
## @Invariant: Authority: Receiver formula openings | LegalPath: Read sources once per opening against the actual recipient | Never: Consume a Power

static func mitigation(run: BattleCandidate, damage: DD_HitIdentity, attack: DD_Attack,
		share: DD_Share, energy: EC_ActualChange, energy_after_all: int) -> Dictionary:
	var unit: Dictionary = run.table.units[share.recipient]
	var fields := damage.request_fields().merged(share.fields())
	var defense := Ctx_ReadAttributes.attribute(run, share.recipient, "base_defense", ["none", "damage", "action"])
	var offers := Ctx_ReadPowerContributions.at_opening(run, share.recipient, damage.action_id, "damage_mitigation", fields)
	var prior: Array[OpModifyDamageTaken] = []
	for offer in offers:
		var power := run.catalog.power(offer.power_definition)
		var modifier := power.operations[offer.operation_slot] as OpModifyDamageTaken
		for existing in prior:
			var error := OpStat_ModifyDamageTaken.order_error(existing, modifier)
			if not error.is_empty():
				run.failure = "%s / %s：%s" % [damage.id, share.recipient, error]
				return {}
		prior.append(modifier)
	var inputs := fields.merged(attack.fields()).merged({
		"remaining_energy": energy_after_all, "max_energy": unit.max_energy, "charge": energy.charge_after,
		"base_defense": defense.base, "effective_defense": defense.value, "defense_contributions": defense.contributions,
		"modifiers": Ctx_ReadPowerContributions.by_layer(offers),
		"pose_damage": share.base_pose_damage})
	run.record("damage_formula_inputs", "damage_formula_inputs", inputs)
	return {"inputs": inputs, "limited_defense": defense.limited_uses}
