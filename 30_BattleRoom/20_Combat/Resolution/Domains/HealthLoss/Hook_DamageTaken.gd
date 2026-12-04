class_name Hook_DamageTaken
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][HealthOpening][Rev: 1] Read the mitigation of a confirmed recipient after every debit
## @GenChain: [Fixed recipient and settled energy] -> (read eligible defense and damage modifiers) -> [Provenance for the health formula]
## @GenUnit: Return: Current mitigation inputs and contributing sources
## @Invariant: Authority: Receiver formula openings | LegalPath: Read sources once per opening against the actual recipient | Never: Consume a Power

static var DEFENSE: Dictionary = {
	"event": "read_defense", "target": "power.holder", "combine": "state",
	"operations": {"modify_defense": {"implementation": OpStat_ModifyDefense, "spending": ["none"]}},
}
static var MITIGATION: Dictionary = {
	"event": "damage_mitigation", "target": "power.holder", "combine": "damage_factor",
	"fields": DD_HitIdentity.REQUEST_FIELDS + DD_Share.EVENT_FIELDS,
	"operations": {"modify_damage_taken": {"implementation": OpStat_ModifyDamageTaken, "spending": ["none"]}},
}


static func mitigation(run: BattleCandidate, damage: DD_HitIdentity, attack: DD_Attack,
		share: DD_Share, energy: EC_ActualChange, energy_after_all: int) -> Dictionary:
	var unit: Dictionary = run.table.units[share.recipient]
	var fields := damage.request_fields().merged(share.fields())
	var defense := Ctx_ReadAttributes.attribute(run, share.recipient, "base_defense", DEFENSE)
	var offers := Ctx_ReadPowerContributions.at_opening(run, share.recipient, damage.action_id, MITIGATION, fields)
	var prior: Array[BattleOperationSpec] = []
	for offer in offers:
		var power := run.catalog.power(offer.power_definition)
		var modifier := power.operations[offer.operation_slot]
		for existing in prior:
			var error := order_error(existing, modifier)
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
	return inputs


static func order_error(first: BattleOperationSpec, second: BattleOperationSpec) -> String:
	if first is OpModifyDamageTaken and second is OpModifyDamageTaken:
		return OpStat_ModifyDamageTaken.order_error(first, second)
	return "承伤倍率之间缺少合算规则"
