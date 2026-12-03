class_name Validate_SkillEffect
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Validation][Rev: 1] Check operations admitted at skill timings
## @GenChain: [Authored operation] -> (admit skill vocabulary and selectors) -> [Catalog validation]
## @GenUnit: Return: Whether a skill can bind the declared operands
## @Invariant: Authority: Skill effect admission | LegalPath: Validate the common operand rules | Never: Bind a Power-only identity


static func accepts(spec: BattleOperationSpec) -> bool:
	if spec == null or spec.op not in ["deal_damage", "restore_health", "change_energy", "refill_energy",
			"apply_power", "request_turn", "ensure_charge"]:
		return false
	return Validate_Operation.parameters_are_valid(spec,
		func(value: Variant) -> bool: return value in ["action.actor", "action.selected_target"],
		func(value: Variant) -> bool: return value is int)
