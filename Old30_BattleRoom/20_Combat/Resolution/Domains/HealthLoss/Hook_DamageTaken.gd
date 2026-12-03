class_name Hook_DamageTaken
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][HealthOpening][Rev: 1] Read mitigation and lethal substitutions at their two public openings
## @GenChain: [Fixed recipient and settled energy] -> (read eligible defense; read survival only on a lethal result) -> [Provenance for the health formula]
## @GenUnit: Return: Current mitigation values or the adopted survival offer
## @Invariant: Authority: Receiver formula openings | LegalPath: Read sources once per opening against the actual recipient | Never: Consume a Power

const TAKEN_PERCENT := "damage_taken_percent"
const SURVIVE_LETHAL_PRIORITY := "survive_lethal_priority"
const RECEIVER_FIELDS := DD_HitIdentity.REQUEST_FIELDS + DD_Share.EVENT_FIELDS
const CONTRIBUTIONS := {
	TAKEN_PERCENT: {"type": TYPE_INT, "min": 0, "max": 10000, "fields": RECEIVER_FIELDS, "use_scopes": ["none", "damage", "action"]},
	SURVIVE_LETHAL_PRIORITY: {"type": TYPE_INT, "min": 0, "fields": RECEIVER_FIELDS, "ownership": ["unit"]},
}

static func mitigation(run: BattleCandidate, damage: DD_HitIdentity, attack: DD_Attack,
		share: DD_Share, energy: EC_ActualChange, energy_after_all: int) -> Dictionary:
	var unit: Dictionary = run.table.units[share.recipient]
	var fields := damage.request_fields().merged(share.fields())
	var defense := Ctx_ReadAttributes.attribute(run, share.recipient, "base_defense", ["none", "damage", "action"])
	var offers := Ctx_ReadPowerContributions.at_opening(run, share.recipient, damage.action_id, TAKEN_PERCENT, fields)
	var inputs := fields.merged(attack.fields()).merged({
		"remaining_energy": energy_after_all, "max_energy": unit.max_energy, "charge": energy.charge_after,
		"base_defense": defense.base, "effective_defense": defense.value, "defense_contributions": defense.contributions,
		"modifiers": Ctx_ReadPowerContributions.by_layer(Ctx_ReadPowerContributions.in_key_order(offers)),
		"pose_damage": share.base_pose_damage})
	run.record("damage_formula_inputs", "damage_formula_inputs", inputs)
	return {"inputs": inputs, "limited_defense": defense.limited_uses}

## Only a lethal write opens this choice. Larger priority wins; ties keep first attachment.
static func survival(run: BattleCandidate, damage: DD_HitIdentity, share: DD_Share,
		pending: int) -> Dictionary:
	var health: int = run.table.units[share.recipient].hp
	if pending < health or health <= 0:
		return {}
	var fields := damage.request_fields().merged(share.fields())
	var candidates := Ctx_ReadPowerContributions.at_opening(run, share.recipient, damage.action_id, SURVIVE_LETHAL_PRIORITY, fields)
	var adopted := {}
	for contribution in candidates:
		if adopted.is_empty() or contribution["value"] > adopted["value"]:
			adopted = contribution
	if not candidates.is_empty():
		run.record("damage_survival", "survival_adopted", fields.merged({
			"candidates": candidates, "adopted": adopted, "lethal_damage": pending, "hp": health}))
	return adopted
