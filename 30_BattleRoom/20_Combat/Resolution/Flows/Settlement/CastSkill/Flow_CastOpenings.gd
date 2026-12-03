@tool
class_name Flow_CastOpenings
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Cast][Rev: 1] Own the ordered slots and operation bindings of an admitted cast
## @GenChain: [Skill and an explicit cast slot] -> (select using this slot's real bindings) -> [Operation positions]
## @GenUnit: Return: Authored positions available to the current slot
## @Invariant: Authority: Cast-body order | LegalPath: Bind each operation at its declared step | Never: Infer placement from Power ownership

static var SLOTS: Dictionary:
	get:
		return {
			"before": {"apply_power": OpEffect_ApplyPower},
			"damage": {"deal_damage": OpEffect_DealDamage},
			"energy": {"change_energy": OpEffect_ChangeEnergy},
			"charge": {"change_charge": OpEffect_ChangeCharge},
			"healing": {"restore_health": OpEffect_RestoreHealth},
			"after": {"apply_power": OpEffect_ApplyPower},
			"requests": {"request_action": OpEffect_RequestAction, "request_turn": OpEffect_RequestTurn},
		}

static var STEPS: Array:
	get:
		return SLOTS.keys()


static func binding(verb: String) -> Script:
	for implementations: Dictionary in SLOTS.values():
		if implementations.has(verb):
			return implementations[verb]
	return null


static func point_for(spec: BattleOperationSpec) -> String:
	if spec is OpApplyPower:
		return (spec as OpApplyPower).cast_placement
	for point: String in SLOTS:
		if SLOTS[point].has(spec.op):
			return point
	return ""


static func indices(skill: BattleSkill, point: String) -> PackedInt32Array:
	var positions := PackedInt32Array()
	for index in skill.effects.size():
		if point_for(skill.effects[index]) == point:
			positions.append(index)
	return positions
